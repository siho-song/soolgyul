"""Index past working files as history, never as freshly verified web evidence."""

from __future__ import annotations

import json
from collections import Counter

from tools.catalog.evidence_store import (
    digest,
    document,
    job_date,
    public_url,
    record,
    target,
)

IMPORT_VERSION = "3"


def lines(path):
    with path.open(encoding="utf8") as stream:
        for n, line in enumerate(stream, 1):
            if line.strip():
                try:
                    yield n, json.loads(line)
                except ValueError as exc:
                    raise ValueError(f"Invalid JSON at {path}:{n}") from exc


def search_targets(job):
    targets = {}
    for _, t in lines(job / "queue.jsonl"):
        key = t["seq"]
        prev = targets.setdefault(key, {**t, "fields": []})
        if target(prev) != target(t) or t["field"] in prev["fields"]:
            raise ValueError("Ambiguous prior search scope")
        prev["fields"].append(t["field"])
    return targets


def import_links(db, job, path):
    targets = search_targets(job)
    expected = {(t["seq"], t["field"]) for _, t in lines(job / "search.jsonl")}
    counts = Counter()
    for _, entry in lines(path):
        seq, field = entry["seq"], entry["field"]
        row = targets[seq]
        expected.remove((seq, field))
        if field not in row["fields"]:
            raise ValueError("Unexpected search field")
        origin = f"search/{seq}"
        record(db, job.name, origin, row, field, "query", {"query": entry["query"]})
        counts["queries"] += 1
        seen = set()
        for rank, url in enumerate(entry["urls"], 1):
            try:
                cleaned = public_url(url)
            except ValueError:
                counts["discarded"] += 1
                continue
            if cleaned in seen:
                continue
            seen.add(cleaned)
            doc = document(db, cleaned, job_date(job.name), "search")
            record(db, job.name, origin, row, field, "lead", {"rank": rank}, doc)
            counts["links"] += 1
    if expected:
        raise ValueError("Incomplete query history")
    return counts


def historical(path, row, targets):
    """Return one or more field indexes, preserving the original scope and verdict."""
    if not isinstance(row, dict):
        return
    name = path.stem
    if name.startswith("out_"):
        if row.get("id") and row.get("rule_result"):
            # A format/rule scan is not a new source or a completed search.
            for field, state in (row.get("proposals") or {}).items():
                yield row, field, "rule_check", {"state": state, "rules": row["rules"]}
        elif row.get("id") and row.get("field") and row.get("result"):
            yield row, row["field"], "history", row
        elif row.get("candidate_id") and row.get("field"):
            item = {
                "id": row["candidate_id"],
                "scope": "discovery",
                "vintage_year": row.get("vintage_year"),
                "parent_id": row.get("parent_id"),
            }
            yield item, row["field"], "discovery", row
        elif (
            row.get("id")
            and row.get("section") in ("aroma", "palate", "finish")
            and row.get("status")
        ):
            kind = "expression" if row.get("expression") else "tag_candidate"
            yield row, row["section"] + "_tags", kind, row
        elif row.get("id") and row.get("field") and ("value" in row or "claim" in row):
            yield row, row["field"], "candidate", row
        elif row.get("id") and "action" in row:
            yield row, "name_ko", "candidate", row
        elif row.get("id") and "changes" in row and "category_key" in row:
            yield (
                {"id": row["id"], "scope": "producer"},
                "producer_knowledge",
                "candidate",
                row,
            )
        elif row.get("id") and "url" in row:
            for name, field in [
                ("peat", "peat_details"),
                ("peated", "peat_details"),
                ("step", "sweetness"),
                ("recipe", "ingredients"),
                ("casks", "cask_details"),
                ("distillation_pressure", "making"),
                ("korea", "korea_sale_seen"),
                ("found", "suggested_price_won"),
                ("band", "price_band"),
            ]:
                if name in row:
                    yield row, field, "candidate", row
                    break
        elif row.get("url") and (row.get("site") or row.get("producer_key")):
            item = {
                "id": row.get("producer_key") or digest(row["url"].encode()),
                "scope": "producer" if row.get("producer_key") else "listing",
            }
            yield item, "catalog_identity", "candidate", row
        elif row.get("id") and row.get("field"):
            yield row, row["field"], "candidate", row
        elif row.get("id") and "why" in row and ("row" in row or "same" in row):
            yield row, "catalog_identity", "candidate", row
        elif row.get("url") and row.get("pair"):
            yield (
                {"scope": "comparison", "id": f"{path.parent.name}/{row['pair']}"},
                "catalog_identity",
                "candidate",
                row,
            )
        elif row.get("domain") and row.get("key") and row.get("category"):
            item = "term/" + "/".join(row[k] for k in ("category", "domain", "key"))
            yield {"id": item, "scope": "dictionary"}, row["domain"], "term", row
        return
    if name == "inputs":
        domain = path.parent.name.split("_")[-2]
        if domain == "dictionary":
            item = "term/" + "/".join(row[k] for k in ("category", "domain", "key"))
            yield {"id": item, "scope": "dictionary"}, row["domain"], "term", row
        elif row.get("id") and row.get("evidence_id"):
            fields = {
                "abv": ["abv_percent"],
                "grape": ["grape_variety_keys", "grape_shares"],
            }
            for field in fields.get(domain, [row.get("field")]):
                if field == "grape_shares" and not row.get("grape_shares"):
                    continue
                if field:
                    yield row, field, "observation", row
        return
    if not row.get("id"):
        if (
            name == "observations"
            and row.get("candidate_id")
            and row.get("section") in ("aroma", "palate", "finish")
        ):
            yield (
                {
                    "id": row["candidate_id"],
                    "scope": "discovery",
                    "vintage_year": row.get("vintage_year"),
                },
                row["section"] + "_tags",
                "discovery",
                row,
            )
        return
    if targets and name in {"readings", "decisions", "supplement"}:
        source = targets[row["seq"]]
        if source["id"] != row["id"] or row.get("year") != source.get("year"):
            raise ValueError("Mismatched search target")
        if name == "readings":
            if set(source["fields"]) != set(row["fields"]):
                raise ValueError("Mismatched reading fields")
            for field in row["fields"]:
                yield source, field, "candidate", row
        else:
            for field in row["waiting"]:
                yield source, field, "dictionary_wait", row
            for field in row.get("added", {}):
                yield source, field, "candidate", row
        return
    if name == "notes":
        # Preserve the section and expression, never the surrounding narrative.
        for section in ("aroma", "palate", "finish"):
            facts = [
                {k: obs[k] for k in ("expression", "section", "tag") if k in obs}
                for obs in row.get("observations", [])
                if obs.get("section") == section and obs.get("expression")
            ]
            if facts:
                yield (
                    row,
                    section + "_tags",
                    "observation",
                    {
                        "observations": facts,
                        "ref": row.get("ref"),
                        "status": row.get("status"),
                    },
                )
    elif name == "raw" and isinstance(row.get("answers"), dict):
        for field, answer in row["answers"].items():
            yield row, field, "candidate", {"answer": answer, "case": row["case"]}
    elif name == "wine_archive_results" and row.get("field"):
        yield row, row["field"], "archive_check", row
    elif "_individual" in name and row.get("field") and row.get("result"):
        yield row, row["field"], "individual", row
    elif name in ("name_final", "rename"):
        yield row, "name_ko", "candidate", row
    elif name == "extractions":
        yield row, "grape_shares", "candidate", row
    elif name == "observations" and row.get("section") in ("aroma", "palate", "finish"):
        yield row, row["section"] + "_tags", "observation", row
    elif row.get("field"):
        yield row, row["field"], "candidate", row
    elif (name.startswith("abv") or "_abv_evidence" in path.parent.name) and row.get(
        "observations"
    ):
        yield row, "abv_percent", "candidate", row


