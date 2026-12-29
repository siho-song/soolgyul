"""Read completed field reviews offline. Never infer savings or correctness."""

import argparse
import json
import math
from collections import Counter
from itertools import chain
from pathlib import Path

from tools.catalog.discovery import load_catalog, read
from tools.catalog.research_batch import (
    PRIVATE,
    answers,
    history,
    review_change,
    review_changes,
    same_observation,
    text,
)
from tools.catalog.review_batch import index_cases
from tools.catalog.support import canonical_json


def credits(job):
    """Use logged agent usage including retries. Missing usage is not zero."""
    path = job / "usage.jsonl"
    if not path.is_file():
        log = job / "apply.log"
        data = log.read_text().strip() if log.exists() else ""
        if not data.startswith("{"):
            return None
        legacy = json.loads(data).get("estimated_credits_at_pilot_rates", {})
        return {k: r["credits"] for k, r in legacy.items() if k != "main"} or None
    costs = {}
    for r in read([path]):
        role = r["role"]
        if role == "main":
            continue
        counts = [r[k] for k in ("input", "cached", "output")]
        if any(type(c) is not int or c < 0 for c in counts) or any(
            not math.isfinite(rate) or rate < 0 for rate in r["rates"]
        ):
            raise ValueError(f"Invalid usage for {role}")
        total = (
            sum(count * rate for count, rate in zip(counts, r["rates"], strict=True))
            / 1e6
        )
        if (
            role in costs
            or r["credits"] < 0
            or not math.isclose(total, r["credits"], abs_tol=5.01e-7)
        ):
            raise ValueError(f"Check agent usage in {job.name} for {role}")
        costs[role] = r["credits"]
    return costs or None


def _scope(row):
    return row["id"], row["scope"], row["parent_id"], row["vintage_year"], row["field"]


def reuse_checks(job, followups, outcomes):
    """Require an explicit reference and the same final disposition and scope."""
    carried, matched = set(), set()
    for path in followups:
        files = sorted(path.glob("out_[0-9]*.jsonl"))
        prior = path / "prior_matches.jsonl"
        if not files and not prior.exists():
            raise ValueError(f"No follow-up records in {path}")
        for r in read([prior] if prior.exists() else []):
            if r["previous_job"] != job.name:
                continue
            key = _scope(r)
            if (
                key not in outcomes
                or r.get("review_only") is not True
                or r["result"] != outcomes[key][1]["result"]
            ):
                raise ValueError("Stale prior match")
            matched.add(key)
        for r in read(files):
            ref, sep, line = r.get("previous", "").partition(":")
            if ref != f"{job.name}/out_1.jsonl":
                continue
            key = _scope(r)
            if key not in outcomes:
                raise ValueError("Stale reuse scope")
            n, old = outcomes[key]
            if (
                (sep and line != str(n))
                or r.get("review_only") is not True
                or "value" in r
                or not (
                    old["result"] == "confirmed"
                    and r["result"] == "reused"
                    or old["result"] == r["result"] == "deferred"
                    and all(
                        old[k] == r.get(k)
                        for k in ("reason", "reason_key", "next_evidence")
                    )
                )
            ):
                raise ValueError(f"Changed decision in {path.name}")
            carried.add(key)
    return carried, matched - carried


def unflagged_agreement(rows, raw, first):
    """Subset of Sol reviews with matching, unflagged proposals in both readings."""
    outcomes = Counter()
    for row in rows:
        n, f = row["case"], row["field"]
        if row["stage"] != "sol" or n not in first:
            continue
        a = raw[n]["answers"][f]
        b = first[n]["answers"].get(f)
        if (
            b
            and "value" in a
            and "value" in b
            and not (a["risks"] or b["risks"])
            and same_observation(f, a["value"], b["value"])
        ):
            outcomes[row["result"]] += 1
    return outcomes


def value_differences(rows, raw, first):
    """Subdivide differing readings only after an explicit source comparison."""
    counts = Counter()
    for row in rows:
        if review_change(row, raw, first) != "different_value":
            if "value_review" in row:
                raise ValueError("Unexpected value review")
            continue
        if "value_review" not in row:
            counts["unassessed"] += 1
            continue
        check = row["value_review"]
        if (
            not isinstance(check, dict)
            or check.get("kind")
            not in ("same_fact", "scope_correction", "detail_change")
            or not text(check.get("basis"))
            or PRIVATE.search(check["basis"])
            or check.get("checked_text") is not True
        ):
            raise ValueError("Invalid value review")
        counts[check["kind"]] += 1
    return counts


