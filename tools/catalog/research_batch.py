"""Prepare and reconcile small producer batches. No network, remote DB, or model calls."""

from __future__ import annotations

import argparse
import re
import unicodedata
from collections import Counter, defaultdict, deque
from decimal import Decimal
from pathlib import Path

from tools.catalog.discovery import load_catalog, read
from tools.catalog.evidence_store import MEASUREMENT, archive, default_db, research as archive_research
from tools.catalog.evidence_replay import prior, replay
from tools.catalog.enrichment.assignment_keys_generated import CatalogProcessKey
from tools.catalog.field_contract import FIELD_ROLE, destination_fields, same_value
from tools.catalog.inventory import save
from tools.catalog.review_batch import index_cases, sample_cases
from tools.catalog.support import canonical_json

SCOPE = ("scope", "parent_id", "vintage_year")
IDENTITY_RISKS = {
    "source_conflict",
    "duplicate_parent",
    "identity_scope_unclear",
    "identity_mismatch",
    "release_identity_conflict",
    "duplicate_or_unresolved_bottling",
}


def prior_conflicts(root, selected):
    result = {}
    for r in read([root / "work_queue.jsonl"]):
        if r["id"] not in selected:
            continue
        hits = r.get("previous_results", []) + r.get("individual_results", [])
        flags = IDENTITY_RISKS & {x.get("reason_key") for x in hits}
        if flags:
            result[r["id"]] = sorted(flags)
    return result


def same_target(item, row):
    return all(item[k] == row.get(k) for k in SCOPE)


def history(folder, catalog, *, pending=None):
    """A prior decision can suppress search only with an unchanged identity and scope."""
    matched = {}
    reopened = set()
    for prev in read([folder / "inputs.jsonl"]):
        iid = prev["id"]
        if iid in matched:
            raise ValueError(f"Duplicate input {iid}")
        item = catalog.get(iid)
        if not item:
            continue
        identity = (
            item["category"],
            item["scope"],
            item["parent_id"],
            item["vintage_year"],
            item["name_en"],
            item["name_ko"],
            item["abv"],
            item["country"],
            item["producer_en"] or item["producer_ko"],
        )
        if identity == tuple(
            prev[k]
            for k in (
                "category",
                "scope",
                "parent",
                "year",
                "name",
                "ko",
                "abv",
                "country",
                "producer",
            )
        ):
            assigned = set(prev["fields"])
            matched[iid] = prev["case"], assigned
            for f, reason in prev.get("new_evidence", {}).items():
                if f not in assigned or not text(reason) or PRIVATE.search(reason):
                    raise ValueError(f"Invalid reopened field {iid} {f}")
                reopened.add((iid, f))
    files = sorted(folder.glob("out_[0-9]*.jsonl"))
    if not files:
        raise ValueError(f"No completed decisions in {folder}")
    known = {}
    for r in read(files):
        iid = r["id"]
        if iid not in matched or r["field"] not in catalog[iid]["next_fields"]:
            continue
        k = iid, r["field"]
        case, assigned = matched[iid]
        if (
            k in known
            or not same_target(catalog[iid], r)
            or case != r["case"]
            or r["field"] not in assigned
        ):
            raise ValueError(f"Duplicate or stale decision {k}")
        result = r["result"]
        if not r["reason"].strip() or not {
            "confirmed": r.get("value") not in (None, "", [], {})
            and not placeholder(r.get("value"))
            and not misplaced_process(r["field"], r["value"]),
            "reused": bool(r.get("previous")),
            "deferred": bool(r.get("reason_key") and r.get("next_evidence")),
            "not_applicable": True,
        }.get(result):
            raise ValueError(f"Unsupported outcome {k}")
        known[k] = result
    path = folder / "pending.jsonl"
    if pending is not None and path.is_file():
        seen = set()
        for row in read([path]):
            iid, field = row["id"], row["field"]
            if iid not in matched or field not in catalog[iid]["next_fields"]:
                continue
            key = iid, field
            if (
                key in known
                or key in seen
                or row["case"] != matched[iid][0]
                or field not in matched[iid][1]
                or not same_target(catalog[iid], row)
                or row["result"] != "pending"
                or row.get("review_only") is not True
                or not text(row.get("next_evidence"))
                or not (
                    row.get("proposed") is True
                    if field == "korea_sale_seen"
                    else field_value(field, row.get("proposed"))
                )
                or PRIVATE.search(canonical_json(row))
            ):
                raise ValueError(f"Duplicate or stale proposal {key}")
            seen.add(key)
            pending[key] = {
                "proposed": row["proposed"],
                "previous": f"{folder.name}/pending.jsonl#{row['case']}",
                "next_evidence": row["next_evidence"],
            }
    return known, reopened


def _field_index(catalog, rows):
    """Validate the scope of each requested field before any work is assigned."""
    selected = {}
    for row in rows:
        iid = row.get("id")
        item = catalog.get(iid)
        fields = row.get("fields")
        directory = row.get("directory_record")
        if (
            not item
            or iid in selected
            or "action" in row
            or row.get("route") not in (None, "producer_check", "producer_lookup")
            or (
                row.get("route") == "producer_check"
                and row.get("producer_page") is not True
            )
            or (row.get("route") == "producer_lookup" and directory is None)
            or (
                directory is not None and (type(directory) is not int or directory <= 0)
            )
            or row.get("flags")
            or not all(k in row for k in SCOPE)
            or not same_target(item, row)
            or any(
                k not in row or row[k] != v
                for k, v in (
                    ("name", item["name_en"]),
                    ("ko", item["name_ko"]),
                    ("producer", item["producer_en"] or item["producer_ko"]),
                    ("country", item["country"]),
                    ("category", item["category"]),
                    ("abv", item["abv"]),
                )
            )
            or not isinstance(fields, dict)
            or not fields
            or not fields.keys() <= set(item["next_fields"])
            or any(not text(ref) or PRIVATE.search(ref) for ref in fields.values())
        ):
            raise ValueError(f"Invalid, duplicate or stale field lead {iid}")
        selected[iid] = row
    return selected


