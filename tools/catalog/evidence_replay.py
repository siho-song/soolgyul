"""Recompute local review candidates. A match is never permission to publish."""

from __future__ import annotations

import json
from collections import Counter
from decimal import Decimal
from pathlib import Path

from tools.catalog.normalization.labels import sensory_index, text as clean_text
from tools.catalog.sensory import expressions as sense
from tools.catalog.evidence_store import ROOT, digest, lookup
from tools.catalog.support import canonical_json


def rules(folder=None):
    folder = Path(folder or ROOT / "catalog/dictionary")
    grapes = json.loads((folder / "wine.json").read_text())["grapes"]
    words = json.loads((folder / "senses.json").read_text())
    labels = {pair: next(iter(keys)) for pair, keys in sensory_index({"senses": words}).items()
              if len(keys) == 1}
    # A different dictionary checkout, rule implementation or section policy is a new pass.
    folder = Path(__file__).parent
    code = [
        digest((folder / name).read_bytes())
        for name in (
            "evidence_replay.py",
            "sensory/expressions.py",
            "normalization/labels.py",
            "dictionary/project.py",
            "research_batch.py",
            "field_rules/check.py",
            "dictionary/item_facts.py",
        )
    ]

    def version(value):
        return digest(canonical_json([code, value]).encode())

    return {t["key"] for t in grapes}, labels, version(grapes), version(words)


def process(r, data, grapes, labels):
    result = {"review_only": True}
    if r["field"] in ("grape_shares", "grape_variety_keys"):
        proposed = data.get("waiting") or data
        if not isinstance(proposed, dict):
            return None
        keys = proposed.get("grape_variety_keys") or []
        shares = proposed.get("grape_shares") or {}
        if (
            not isinstance(keys, list)
            or not keys
            or not all(isinstance(k, str) for k in keys)
            or not isinstance(shares, dict)
        ):
            return None
        missing = sorted(set(keys) - grapes)
        mismatch = shares and (
            set(keys) != set(shares)
            or any(
                type(n) not in (int, float) or not 0 < n <= 100 for n in shares.values()
            )
            or sum(Decimal(str(n)) for n in shares.values()) != 100
        )
        if missing:
            result.update(state="missing_keys", missing=missing)
        elif (
            len(set(keys)) != len(keys)
            or mismatch
            or proposed.get("complete_grape_list") is False
            or not proposed.get(r["field"])
        ):
            result.update(state="check_composition")
        else:
            result.update(state="review", proposed=proposed.get(r["field"]))
    else:
        section = r["field"].removesuffix("_tags")
        field = r["field"]
        uid = r["item"]
        if (not sense.section(field) or not sense.attributable(data, uid)
                or sense.section(data.get("section", field)) != field):
            return None
        notes = data.get("observations") or [data]
        if not isinstance(notes, list):
            return None
        matches = []
        for note in notes:
            if not sense.attributable(note, uid) or note.get("field", field) != field:
                continue
            text = note.get("expression")
            if (not isinstance(text, str) or not text.strip()
                    or sense.section(note.get("section", note.get("stage"))) != field):
                continue
            key = labels.get((section, clean_text(text).casefold()))
            if sense.note(text) or sense.impression_only(field, key):
                key = None
            matches.append(dict(expression=text, candidate=key, **sense.meaning(text, key)))
        if not matches:
            return None
        result.update(
            state="review" if any(m["candidate"] for m in matches) else "unmapped",
            section=section,
            expressions=matches,
        )
    return result


KINDS = (
    "expression",
    "archived_expression",
    "dictionary_wait",
    "observation",
    "history",
    "individual",
    "decision",
    "extraction",
)


def replay(db, dictionary=None):
    grapes, labels, wine_version, sense_version = rules(dictionary)
    stats = Counter()
    for fields, version in [
        (("grape_shares", "grape_variety_keys"), wine_version),
        (("aroma_tags", "palate_tags", "finish_tags"), sense_version),
    ]:
        rows = db.execute(
            f"""SELECT r.id,r.item,r.field,r.payload FROM record r
             LEFT JOIN processing p ON p.record=r.id AND p.version=?
             WHERE p.record IS NULL AND r.kind IN ({",".join("?" for k in KINDS)})
             AND r.field IN ({",".join("?" for f in fields)})
             AND (r.kind NOT IN ('history','individual','decision') OR json_type(r.payload,'$.observations')='array')""",
            (version, *KINDS, *fields),
        )
        for row in rows:
            computed = process(row, json.loads(row["payload"]), grapes, labels)
            value = computed or {"state": "no_input", "review_only": True}
            db.execute(
                "INSERT INTO processing VALUES(?,?,?)",
                (row["id"], version, canonical_json(value)),
            )
            stats[value["state"]] += 1
    return stats


def prior(db, inputs, job):
    """A routing aid. Only a reviewed decision with the same identity can skip new research."""
    for task in inputs:
        parent = task.get("parent_id", task.get("parent"))
        year = task.get("vintage_year", task.get("year"))
        for field in task["fields"]:
            matches = lookup(db, task, field, omit_job=job)
            context = []
            if task["scope"] in ("published", "staging", "vintage", "missing_vintage"):
                # Some exports key a vintage by the parent and year. A market or
                # bottle size can explain a discrepancy, never certify a match.
                rows = db.execute(
                    """
                    SELECT id,case when kind='archived_note' then
                        json_array(json_extract(payload,'$.archive'),json_extract(payload,'$.position'),
                                   json_extract(payload,'$.basis')) end as pointer FROM record
                    WHERE job<>:job AND field=:field AND kind NOT IN ('lead','query')
                    AND (
                        (item=:item AND year=0 AND parent='' AND release='{}'
                         AND :scope<>'missing_vintage'
                         AND (scope='unscoped' OR (scope='product' AND :scope='published')))
                        OR (:scope IN ('vintage','missing_vintage') AND year=:year
                            AND :year>0 AND :parent<>''
                            AND item IN (:parent,:item) AND parent IN ('',:parent)
                            AND scope IN ('unscoped','vintage','missing_vintage'))
                    ) ORDER BY id DESC""",
                    {
                        "job": job,
                        "field": field,
                        "item": task["id"],
                        "scope": task["scope"],
                        "parent": parent,
                        "year": year,
                    },
                )
                exact = {r["id"] for r in matches}
                seen = set()
                for rid, pointer in rows:
                    if rid in exact or pointer in seen:
                        continue
                    if pointer is not None:
                        seen.add(pointer)
                    context.append(rid)
            if not matches and not context:
                continue
            ids = [r["id"] for r in matches if r["kind"] not in ("lead", "query")]
            sources = sum(r["kind"] in ("passage", "extraction") for r in matches)
            yield {
                "case": task["case"],
                "id": task["id"],
                "field": field,
                "scope": task["scope"],
                "parent_id": parent,
                "vintage_year": year,
                "records": ids,
                "context_records": context,
                "route": "local_first" if ids or context else "search",
                "link_records": [r["id"] for r in matches if r["kind"] == "lead"],
                "passages": sources,
                "links": sum(r["kind"] == "lead" for r in matches),
            }