def summarize(job, *, followups=(), unpaired=False, by_field=False):
    tasks = index_cases(read([job / "inputs.jsonl"]))
    assigned = {(n, f) for n, t in tasks.items() for f in t["fields"]}
    if (
        not assigned
        or len({t["id"] for t in tasks.values()}) != len(tasks)
        or len(assigned) != sum(len(t["fields"]) for t in tasks.values())
    ):
        raise ValueError("Missing or duplicate assignment")

    def readings(name):
        rows = index_cases(read([job / f"{name}.jsonl"]))
        if any(
            n not in tasks
            or not r["answers"]
            or not r["answers"].keys() <= set(tasks[n]["fields"])
            for n, r in rows.items()
        ):
            raise ValueError("Unexpected review field")
        subset = {n: dict(tasks[n], fields=list(r["answers"])) for n, r in rows.items()}
        return answers(subset, rows.values())

    if unpaired:
        if any((job / f"{k}.jsonl").exists() for k in ("raw", "review", "resolution")):
            raise ValueError("Cannot ignore existing review readings")
        raw, first, final = {}, {}, {}
    else:
        raw = answers(tasks, read([job / "raw.jsonl"]))
        first, final = readings("review"), readings("resolution")

    outcomes = {}
    pending = job / "pending.jsonl"
    done = list(read([job / "out_1.jsonl"]))
    waiting = list(read([pending])) if pending.exists() else []
    for line, r in enumerate(chain(done, waiting), 1):
        n, f = r["case"], r["field"]
        if (n, f) not in assigned or type(n) is not int:
            raise ValueError(f"Invalid decision {n} {f}")
        t = tasks[n]
        if (
            _scope(r) != (t["id"], t["scope"], t["parent"], t["year"], f)
            or r.get("review_only") is not True
            or r["stage"] not in {"code", "search", "terra", "sol"}
            or not r["reason"].strip()
            or (line > len(done)) != (r["result"] == "pending")
            or not (
                r["result"] == "confirmed"
                and r.get("value")
                or r["result"] == "deferred"
                and "value" not in r
                and r.get("reason_key")
                and r.get("next_evidence")
                or r["result"] == "pending"
                and r.get("proposed")
                and r["stage"] == "search"
            )
        ):
            raise ValueError(f"Invalid decision {n} {f}")
        assigned.remove((n, f))
        if not unpaired:
            sol = final.get(n, {}).get("answers", {}).get(f)
            terra = first.get(n, {}).get("answers", {}).get(f)
            if (r["stage"] == "sol") != bool(sol) or (r["stage"] == "terra") != bool(
                terra and not sol
            ):
                raise ValueError(f"Incorrect review stage {n} {f}")
            vote = sol or terra
            if (
                vote
                and r["result"] == "confirmed"
                and (vote["risks"] or vote.get("value") != r["value"])
            ):
                raise ValueError(f"Unmatched confirmation {n} {f}")
        if r["result"] != "pending":
            outcomes[_scope(r)] = line, r
    if assigned:
        raise ValueError("Missing field decisions")

    carried, matched = reuse_checks(job, followups, outcomes)
    loop = job / "rechecks.jsonl"
    rechecks = None
    if loop.is_file():
        rechecks = set()
        for r in read([loop]):
            k = r["id"], r["field"]
            t = tasks[r["case"]]
            if k in rechecks or t["id"] != k[0] or k[1] not in t["fields"]:
                raise ValueError("Invalid recheck")
            rechecks.add(k)

    costs = credits(job)
    stats = {
        "job": job.name,
        "completed_fields": len(outcomes),
        "pending_fields": len(waiting),
        "agent_credits": round(sum(costs.values()), 9) if costs else None,
        "sol_credits": costs.get("sol") if costs else None,
        "rechecked_fields": len(rechecks) if rechecks is not None else None,
    }
    changes = review_changes(done, raw, first)
    for stage in ("terra", "sol"):
        reviewed = [r for r in done if r["stage"] == stage]
        stats[stage] = {
            "products": len({r["id"] for r in reviewed}),
            "fields": len(reviewed),
            "outcomes": Counter(r["result"] for r in reviewed),
            "changes": changes[stage],
            "value_differences": value_differences(reviewed, raw, first),
            "matched_only": Counter(
                r["result"] for r in reviewed if _scope(r) in matched
            )
            if followups
            else None,
            "carried_forward": Counter(
                r["result"] for r in reviewed if _scope(r) in carried
            )
            if followups
            else None,
        }
    stats["sol"]["prior_unflagged_agreement"] = (
        None if unpaired else unflagged_agreement(done, raw, first)
    )
    if by_field:
        groups = {}
        for r in done:
            key = (tasks[r["case"]]["category"], r["scope"], r["field"])
            groups.setdefault(key, []).append(r)
        stats["groups"] = [
            {
                "category": k[0],
                "scope": k[1],
                "field": k[2],
                "fields": len(group),
                "rechecked": sum((r["id"], r["field"]) in rechecks for r in group)
                if rechecks is not None
                else None,
                "changes": review_changes(group, raw, first),
                "value_differences": value_differences(group, raw, first),
            }
            for k, group in sorted(groups.items())
        ]
    return stats