def schedule(root, previous, size, reopen=(), *, field_leads=None, matched_leads=None):
    if size <= 0:
        raise ValueError("Positive batch size required")
    if not (root / "work_queue.jsonl").is_file():
        raise ValueError("Missing work queue")
    catalog = {x["id"]: x for x in load_catalog(root) if x["next_fields"]}
    selected = _field_index(catalog, field_leads) if field_leads is not None else None
    done = {}
    pending = {}
    origins = {}
    for path in previous:
        known, reopened = history(path, catalog, pending=pending)
        if any(
            key not in reopened or done[key] != "deferred"
            for key in done.keys() & known.keys()
        ):
            raise ValueError("Overlapping decisions need reconciliation")
        done.update(known)
        if matched_leads is not None and selected:
            for i, f in known:
                if f in selected.get(i, {}).get("fields", {}):
                    origins[i, f] = path.name
    # An updated document justifies checking the affected held field, not its siblings.
    leads = {}
    for row in reopen:
        key = row["id"], row["field"]
        if (
            key in leads
            or done.get(key) != "deferred"
            or not same_target(catalog[key[0]], row)
            or not text(row.get("new_evidence"))
            or PRIVATE.search(row["new_evidence"])
        ):
            raise ValueError(
                f"Expected an unchanged held item and new evidence for {key}"
            )
        leads[key] = row["new_evidence"]
        del done[key]
    if selected is not None and any(
        f not in selected.get(i, {}).get("fields", {}) for i, f in leads
    ):
        raise ValueError("Reopened field outside lead selection")
    groups = defaultdict(deque)
    unselected = 0
    total = sum(len(t["next_fields"]) for t in catalog.values())
    for group in read([root / "producer_pending_index.jsonl"]):
        tasks = []
        for row in group["items"]:
            iid = row["id"]
            item = catalog.pop(iid, None)
            fields = row["next_fields"]
            if (
                not item
                or not same_target(item, row)
                or fields != item["next_fields"]
                or len(fields) != len(set(fields))
                or row["name"] != item["name_en"]
                or group["producer"] not in (item["producer_en"], item["producer_ko"])
                or group["category"] != item["category"]
                or group["country"] != item["country"]
            ):
                raise ValueError(f"Check producer index {iid}")
            remaining = [f for f in fields if (iid, f) not in done]
            if selected is not None:
                requested = selected.get(iid, {}).get("fields", {})
                chosen = [f for f in remaining if f in requested]
                unselected += len(remaining) - len(chosen)
                remaining = chosen
            if remaining:
                tasks.append(
                    {
                        "id": iid,
                        "category": item["category"],
                        "name": row["name"],
                        "ko": item["name_ko"],
                        "producer": item["producer_en"] or item["producer_ko"],
                        "country": item["country"],
                        "scope": item["scope"],
                        "parent": item["parent_id"],
                        "year": item["vintage_year"],
                        "abv": item["abv"],
                        "fields": remaining,
                        "source_lead": row["source_lead"] if selected is None else True,
                    }
                )
                if selected is not None:
                    tasks[-1]["field_leads"] = {f: requested[f] for f in remaining}
                    if selected[iid].get("directory_record") is not None:
                        tasks[-1]["directory_record"] = selected[iid][
                            "directory_record"
                        ]
                updates = {f: leads[iid, f] for f in remaining if (iid, f) in leads}
                if updates:
                    tasks[-1]["new_evidence"] = updates
                proposals = {
                    f: pending[iid, f]
                    for f in remaining
                    if (iid, f) in pending and f not in updates
                }
                if proposals:
                    tasks[-1]["previous_proposals"] = proposals
        tasks.sort(
            key=lambda t: (
                "new_evidence" not in t,
                not t["source_lead"],
                -len(t["fields"]),
            )
        )
        if tasks:
            groups[group["category"]].append(tasks)
    if catalog:
        raise ValueError("Incomplete producer index")
    batches = _batches(groups, size)
    if total - unselected != len(done) + sum(
        len(t["fields"]) for batch in batches for t in batch
    ):
        raise ValueError("Field coverage mismatch")
    if matched_leads is not None:
        for i, f in sorted(origins.keys() & done.keys()):
            matched_leads.append(
                dict(
                    id=i,
                    field=f,
                    previous_job=origins[i, f],
                    result=done[i, f],
                    review_only=True,
                    **{k: selected[i][k] for k in SCOPE},
                )
            )
    return batches, Counter(done.values())


def _batches(groups, size):
    # Rotate categories and keep a producer together when a batch has room.
    batches = []
    for queue in groups.values():
        ordered = sorted(queue, key=lambda batch: "new_evidence" not in batch[0])
        queue.clear()
        queue.extend(ordered)
    categories = deque(groups)
    while categories:
        kind = categories.popleft()
        queue = groups[kind]
        batch = []
        while queue and len(batch) < size:
            group = queue[0]
            if batch and len(group) > size - len(batch):
                break
            batch.extend(group[:size])
            del group[:size]
            if not group:
                queue.popleft()
        if queue:
            categories.append(kind)
        batches.append(batch)
    return batches


def freeze(path, rows):
    if path.exists():
        if list(read([path])) != rows:
            raise ValueError(f"Existing batch differs: {path}")
    else:
        save(path, rows)