def import_jobs(db, jobs):
    counts = Counter()
    for job in jobs:
        files = list(job.glob("out_*.jsonl"))
        files.extend(
            p for p in job.glob("*_individual*.jsonl") if not p.name.startswith("out_")
        )
        extra = [
            "observations",
            "pending",
            "readings",
            "extractions",
            "coverage",
            "notes",
            "raw",
            "wine_archive_results",
            "name_final",
            "rename",
            "sensory_review",
            "sensory_text_review",
            "nose_review",
            "process_review",
            "field_review",
            "corrections",
            "early_sensory",
            "early_process",
            "early_market",
            "alongside",
            "reviews",
            "crosscheck",
            "decisions",
            "observed",
            "abv_inputs",
            "making",
            "grape",
            "abv",
        ]
        for topic in ("abv", "grape", "making"):
            extra.extend([topic + "_decisions", topic + "_recheck"])
        if job.name.endswith("_evidence"):
            extra.append("inputs")
        targets = None
        if job.name.endswith("_source_search") and (job / "queue.jsonl").is_file():
            targets = search_targets(job)
            extra.append("supplement")
        files.extend(job / f"{name}.jsonl" for name in extra)
        for path in sorted(files):
            if not path.is_file():
                continue
            key = f"{job.name}/{path.name}"
            checksum = IMPORT_VERSION + ":" + digest(path.read_bytes())
            if db.execute(
                "SELECT 1 FROM imported WHERE file=? AND digest=?", (key, checksum)
            ).fetchone():
                counts["unchanged_files"] += 1
                continue
            for n, row in lines(path):
                matched = False
                for item, field, kind, data in historical(path, row, targets):
                    doc = None
                    if "url" in data:
                        data = {
                            k: v
                            for k, v in data.items()
                            if k not in ("url", "quote", "note", "evidence")
                        }
                        if row.get("url"):
                            try:
                                url = public_url(row["url"])
                            except ValueError:
                                counts["discarded_addresses"] += 1
                            else:
                                doc = document(db, url, job_date(job.name), "legacy")
                    record(
                        db, job.name, f"{path.name}:{n}", item, field, kind, data, doc
                    )
                    counts[kind] += 1
                    matched = True
                if not matched:
                    counts["unindexed_rows"] += 1
            db.execute("INSERT OR REPLACE INTO imported VALUES(?,?)", (key, checksum))
    return counts