def portfolio(research, jobs):
    """Compare closed jobs on one catalog. Do not split pooled costs across fields."""
    catalog = {r["id"]: r for r in load_catalog(research) if r["next_fields"]}
    latest, batches, totals, rates = {}, [], Counter(), {}
    seen = set()
    for job in jobs:
        if job.resolve() in seen:
            raise ValueError("Duplicate job in portfolio")
        seen.add(job.resolve())
        valid, reopened = history(job, catalog)
        overlap = latest.keys() & valid.keys()
        if any(k not in reopened or latest[k]["result"] != "deferred" for k in overlap):
            raise ValueError("Overlapping jobs without new evidence")
        files = sorted(job.glob("out_[0-9]*.jsonl"))
        results = list(read(files))
        tasks = list(read([job / "inputs.jsonl"]))
        assigned = [(t["id"], f) for t in tasks for f in t["fields"]]
        if (
            not valid
            or len(valid) != len(results)
            or set(assigned) != valid.keys()
            or len(assigned) != len(valid)
            or any(r.get("review_only") is not True for r in results)
        ):
            raise ValueError(f"Expected a complete, current batch: {job.name}")
        latest.update({(r["id"], r["field"]): r for r in results})
        counts = Counter(valid.values())
        costs = credits(job)
        usage = job / "usage.jsonl"
        total = None
        if costs and usage.exists():
            for u in read([usage]):
                if u["role"] == "main":
                    continue
                model = u["model"]
                price = tuple(u["rates"])
                if rates.setdefault(model, price) != price:
                    raise ValueError("Incomparable rates for " + model)
                totals[model] += costs[u["role"]]
            total = round(sum(costs.values()), 9)
        rechecked = None
        path = job / "rechecks.jsonl"
        if path.exists():
            checks = list(read([path]))
            if all("field" in r for r in checks):
                pairs = {(r["id"], r["field"]) for r in checks}
                if len(pairs) != len(checks) or not pairs <= valid.keys():
                    raise ValueError("Invalid recheck scope")
                rechecked = len(pairs)
        batches.append(
            {
                "job": job.name,
                "fields": len(valid),
                "outcomes": counts,
                "reopened": len(overlap),
                "rechecked_fields": rechecked,
                "agent_credits": total,
                "per_confirmation": round(total / counts["confirmed"], 6)
                if total is not None and counts["confirmed"]
                else None,
            }
        )
    groups = {}
    for (iid, field), row in latest.items():
        group = (catalog[iid]["category"], row["scope"], field)
        stats = groups.setdefault(group, {"outcomes": Counter(), "holds": Counter()})
        stats["outcomes"][row["result"]] += 1
        if row["result"] == "deferred":
            stats["holds"][row["reason_key"]] += 1
    return {
        "jobs": batches,
        "credits_by_model": {m: round(n, 9) for m, n in totals.items()},
        "unpriced_jobs": [r["job"] for r in batches if r["agent_credits"] is None],
        "unique_fields": len(latest),
        "outcomes": Counter(r["result"] for r in latest.values()),
        "groups": [
            {"category": c, "scope": s, "field": f, **v}
            for (c, s, f), v in sorted(groups.items())
        ],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("jobs", nargs="+", type=Path)
    parser.add_argument("--followup", action="append", default=[], type=Path)
    parser.add_argument("--unpaired", action="store_true", help="Final decisions only")
    parser.add_argument("--by-field", action="store_true")
    parser.add_argument(
        "--portfolio",
        type=Path,
        metavar="RESEARCH",
        help="Closed batches in order on one snapshot",
    )
    args = parser.parse_args()
    if args.portfolio:
        if args.followup or args.unpaired or args.by_field:
            parser.error(
                "Portfolio already includes all fields. Pass only the ordered closed jobs."
            )
        print(canonical_json(portfolio(args.portfolio, args.jobs)))
        return
    for job in args.jobs:
        print(
            canonical_json(
                summarize(
                    job,
                    followups=args.followup,
                    unpaired=args.unpaired,
                    by_field=args.by_field,
                )
            )
        )


if __name__ == "__main__":
    main()