def plan(root, previous, job, size, limit, reopen=(), *, field_leads=None, evidence_db=None):
    if limit <= 0:
        raise ValueError("Positive batch limit required")
    matched = []
    batches, skipped = schedule(
        root, previous, size, reopen, field_leads=field_leads, matched_leads=matched
    )
    inputs = []
    for n, batch in enumerate(batches[:limit], 1):
        for item in batch:
            inputs.append(dict(item, case=len(inputs) + 1, batch=n))
    flags = prior_conflicts(root, {t["id"] for t in inputs})
    for item in inputs:
        if item["id"] in flags:
            item["prior_conflicts"] = flags[item["id"]]
    job.mkdir(parents=True, exist_ok=True)
    freeze(job / "inputs.jsonl", inputs)
    start = 0
    for n, batch in enumerate(batches[:limit], 1):
        freeze(job / f"in_{n}.jsonl", inputs[start : start + len(batch)])
        start += len(batch)
    result = {
        "skipped": skipped,
        "remaining_ids": sum(map(len, batches)),
        "remaining_fields": sum(len(t["fields"]) for batch in batches for t in batch),
        "batches": len(batches),
        "selected_ids": len(inputs),
        "selected_fields": sum(len(r["fields"]) for r in inputs),
    }
    if evidence_db is not None:
        with archive(evidence_db) as db:
            replay(db)
            local = list(prior(db, inputs, job.name))
        # Refresh only pointers. Freeze assignments and keep sources out of blind review.
        if local or (job / "local_evidence.jsonl").exists():
            save(job / "local_evidence.jsonl", local)
        result["local_first"] = sum(row["route"] == "local_first" for row in local)
    if field_leads is not None:
        if matched or (job / "prior_matches.jsonl").exists():
            freeze(job / "prior_matches.jsonl", matched)
        result["prior_matches"] = Counter(r["result"] for r in matched)
        result["eligible_ids"] = result.pop("remaining_ids")
        result["eligible_fields"] = result.pop("remaining_fields")
    return result


RISKS = {"strength", "release", "conflict", "scope"}
PRIVATE = re.compile(
    r"https?://|www\.|₩|[\d,]{4,}\s*원|turn\d+(?:view|search)\d+", re.IGNORECASE
)


def text(value):
    return isinstance(value, str) and bool(value.strip())


def placeholder(value):
    """A request for evidence in the value slot is not a collected fact."""
    return isinstance(value, str) and bool(
        re.match(r"^\s*need\s*[:：]", value, flags=re.IGNORECASE)
    )


PROCESS_VALUES = {k.value for k in CatalogProcessKey} | {"unpeated_malt"}


def misplaced_process(field, value):
    """A manufacturing code is not a sensory observation, even on the same bottle."""
    if field not in {"aroma_tags", "palate_tags", "finish_tags"}:
        return False
    items = value if isinstance(value, list) else [value]
    return any(
        part.strip().casefold() in PROCESS_VALUES
        for item in items
        if isinstance(item, str)
        for part in re.split(r"[,;|，\n]", item)
    )


def field_value(field, value):
    """Keep structured evidence intact until the catalog converter checks units and scope."""
    if isinstance(value, str):
        return text(value) and not placeholder(value) and not misplaced_process(field, value)
    targets = destination_fields(field)
    if type(value) in (int, float):
        return any(FIELD_ROLE.get(key) in {"level", "measure", "strength"} for key in targets)
    if isinstance(value, list):
        return bool(value) and bool(targets & {
            "grape_variety_keys", "ingredient_keys", "production_process_keys", "other_names"
        }) and all(text(part) and not placeholder(part) for part in value)
    if isinstance(value, dict):
        return bool(value) and field in {"grape_shares", "making_amounts"}
    return False


def release_mismatch(task, refs):
    """Check the actual vintage heading even when the document URL is opaque."""
    if task.get("category") == "whisky" and any(
        whisky_batch_conflict(task.get("name"), ref.get("title")) for ref in refs
    ):
        return True
    vintage = task.get("year")
    if vintage is not None:
        for ref in refs:
            header = ref.get("vintage_year")
            if header is not None and str(header) != str(vintage):
                return True
            years = re.findall(
                r"(?<!\d)(?:18|19|20)\d{2}(?!\d)", ref.get("title") or ""
            )
            if header is None and len(set(years)) == 1 and str(vintage) not in years:
                return True
    expected = set(re.findall(r"(?<!\d)(?:19|20)\d{2}(?!\d)", task.get("name") or ""))
    if task.get("year"):
        expected.add(str(task["year"]))
    return any(
        year in e.get("url", "") and year not in e["title"]
        for e in refs
        if e.get("title")
        for year in expected
    )


def whisky_batch_conflict(left, right):
    """Compare explicit numbered batches only, never ages or cask numbers."""

    def numbers(name):
        return {
            int(n)
            for n in re.findall(
                r"\b(?:batch|배치)\s*(?:no\.?\s*)?#?\s*(\d+)\b(?![.,]\d)",
                name or "",
                re.IGNORECASE,
            )
        }

    a, b = numbers(left), numbers(right)
    return bool(a and b and a != b)


def strength_mismatch(task, row):
    """Compare explicit bottling strengths only, never blend or cask percentages."""
    expected = task.get("abv")
    strengths = []
    for ref in row["evidence"]:
        # A pictured bottle and the analysis on the same sheet can disagree.
        strengths.append(ref.get("label_abv_percent"))
        if ref.get("strength_role", "bottling") == "bottling":
            strengths.append(ref.get("abv_percent"))
    if isinstance(row.get("extra"), dict):
        strengths.append(row["extra"].get("abv"))
    for value in strengths:
        if value is None:
            continue
        match = re.fullmatch(r"\s*(\d+(?:[.,]\d+)?)\s*%?\s*", str(value))
        if not match:
            return True
        current = Decimal(match[1].replace(",", "."))
        if not 0 < current <= 100:
            return True
        if task.get("abv_min_percent") is not None and not (
            Decimal(str(task["abv_min_percent"])) <= current <= Decimal(str(task["abv_max_percent"]))
        ):
            return True
        if expected is None:
            expected = current
        elif current != Decimal(str(expected)):
            return True
    return False


def proof_mismatch(task, refs):
    """Flag American proof discrepancies for review. Do not infer a missing ABV."""
    if task.get("country") != "US" or task.get("abv") is None:
        return False
    proof = Decimal(str(task["abv"])) * 2
    return any(
        Decimal(number) != proof
        for ref in refs
        if ref.get("strength_role", "bottling") == "bottling"
        for number in re.findall(
            r"(?<![\d.,])([1-9]\d{1,2}(?:\.\d+)?)\s*proof\b", ref["note"], re.IGNORECASE
        )
    )


def validate_sections(row):
    """Conflict pairs refer to two different passages for one assigned field."""
    refs, fields, pairs = row["evidence"], row["answers"], row["conflicts"]
    if not isinstance(pairs, dict) or not pairs.keys() <= fields.keys():
        raise ValueError("Unexpected conflict fields")
    for ref in refs:
        if (
            ref.get("field") not in fields
            or not text(ref.get("section"))
            or not text(ref.get("title"))
            or not text(ref.get("note"))
            or any(PRIVATE.search(ref[k]) for k in ("title", "section", "note"))
        ):
            raise ValueError("Invalid source section")
    for field, pair in pairs.items():
        if (
            not isinstance(pair, list)
            or len(pair) != 2
            or any(type(i) is not int or not 1 <= i <= len(refs) for i in pair)
        ):
            raise ValueError("Expected two evidence positions")
        left, right = (refs[i - 1] for i in pair)
        if (
            left["field"] != field
            or right["field"] != field
            or left.get("record") == right.get("record") == "catalog"
            or " ".join(left["note"].split()) == " ".join(right["note"].split())
        ):
            raise ValueError("Conflicts require distinct same-field passages")
    for field, answer in fields.items():
        sections = {
            r["section"]
            for r in refs
            if r["field"] == field and r.get("record") != "catalog"
        }
        if ("value" in answer or field in pairs) and (
            not sections
            or (
                field.endswith("_tags")
                and not sections.intersection({field, field.removesuffix("_tags")})
            )
        ):
            raise ValueError(f"Missing source section for {field}")


def comparison_position(task, source, field, selected):
    """Verify an explicit choice between two differently bottled releases, never infer it."""
    if not isinstance(source.get("conflicts"), dict):
        raise ValueError("expected an explicit conflict pair")
    validate_sections(source)
    pair = source["conflicts"].get(field, [])
    if type(selected) is not int or selected not in pair or task.get("abv") is None:
        raise ValueError("expected a cited bottling and registered strength")
    other = pair[1] if selected == pair[0] else pair[0]
    chosen, comparison = (source["evidence"][i - 1] for i in (selected, other))
    for ref in (chosen, comparison):
        if (not ref.get("url") or ref.get("record") is not None
                or ref.get("strength_role", "bottling") != "bottling"
                or ref.get("abv_percent") is None
                or strength_mismatch({}, {"evidence": [ref]})):
            raise ValueError("expected two explicit bottling strengths")
    if (strength_mismatch(task, {"evidence": [chosen]})
            or not strength_mismatch(task, {"evidence": [comparison]})):
        raise ValueError("selected passage must uniquely match the registered strength")
    return other


def answers(tasks, rows, *, research=False, adjudication=False):
    by_case = index_cases(rows)
    if by_case.keys() != tasks.keys():
        raise ValueError("Incomplete case coverage")
    for n, task in tasks.items():
        row = by_case[n]
        fields = row["answers"]
        if row["id"] != task["id"] or fields.keys() != set(task["fields"]):
            raise ValueError(f"Check ID or field coverage for {n}")
        if research:
            if type(row.get("identity_review", False)) is not bool:
                raise ValueError("invalid product identity review flag")
            refs = row["evidence"]
            if not isinstance(refs, list):
                raise ValueError(f"Invalid evidence for {n}")
            for ref in refs:
                url = ref.get("url")
                web = (
                    "record" not in ref
                    and text(url)
                    and url.startswith(("https://", "http://"))
                )
                local = (
                    "conflicts" in row
                    and "url" not in ref
                    and ref.get("record") in ("catalog", "declaration")
                )
                if (
                    not (web or local)
                    or not text(ref.get("note"))
                    or ref.get("strength_role", "bottling")
                    not in ("bottling", "tasting", "range")
                ):
                    raise ValueError(f"Invalid evidence for {n}")
            if "conflicts" in row:
                validate_sections(row)
            for risk, mismatch in (
                ("release", release_mismatch(task, refs)),
                (
                    "strength",
                    strength_mismatch(task, row) or proof_mismatch(task, refs),
                ),
            ):
                if not mismatch:
                    continue
                for a in fields.values():
                    if "value" in a and risk not in a["risks"]:
                        a["risks"].append(risk)
        for f, a in fields.items():
            value = "value" in a
            allowed = MEASUREMENT if value else set()
            if "selected_evidence" in a:
                pos = a["selected_evidence"]
                if (not adjudication or research or not value or a.get("risks")
                        or type(pos) is not int or not 1 <= pos <= len(task.get("evidence", []))
                        or task["evidence"][pos - 1].get("field") != f):
                    raise ValueError("invalid selected evidence position")
                allowed = allowed | {"selected_evidence"}
            if (
                set(a) - allowed != {"reason", "risks", "value" if value else "need"}
                or not text(a.get("reason"))
                or not isinstance(a.get("risks"), list)
                or not set(a["risks"]) <= RISKS
                or PRIVATE.search(canonical_json(a))
                or (
                    value
                    and not (
                        a["value"] is True
                        if f == "korea_sale_seen"
                        else field_value(f, a["value"])
                    )
                )
                or (not value and not text(a["need"]))
                or (value and research and not refs)
            ):
                raise ValueError(f"Invalid answer for {n} {f}")
    return by_case


def same_observation(field, proposed, reviewed):
    """Ignore formatting, never erase numbers, qualifiers or stage boundaries."""
    if same_value(proposed, reviewed):
        return True
    if not (text(proposed) and text(reviewed)):
        return False
    left, right = (
        " ".join(unicodedata.normalize("NFC", s).split()) for s in (proposed, reviewed)
    )
    if left == right:
        return True
    if field not in {"aroma_tags", "palate_tags", "finish_tags"}:
        return False
    # Only simple lists can be unordered. Conditional and sequential notes stay verbatim.
    if re.search(
        r"[^가-힣 ,，、]|가수|처음|첫|중반|이어|끝|마지막|초반|전반|후반|먼저|나중|뒤|다음|이후|변하|시작|마무리|점차",
        left + right,
    ):
        return False
    a, b = ([part.strip() for part in re.split("[,，、]", s)] for s in (left, right))
    return len(a) > 1 and all(a) and sorted(a) == sorted(b)


def review_change(row, raw, first):
    """Compare the last available field reading to the disposition, not a vote."""
    n, field = row["case"], row["field"]
    before = None
    if row["stage"] == "sol":
        before = first.get(n, {}).get("answers", {}).get(field)
    if before is None:
        before = raw.get(n, {}).get("answers", {}).get(field)
    if before is None:
        return "no_baseline"
    if row["result"] == "deferred":
        if "value" not in before:
            return "still_held"
        return "flagged_to_hold" if before["risks"] else "unflagged_to_hold"
    if row["result"] != "confirmed":
        raise ValueError("Expected a completed review")
    if "value" not in before:
        return "newly_confirmed"
    if same_observation(field, before["value"], row["value"]):
        return "same_value"
    return "different_value"


def review_changes(rows, raw, first):
    # One disposition per field, even when both reviewers read the same case.
    return {
        step: Counter(
            review_change(row, raw, first) for row in rows if row["stage"] == step
        )
        for step in ("terra", "sol")
    }


def route(field, initial, review=None, *, prior=()):
    """Only ambiguous or conflicting findings require another source check."""
    if initial["risks"] and ("value" not in initial or review is not None):
        return "sol"
    if "value" not in initial:
        return "hold"
    if review is None:
        return "terra"
    if review["risks"]:
        return "sol"
    if "value" not in review:
        # In the absence of a named section, a general tasting note is not a claim.
        if (
            field.endswith("_tags")
            and "구간" in review["reason"]
            and "명시되지 않음" in review["reason"]
        ):
            return "hold"
        return "sol"
    if prior:
        return "sol"
    if not same_observation(field, initial["value"], review["value"]):
        return "sol"
    # Hints can request scrutiny, never approve a proposed fact.
    basis = " ".join(
        str(x) for x in [initial["value"], initial["reason"], review["reason"]]
    )
    if re.search(
        r"도수.{0,8}범위|일반 관행|미표시|상충|공통 설명|전체에 관한|다른 (판본|출시)|불일치|적용 범위|한정판|별도 판본",
        basis,
    ):
        return "sol"
    if field == "no_process_keys" and re.search(
        "수확일|수확 기간|재배지|생산자 전반|에스테이트 와인", basis
    ):
        return "sol"
    if field == "finish_tags" and re.search(
        "질감|타닌감|쓴맛|앞선|일반 설명|요약 문장", basis
    ):
        return "sol"
    if field in ("korea_sale_seen", "price_check") and re.search(
        "문의|도매|업소 발주|공동구매|견적|사업자|직구|면세|등급 동일성|표시 범위|[0-9]%?\\s*[~–-]\\s*[0-9.]+%",
        basis,
    ):
        return "sol"
    return "accept"


def sampled_route(
    field, initial, review=None, *, prior=(), evidence=True, check=None, conflicts=None
):
    """Route conflicting evidence, not ordinary missing values, to Sol."""
    if not evidence:
        return "hold"
    if conflicts is not None:
        # A flag or different readings of one passage warrant a check, not
        # a second search. Only a cited pair of claims reaches the last pass.
        disagreement = check is not None and not same_observation(
            field, initial.get("value"), check
        )
        if review is None and (
            field in conflicts or initial["risks"] or prior or disagreement
        ):
            return "terra"
        if field in conflicts:
            return "sol"
        if prior or disagreement or set(initial["risks"]) - {"scope"}:
            return "hold"
        if review is not None and (
            review["risks"]
            or "value" not in review
            or "value" not in initial
            or not same_observation(field, initial["value"], review["value"])
        ):
            return "hold"
        if "value" not in initial:
            return "hold"
        # A reviewer may resolve a scope question, never an explicit
        # release/strength conflict. Keep the existing weak-cue guards.
        basis = review if "scope" in initial["risks"] else initial
        if route(field, basis, review or initial) == "sol":
            return "hold"
        return "accept" if review is not None or check is not None else "pending"
    if initial["risks"] or ("value" in initial and prior):
        return "sol"
    if check is not None and not same_observation(field, initial.get("value"), check):
        return "sol"
    if review is not None:
        if review["risks"] or ("value" in initial) != ("value" in review):
            return "sol"
        if "value" in initial and not same_observation(
            field, initial["value"], review["value"]
        ):
            return "sol"
    if "value" not in initial:
        return "hold"
    # Weak evidence cues are not a second source and do not justify a web search.
    if route(field, initial, review or initial) == "sol":
        return "hold"
    return "accept" if review is not None or check is not None else "pending"


def verified_readings(tasks, rows):
    """Read separate, scoped extractions. An agent's own output is not a check."""
    verified = {}
    for row in rows:
        task = tasks.get(row.get("case"))
        key = row.get("case"), row.get("field")
        if (
            not task
            or type(row["case"]) is not int
            or set(row) != {"case", "id", "field", "value", "basis", *SCOPE}
            or row["id"] != task["id"]
            or key in verified
            or row["field"] not in task["fields"]
            or not same_target(
                row,
                {
                    "scope": task["scope"],
                    "parent_id": task["parent"],
                    "vintage_year": task["year"],
                },
            )
            or not text(row.get("basis"))
            or not (
                row["value"] is True
                if row["field"] == "korea_sale_seen"
                else field_value(row["field"], row["value"])
            )
            or PRIVATE.search(canonical_json(row))
        ):
            raise ValueError("Invalid independent field check")
        verified[key] = row["value"]
    return verified


def review_inputs(
    tasks, raw, first=None, *, sample_percent=None, seed="catalog", checks=None
):
    """None preserves the original full-review format for archived job replays."""
    packets = {}
    required = set()
    for n, t in tasks.items():
        if raw[n].get("identity_review"):
            continue
        subset = {}
        for f, a in raw[n]["answers"].items():
            reviewer = (
                first.get(n, {}).get("answers", {}).get(f)
                if first is not None
                else None
            )
            if sample_percent is None:
                status = route(f, a, reviewer, prior=t.get("prior_conflicts"))
            else:
                status = sampled_route(
                    f,
                    a,
                    reviewer,
                    prior=t.get("prior_conflicts"),
                    evidence=raw[n]["evidence"],
                    check=(checks or {}).get((n, f)),
                    conflicts=raw[n].get("conflicts"),
                )
                if status == "terra" and first is None:
                    required.add(n)
                if first is None and status in {"accept", "pending"}:
                    status = "terra"
            if status == ("terra" if first is None else "sol"):
                subset[f] = a
        if subset:
            packets[n] = dict(
                t, fields=list(subset), remarks=subset, evidence=raw[n]["evidence"]
            )
            if sample_percent is not None:
                # Preserve source sections, not search links, for the offline reviewers.
                if isinstance(raw[n]["evidence"], list):
                    packets[n]["evidence"] = [
                        {
                            k: e[k]
                            for k in (
                                "title",
                                "note",
                                "vintage_year",
                                "abv_percent",
                                "label_abv_percent",
                                "strength_role",
                                "field",
                                "section",
                            )
                            if k in e
                        }
                        for e in raw[n]["evidence"]
                        if "conflicts" not in raw[n] or e["field"] in subset
                    ]
                if first is None or "conflicts" in raw[n]:
                    del packets[n]["remarks"]
                    packets[n].pop("previous_proposals", None)
                else:
                    compared = first.get(n, {}).get("answers", {})
                    packets[n]["sample_disagreements"] = {
                        f: compared[f] for f in subset if f in compared
                    }
                    packets[n]["independent_values"] = {
                        f: checks[n, f] for f in subset if checks and (n, f) in checks
                    }
    if sample_percent is not None and first is None:
        selected = required | sample_cases(
            (p for n, p in packets.items() if n not in required),
            percent=sample_percent,
            seed=seed,
        )
        return {n: t for n, t in packets.items() if n in selected}
    return packets


def stage(job, temp, research, step, *, sample_percent=10, checks=(), evidence_db=None):
    from tools.catalog.manage import store, work
    managed = evidence_db is not None and Path(evidence_db).name=="rows.sqlite3"
    tasks = index_cases(read([job / "inputs.jsonl"]))
    if managed:
        with store.connect(evidence_db) as db:
            work.check_packet(db,job.name,tasks)
    if not tasks or len({t["id"] for t in tasks.values()}) != len(tasks):
        raise ValueError("Missing or duplicate product ID")
    if any(
        not t["fields"] or len(t["fields"]) != len(set(t["fields"]))
        for t in tasks.values()
    ):
        raise ValueError("Empty or duplicate assigned fields")
    if temp.resolve().is_relative_to(job.resolve()):
        raise ValueError("Keep temporary evidence outside the job")
    raw = answers(tasks, read(research), research=True)
    if len({"conflicts" in r for r in raw.values()}) > 1:
        raise ValueError("Mixed review formats")
    checked_rows = list(checks)
    independent = verified_readings(tasks, checked_rows)
    policy = {"sample_percent": sample_percent, "seed": job.name, "checks": independent}
    first_tasks = review_inputs(tasks, raw, **policy)
    checkpoint = temp / "readings"
    if (
        step != "terra"
        and checkpoint.exists()
        and list(read([checkpoint])) != list(raw.values())
    ):
        raise ValueError("Stale initial evidence")
    temp.mkdir(parents=True, exist_ok=True)
    freeze(checkpoint, list(raw.values()))
    freeze(temp / "checks", checked_rows)
    freeze(temp / "assignments", list(tasks.values()))
    freeze(temp / "policy", [{"seed": job.name, "sample_percent": sample_percent}])
    if evidence_db is not None and not managed:
        with archive(evidence_db) as db:
            archive_research(db, job.name, tasks, raw)
    if step == "terra":
        packets = first_tasks
    else:
        initial_path = temp / "terra/input"
        if (first_tasks or initial_path.exists()) and list(
            read([initial_path])
        ) != list(first_tasks.values()):
            raise ValueError("Stale Terra evidence")
        first = answers(
            first_tasks, read([temp / "terra/output"]) if first_tasks else []
        )
        packets = review_inputs(tasks, raw, first, **policy)
        if step == "finish":
            sol_path = temp / "sol/input"
            if (packets or sol_path.exists()) and list(read([sol_path])) != list(
                packets.values()
            ):
                raise ValueError("Stale Sol evidence")
            final = answers(packets, read([temp / "sol/output"]) if packets else [], adjudication=True)
            rows = merge(tasks, raw, first, final, sampled=True, checks=independent)
            for filename, results in (
                ("raw", raw),
                ("review", first),
                ("resolution", final),
            ):
                sanitized = []
                for n, t in results.items():
                    public = {"case": n, "id": t["id"], "answers": t["answers"]}
                    if filename == "raw":
                        public["evidence"] = bool(t["evidence"])
                        if t.get("identity_review"):
                            public["identity_review"] = True
                        if "conflicts" in t:
                            public["conflicts"] = t["conflicts"]
                    sanitized.append(public)
                freeze(job / (filename + ".jsonl"), sanitized)
            pending = [r for r in rows if r["result"] == "pending"]
            freeze(job / "checks.jsonl", checked_rows)
            freeze(job / "pending.jsonl", pending)
            freeze(job / "out_1.jsonl", [r for r in rows if r["result"] != "pending"])
            if managed:
                with store.connect(evidence_db,write=True) as db:
                    work.finish(db,job.name,tasks,raw,rows)
            elif evidence_db is not None:
                with archive(evidence_db) as db:
                    archive_research(db, job.name, tasks, raw, rows)
                    if (job / "assignment.json").exists():
                        from tools.catalog.evidence_import import import_jobs
                        import_jobs(db, [job])
                    replay(db)
                if (job / "assignment.json").exists():
                    ticket = check_assignment(job, evidence_db)
                    from tools.catalog.state import sha
                    save(job / "assignment.json", [dict(ticket, status="closed", output=sha(job / "out_1.jsonl"))])
            return {
                "products": len(tasks),
                "fields": len(rows),
                "outcomes": Counter(t["result"] for t in rows),
                "stage": Counter(t["stage"] for t in rows),
                "review_changes": review_changes(rows, raw, first),
            }
    (temp / step).mkdir(parents=True, exist_ok=True)
    freeze(temp / step / "input", list(packets.values()))
    return {
        "stage": step,
        "products": len(packets),
        "fields": sum(len(r["fields"]) for r in packets.values()),
    }


def merge(tasks, raw, first, final, *, sampled=False, checks=None):
    out = []
    for n, t in tasks.items():
        for f, a in raw[n]["answers"].items():
            if raw[n].get("identity_review"):
                # A label identifies a different edition even when numerical specs agree.
                row = dict(id=t["id"], case=n, scope=t["scope"], parent_id=t["parent"],
                           vintage_year=t["year"], field=f, stage="search", review_only=True,
                           result="deferred", identity_review=True, reason=a["reason"],
                           reason_key="identity_scope_unclear",
                           next_evidence=a.get("need") or "등록 상품과 같은 판본의 라벨 또는 단품 자료")
                if "catalog_identity" in t:
                    row["catalog_identity"] = t["catalog_identity"]
                out.append(row)
                continue
            b = first.get(n, {}).get("answers", {}).get(f)
            if sampled:
                status = sampled_route(
                    f,
                    a,
                    b,
                    prior=t.get("prior_conflicts"),
                    evidence=raw[n]["evidence"],
                    check=(checks or {}).get((n, f)),
                    conflicts=raw[n].get("conflicts"),
                )
            else:
                status = route(f, a, b, prior=t.get("prior_conflicts"))
            if status == "terra":
                raise ValueError(f"Missing initial review {n} {f}")
            stage = (
                "sol"
                if status == "sol"
                else "terra"
                if b
                else "code"
                if status == "accept"
                else "search"
            )
            answer = final[n]["answers"][f] if status == "sol" else (b or a)
            row = {
                "id": t["id"],
                "case": n,
                "scope": t["scope"],
                "parent_id": t["parent"],
                "vintage_year": t["year"],
                "field": f,
                "stage": stage,
                "reason": answer["reason"],
                "review_only": True,
            }
            if "catalog_identity" in t:
                row["catalog_identity"] = t["catalog_identity"]
            if "selected_evidence" in answer:
                # Sol receives a filtered packet. Persist the position in the original,
                # unfiltered source so the archived passage remains addressable.
                position = answer["selected_evidence"]
                if (not sampled or stage != "sol" or "conflicts" not in raw[n]
                        or type(position) is not int or "value" not in answer or answer["risks"]):
                    raise ValueError("invalid selected evidence")
                visible = [i for i, ref in enumerate(raw[n]["evidence"], 1)
                           if ref["field"] in final[n]["answers"]]
                if not 1 <= position <= len(visible):
                    raise ValueError("invalid selected evidence position")
                row["evidence_position"] = visible[position - 1]
                comparison_position(t, raw[n], f, row["evidence_position"])
            for reading in (a,b,answer):
                if not reading:
                    continue
                for attr in MEASUREMENT & reading.keys():
                    if attr in row and canonical_json(row[attr]) != canonical_json(reading[attr]):
                        raise ValueError("conflicting measurement metadata")
                    row[attr] = reading[attr]
            if status == "pending":
                row.update(
                    result="pending",
                    proposed=answer["value"],
                    next_evidence="해당 출시분의 항목별 독립 판독 또는 원문 대조",
                )
            elif status == "hold" and "value" in answer:
                row.update(
                    result="deferred",
                    reason_key="scope_unclear",
                    next_evidence="상품과 해당 항목의 적용 범위가 명시된 동일 출시분의 원문",
                )
            elif "value" in answer and not answer["risks"]:
                row.update(result="confirmed", value=answer["value"])
                if f.endswith("_tags"):
                    row["observations"] = [
                        {
                            "expression": s.strip(),
                            "section": f.removesuffix("_tags"),
                            "tag": None,
                        }
                        for s in re.split("[,，、]", answer["value"])
                        if s.strip()
                    ]
                    if not row["observations"]:
                        raise ValueError("Empty sensory evidence")
            else:
                code = (
                    "insufficient_evidence"
                    if raw[n]["evidence"]
                    else "source_unavailable"
                )
                if answer["risks"]:
                    code = "source_conflict"
                    if "conflicts" in raw[n] and set(answer["risks"]) == {"scope"}:
                        code = "scope_unclear"
                row.update(
                    result="deferred",
                    reason_key=code,
                    next_evidence=answer.get(
                        "need",
                        "상충하는 출시·수치와 해당 항목의 범위를 판별할 동일 병입 기술표",
                    ),
                )
            out.append(row)
    return sorted(out, key=lambda r: (r["case"], r["field"]))


def check_assignment(job, evidence_db):
    from tools.catalog.state import sha
    import json

    ticket = json.loads((job / "assignment.json").read_text())
    if (
        ticket["status"] != "active"
        or ticket["inputs"] != sha(job / "inputs.jsonl")
        or ticket["archive"] != str(Path(evidence_db).resolve())
    ):
        raise ValueError("changed, closed or unrelated assignment")
    return ticket


def current_batches(rows, size, reopen, field_leads):
    from tools.catalog.field_contract import field_name, request_name

    if size < 1:
        raise ValueError("Positive batch size required")
    catalog = {r["id"]: r for r in rows}
    leads = {}
    for row in reopen:
        item = catalog.get(row["id"])
        field = row["field"]
        key = row["id"], field
        if (
            not item
            or key in leads
            or not same_target(item, row)
            or request_name(field_name(field)) != field
            or item["fields"].get(field_name(field)) != "held"
            or item.get("scope_changed")
            or item.get("review")
            or item.get("identity_hold")
            or "reconcile" in item["fields"].values()
            or item["scope"] == "staging"
            or not text(row.get("new_evidence"))
            or PRIVATE.search(row["new_evidence"])
        ):
            raise ValueError(f"Invalid reopened field: {key}")
        item["next_fields"].append(field)
        leads[key] = row["new_evidence"]
    selected = _field_index(catalog, field_leads) if field_leads is not None else None
    by_producer = defaultdict(list)
    for uid, item in catalog.items():
        fields = item["next_fields"]
        if selected is not None:
            fields = [f for f in fields if f in selected.get(uid, {}).get("fields", {})]
        if not fields:
            continue
        task = dict(
            id=uid,
            category=item["category"],
            name=item["name_en"],
            ko=item["name_ko"],
            producer=item["producer_en"] or item["producer_ko"],
            country=item["country"],
            scope=item["scope"],
            parent=item["parent_id"],
            year=item["vintage_year"],
            abv=item["abv"],
            fields=fields,
            source_lead=selected is not None,
            catalog_identity=item["catalog_identity"],
        )
        if item.get("abv_min_percent") is not None:
            task.update(abv_min_percent=item["abv_min_percent"], abv_max_percent=item["abv_max_percent"])
        if selected is not None:
            task["field_leads"] = selected[uid]["fields"]
            if selected[uid].get("directory_record"):
                task["directory_record"] = selected[uid]["directory_record"]
        reopened = {f: leads.pop((uid, f)) for f in fields if (uid, f) in leads}
        if reopened:
            task["new_evidence"] = reopened
        by_producer[item["category"], item["producer_id"] or uid].append(task)
    if leads:
        raise ValueError("Reopened field outside lead selection")
    groups = defaultdict(deque)
    for (category, _), batch in by_producer.items():
        batch.sort(key=lambda t: ("new_evidence" not in t, -len(t["fields"]), t["id"]))
        groups[category].append(batch)
    return _batches(groups, size)


def plan_current(view, job, size, limit, *, evidence_db, reopen=(), field_leads=None):
    """Validate and claim a batch together. A second planner needs a fresh view."""
    import fcntl
    import os
    import sqlite3
    import tempfile
    from contextlib import closing
    from tools.catalog.state import sha, verified_view

    if limit < 1 or not job.parent.is_dir():
        raise ValueError("Expected positive limit and existing collection root")
    lock = os.open(job.parent, os.O_RDONLY)
    try:
        fcntl.flock(lock, fcntl.LOCK_EX)
        paths = verified_view(view, current=True)
        if (
            job.exists()
            or job.parent.resolve() != paths["collect"]
            or Path(evidence_db).resolve() != paths["archive"]
        ):
            raise ValueError(
                "Expected new job in the audited collection with the same evidence archive"
            )
        batches = current_batches(read([view / "state.jsonl"]), size, reopen, field_leads)
        inputs = []
        for n, batch in enumerate(batches[:limit], 1):
            for item in batch:
                inputs.append(dict(item, case=len(inputs) + 1, batch=n))
        if not inputs:
            return dict(selected_ids=0, selected_fields=0)
        with closing(sqlite3.connect(paths["archive"].as_uri() + "?mode=ro", uri=True)) as db:
            db.row_factory = sqlite3.Row
            local = list(prior(db, inputs, job.name))
        with tempfile.TemporaryDirectory(dir=job.parent) as temp:
            staged = Path(temp) / "job"
            staged.mkdir()
            save(staged / "inputs.jsonl", inputs)
            for n in range(1, min(limit, len(batches)) + 1):
                save(staged / f"in_{n}.jsonl", [t for t in inputs if t["batch"] == n])
            if local:
                save(staged / "local_evidence.jsonl", local)
            save(
                staged / "assignment.json",
                [
                    dict(
                        status="active",
                        manifest=sha(view / "manifest.json"),
                        archive=str(paths["archive"]),
                        inputs=sha(staged / "inputs.jsonl"),
                    )
                ],
            )
            verified_view(view)
            staged.rename(job)
        return dict(
            selected_ids=len(inputs),
            selected_fields=sum(len(t["fields"]) for t in inputs),
            local_first=sum(r["route"] == "local_first" for r in local),
        )
    finally:
        os.close(lock)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--job", type=Path, required=True)
    parser.add_argument("--evidence-db", type=Path, default=default_db())
    parser.add_argument("--state", type=Path, help="Current audited catalog view")
    parser.add_argument("--step", choices=("plan", "terra", "sol", "finish"), default="plan")
    parser.add_argument("--temp", type=Path)
    parser.add_argument("--raw", type=Path, nargs="+")
    parser.add_argument("--reopen", type=Path)
    parser.add_argument("--estimates",action="store_true",help="Only legacy display estimates")
    parser.add_argument(
        "--field-leads",
        type=Path,
        help="Plan only listed same-scope fields. All other gaps stay in the queue.",
    )
    parser.add_argument("--size", type=int, default=12)
    parser.add_argument("--sample-percent", type=int, default=10)
    parser.add_argument("--checks", type=Path)
    parser.add_argument("--limit", type=int, default=2)
    args = parser.parse_args()
    if args.step != "plan":
        if (args.job / "assignment.json").exists():
            check_assignment(args.job, args.evidence_db)
        if not args.temp or not args.raw:
            parser.error("Need --temp and --raw for reviews")
        print(
            canonical_json(
                stage(
                    args.job,
                    args.temp,
                    args.raw,
                    args.step,
                    sample_percent=args.sample_percent,
                    checks=read([args.checks]) if args.checks else (),
                    evidence_db=args.evidence_db,
                )
            )
        )
        return
    if args.evidence_db.name=="rows.sqlite3":
        from tools.catalog.manage.work import plan as plan_local
        if args.state:
            parser.error("the managed database owns assignments")
        print(canonical_json(plan_local(
            args.evidence_db,args.job,args.size,args.limit,
            estimates=args.estimates,reopen=list(read([args.reopen])) if args.reopen else (),
            leads=read([args.field_leads]) if args.field_leads else None,
        )))
        return
    if not args.state:
        parser.error("Need --state to plan from a complete, reconciled catalog")
    print(canonical_json(plan_current(
        args.state, args.job, args.size, args.limit, evidence_db=args.evidence_db,
        reopen=read([args.reopen]) if args.reopen else (),
        field_leads=read([args.field_leads]) if args.field_leads else None,
    )))


if __name__ == "__main__":
    main()
