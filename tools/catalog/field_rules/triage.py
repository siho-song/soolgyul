"""Read-only catalog screening. Run with --job DIR (inputs.jsonl) --research DIR."""
from __future__ import annotations

import argparse
import datetime
import json
from collections import Counter, defaultdict
from pathlib import Path

from tools.catalog.dictionary.item_facts import grape_key, listed_keys, sake_rice_varieties
from tools.catalog.field_rules import (
    abv_evidence,
    check,
    dictionary_queue,
    grape_evidence,
    import_strength,
    making_evidence,
    producer_review,
    review_queue,
)
from tools.catalog.field_rules.fit_holds import fit_holds
from tools.catalog.field_rules.research_history import History, index_history, records
from tools.catalog.normalization.abv import bounds
from tools.catalog.sensory.level_source_grades import DISPLAY, display_estimates
from tools.catalog.normalization.market import strength_reviews

IDENTITY = {"identity", "vintage_link", "producer", "style_key", "country_code",
            "abv_percent", "vintage_year", "age_statement_years"}
RULE_FIELDS = {"G1": "style_key", "G2": "country_code", "I8": "identity", "C1": "style_key", "C4": "grape_shares", "C5": "vintage_link",
               "N1": "abv_percent", "N4": "country_code", "N5": "producer", "N6": "region"}
LIST_FIELDS = {
    "ingredient_keys": {"ingredient_keys", "rice_varieties"},
    "grape_variety_keys": {"grape_variety_keys", "grape_shares"},
    "production_process_keys": {"process", "cask_details", "cask_finishing", "peat_details",
                                "pasteurisation", "distillation_pressure", "undiluted", "nigori",
                                "sparkling_method", "oak_use"},
}
ROUTES = ("conflict", "research", "held", "internal", "previous", "companion", "clear")


def read_inputs(job: Path, research: Path):
    items = {}
    for _, item in records(job / "inputs.jsonl"):
        if item["id"] in items:
            raise ValueError(f"Duplicate input: {item['id']}")
        items[item["id"]] = item
    for path in sorted(research.glob("snapshot_*.jsonl")):
        for _, old in records(path):
            item = items[old[0]]
            if "name_ko" in item or [item[k] for k in (
                    "category", "publish_status", "wine_item_id", "vintage_year",
                    "country_code", "abv_percent")] != [*old[1:5], old[7], old[8]]:
                raise ValueError(f"Duplicate or stale research snapshot: {old[0]}")
            item["name_ko"], item["name_en"] = old[5:7]
            item["producer_en"] = old[11] if len(old) > 11 else None
    if not items or any("name_ko" not in item for item in items.values()):
        raise ValueError("Missing research snapshot")
    return items


def estimated_levels(item):
    """Read both the original exports and profiles after the display migration."""
    return list(display_estimates(item))


def inspection(items, vocab, year, profiles=None, *, estimates=None, formatting=False):
    def catalog():
        for profile in dictionary_queue.tag_rows(items, profiles):
            item = items[profile["id"]]
            row = {"item": dict(item, category={"category_key": item["category"]})}
            for key in (*check.LEVELS, "level_sources", DISPLAY, *check.TAG_FIELDS):
                if key in profile or key in item:
                    row[key] = profile.get(key, item.get(key))
            if estimates is not None and (levels := estimated_levels(row)):
                estimates[item["id"]] = levels
            yield row

    return check.check(catalog(), vocab, this_year=year, include_formatting=formatting)


def issues(items, vocab, year, profiles=None, *, estimates=None):
    return issues_from_report(inspection(items, vocab, year, profiles, estimates=estimates))


def issues_from_report(report):
    by_id = defaultdict(dict)
    for uid, fields in report.field_hits.items():
        by_id[uid].update(fields)
    for rule in (*RULE_FIELDS, "C6", "C7", "N3", "I9"):
        for uid, _, detail in report.hits.get(rule, []):
            by_id[uid].setdefault(rule, []).append(detail)
    return by_id


def missing(item):
    """Standalone core fields and questions to add to the next matching source."""
    primary, companion = set(), set()
    category, style = item["category"], item["style_key"]
    proc = set(listed_keys(item["production_process_keys"]))
    ingredients = listed_keys(item["ingredient_keys"])
    if bounds(item) is None:
        primary.add("abv_percent")
    if category == "wine":
        if not item["region_key"]:
            primary.add("region")
        if not item["grape_variety_keys"]:
            target = companion if style in ("vermouth", "flavored_wine") else primary
            target.add("grape_variety_keys")
        if style == "sparkling_wine" and not proc & making_evidence.SPARKLING:
            companion.add("sparkling_method")
        if "oak_wood" not in proc:
            companion.add("oak_use")
    elif category == "whisky":
        if not any(making_evidence.is_cask(k) for k in proc):
            primary.add("cask_details")
        if not proc & making_evidence.PEAT_KEYS:
            primary.add("peat_details")
        if "cask_finishing" not in proc:
            companion.add("cask_finishing")
        if item["age_statement_years"] is None and not (item.get("making_details") or {}).get("age_nas"):
            companion.add("age_statement_or_nas")
    elif category in ("sake", "korean_traditional"):
        if category == "sake":
            if not any(isinstance(k, str) and k in sake_rice_varieties() for k in ingredients):
                primary.add("rice_varieties")
            if item["rice_polishing_percent"] is None:
                primary.add("rice_polishing_percent")
            if "undiluted" not in proc:
                companion.add("undiluted")
            if "coarse_filtered" not in proc:
                companion.add("nigori")
        elif not ingredients or making_evidence.only_fermentation_inputs(ingredients):
            primary.add("ingredient_keys")
        if (category == "sake" or style in ("takju", "yakju", "korean_cheongju")) and not (
                proc & {"pasteurised", "unpasteurised"}):
            companion.add("pasteurisation")
        if style == "distilled_soju" and not proc & {"atmospheric_distillation", "vacuum_distillation"}:
            companion.add("distillation_pressure")
    else:
        raise ValueError(f"Unrecognized category: {category}")
    return primary, companion


def classify(item, rules, history: History, *, strength=None, blends=(), making=(), estimates=()):
    primary, companion = missing(item)
    companion.update(estimates)
    if item.get("suggested_price_estimated") or (
        item.get("legacy_price_estimate") and item.get("suggested_price_won") is None
    ):
        companion.add("suggested_price_won")
    internal = {}
    checks = history.strength_checks.copy()
    if item.get("abv_needs_review", False) is not False:
        checks.add("needs_review")
    if strength and strength["state"] == "review":
        checks.add("needs_review")
    if checks and not (strength and strength["state"] == "held"):
        internal["abv_percent"] = sorted(checks)
        if history.label_abv:
            internal["label_abv"] = dict(sorted(history.label_abv.items()))
    for rule in rules:
        if rule in RULE_FIELDS:
            primary.add(RULE_FIELDS[rule])
        elif rule in ("I9", "N3"):
            primary.add("vintage_year" if any("빈티지" in s for s in rules[rule]) else "age_statement_years")
        elif rule in (*check.FIELD_RULES, "C6", "C7"):
            internal[rule] = rules[rule]
    if "C4" in rules:
        grapes = {grape_key(g) for g in listed_keys(item["grape_variety_keys"])}
        shares = item.get("grape_shares")
        if isinstance(shares, dict) and {grape_key(g) for g in shares} - grapes:
            primary.add("grape_variety_keys")
    if "process" in history.leads and "process" not in history.checked:
        primary.add("process")
    if history.differences:
        internal["grape_difference"] = {
            "previous": history.checked.get("grape_variety_keys") or history.local.get("grape_variety_keys"),
            **{k: len(values) for k, values in history.differences.items()},
        }
    if history.pilot:
        primary.update(history.pilot)
        if history.pilot.get("process") == "oak_ageing" and "process" in history.checked:
            companion.discard("oak_use")
    primary.update(history.conflicts)
    primary.update(history.local.keys() & IDENTITY)
    # An existing value does not resolve an earlier hold. Surface the exact field
    # even on products with no missing facts, without reassigning the investigation.
    tracked = IDENTITY | {"region"} | ({"grape_variety_keys", "grape_shares"} if item["category"] == "wine"
                          else {k for k in making_evidence.FIELDS[item["category"]]
                                if making_evidence.applicable(item, k)})
    primary.update((history.held.keys() - history.checked.keys()) & tracked)
    primary.update(history.audit_holds)
    if "*" in history.held and "identity" not in history.held:
        entry, need = history.held["*"]
        internal["unscoped_hold"] = {"previous": entry, "next_evidence": need}
    companion -= primary
    fields = {}
    for key in sorted(primary | companion, key=lambda k: (k not in IDENTITY, k)):
        hold = history.held.get(key)
        if key == "rice_varieties" and not hold:
            hold = history.held.get("ingredient_keys")
        if key == "grape_variety_keys" and "C4" in rules and not item.get("vintage_year") and not hold:
            hold = history.held.get("grape_shares")
        previous = history.checked.get(key)
        if key in history.conflicts:
            decision = {"route": "conflict", "reason": "inconsistent_facts", "previous": previous}
        elif key in history.audit_holds:
            decision = {"route": "held", "reason": "sample_discrepancy",
                        "previous": hold[0], "next_evidence": hold[1]}
        elif previous:
            decision = {"route": "previous", "previous": previous}
            if key in history.pilot:
                decision["finding"] = history.pilot[key]
        elif key in history.local:
            decision = {"route": "internal", "reason": "existing_evidence",
                        "previous": history.local[key]}
        elif hold or history.held.get("identity") or history.held.get("*"):
            entry, need = hold or history.held.get("identity") or history.held["*"]
            decision = {"route": "held", "reason": "already_deferred", "previous": entry,
                        "next_evidence": need}
        elif key == "grape_shares" and not item.get("vintage_year"):
            decision = {"route": "held", "reason": "missing_release_key",
                        "next_evidence": "해당 병의 연도 또는 제품 전체에 적용되는 배합표"}
        elif not check.product_name(item) or (
                item["publish_status"] == "vintage" and not item["vintage_year"] and key != "vintage_link"):
            decision = {"route": "held", "reason": "missing_identity",
                        "next_evidence": "상품명과 해당 출시분을 식별할 라벨"}
        elif key in companion:
            reason = "replace_kind_estimate" if key in estimates else "check_with_product_source"
            decision = {"route": "companion", "reason": reason}
        else:
            decision = {"route": "research", "reason": "field_lead" if key in history.leads else
                        "identity_check" if key in IDENTITY else "core_fact"}
        fields[key] = decision
    # A previous source check does not repair a link still rejected by the reader.
    for rule in ("C5", "N6"):
        if rule in rules:
            fields[RULE_FIELDS[rule]]["rules"] = {rule: rules[rule]}
    if not strength and (checks or "N1" in rules) and fields.get("abv_percent", {}).get("route") == "previous":
        fields["abv_percent"].update(route="internal", reason="abv_review")
    if strength:
        state = strength["state"]
        if state == "held":
            fields["abv_percent"] = {"route": "held", "reason": strength["reason_key"],
                                     "next_evidence": strength["next_evidence"]}
        elif state in ("review", "candidate"):
            fields["abv_percent"] = {"route": "internal", "reason": "abv_" + state}
    for result in (*blends, *making):
        field, state = result["field"], result["state"]
        if field == making_evidence.AGE:
            fields.pop("age_statement_years", None)
        if state == "held":
            fields[field] = {"route": "held", "reason": result["reason_key"],
                             "next_evidence": result["next_evidence"]}
            if "previous" in result:
                fields[field]["previous"] = result["previous"]
        elif state in ("review", "candidate"):
            prefix = "grape_" if item["category"] == "wine" else "making_"
            if (field == making_evidence.INGREDIENTS and "missing_main_ingredient" in result["reasons"]
                    and not result["observations"] and fields.get(field, {}).get("route") == "research"):
                fields[field]["reason"] = "missing_main_ingredient"
            else:
                fields[field] = {"route": "internal", "reason": prefix + state}
        elif state == "retained" and field in fields:
            fields[field] = {"route": "internal", "reason": "existing_evidence"}
        elif state in ("consistent", "not_applicable"):
            fields.pop(field, None)
    # A malformed list is not an empty field. Inspect the raw value before collecting it again.
    if "C2" in rules:
        for source, affected in LIST_FIELDS.items():
            raw = item.get(source)
            if raw is None or listed_keys(raw) == raw:
                continue
            for key in affected & fields.keys():
                if fields[key]["route"] in ("research", "companion"):
                    fields[key] = {"route": "internal", "reason": "malformed_list"}
    if "C7" in rules:
        for key in making_evidence.invalid_amounts(item).keys() & fields.keys():
            if fields[key]["route"] in ("research", "companion"):
                fields[key] = {"route": "internal", "reason": "invalid_making_amounts"}
    # Resolve an ambiguous product first. Do not dispatch the same bottle to two workers.
    blocked = any(k in ("identity", "producer", "vintage_link", "style_key", "vintage_year")
                  and v["route"] in ("held", "research") for k, v in fields.items())
    for key in estimates:
        if fields[key]["route"] == "companion" and (
                blocked or any(key in internal.get(rule, {}) for rule in ("S1", "S3"))):
            fields[key]["route"] = "internal"
    if blocked:
        for k, v in fields.items():
            if k not in IDENTITY and v["route"] == "research":
                fields[k] = {"route": "held", "reason": "identity_first",
                             "next_evidence": "해당 상품과 출시분 식별 완료"}
    routes = {v["route"] for v in fields.values()}
    if "unscoped_hold" in internal:
        routes.add("held")
    if internal:
        routes.add("internal")
    route = next((name for name in ROUTES if name in routes), "clear")
    return {"id": item["id"], "category": item["category"], "scope": item["publish_status"],
            "vintage_year": item["vintage_year"], "parent_id": item["wine_item_id"],
            "producer": item["producer_key"], "route": route, "fields": fields,
            "rules": sorted(rules), "internal": internal}


def priority(row):
    active = {k: d for k, d in row["fields"].items() if d["route"] in ("conflict", "research")}
    return (row["route"] != "conflict", not bool(IDENTITY & active.keys()),
            not any(d["reason"] == "field_lead" for d in active.values()),
            -len(active), row["producer"] or "", row["id"])


def dispatch(rows):
    """Interleave drinks within each priority tier, keeping producer batches together."""
    groups = defaultdict(list)
    for row in rows:
        if row["route"] in ("conflict", "research"):
            groups[priority(row)[:3], row["category"], row["producer"] or row["id"]].append(row)
    batches = defaultdict(lambda: defaultdict(list))
    for (rank, category, _), group in groups.items():
        batches[rank][category].append(sorted(group, key=priority))
    for rank in sorted(batches):
        drinks = batches[rank]
        for groups in drinks.values():
            groups.sort(key=lambda batch: priority(batch[0]), reverse=True)
        while any(drinks.values()):
            for category in sorted(drinks):
                if drinks[category]:
                    yield from drinks[category].pop()


def assignment(row, item):
    """Exclude held and already checked fields from the worker input."""
    fields = row["fields"]
    return {**{k: row[k] for k in ("id", "category", "scope", "vintage_year", "parent_id", "producer", "route")},
            "name_ko": item["name_ko"], "name_en": item["name_en"], "style_key": item["style_key"],
            "fields": {k: v for k, v in fields.items() if v["route"] in ("conflict", "research")},
            "alongside": [k for k, v in fields.items() if v["route"] == "companion"]}


def review_log(rows):
    """Selection is not evidence. Only log reuse or a specific hold."""
    for row in rows:
        for key, detail in row["fields"].items():
            if detail["route"] not in ("held", "previous"):
                continue
            ids = ({"ids": [row["id"], row["parent_id"]]} if key == "vintage_link" and row["parent_id"]
                   else {"id": row["id"]})
            info = {**ids, "field": key, "scope": row["scope"], "vintage_year": row["vintage_year"],
                    "review_only": True}
            if "previous" in detail:
                info["previous"] = detail["previous"]
            if detail["route"] == "held":
                yield dict(info, result="deferred", reason_key=detail["reason"],
                           reason="추가 근거가 필요해 개별 조사에서 제외", next_evidence=detail["next_evidence"])
            else:
                yield dict(info, result="reused", reason="같은 범위의 기존 조사 판단 재사용")


def strength_work(rows):
    """Review the strongest disagreements first, independently of unrelated tasks."""
    order = ("prior_difference", "same_year_difference", "release_year_changed", "label_difference", "unscoped_difference",
             "outside_range", "different_number", "multiple_values", "needs_review",
             "vintage_only_value", "midpoint_candidate")
    work = []
    for row in rows:
        checks = row["internal"].get("abv_percent")
        if checks:
            review = {"id": row["id"], "producer": row["producer"], "checks": checks,
                      "priority_reason": next(reason for reason in order if reason in checks)}
            if "label_abv" in row["internal"]:
                review["label_abv"] = row["internal"]["label_abv"]
            work.append(review)
    return sorted(work, key=lambda r: (order.index(r["priority_reason"]), r["producer"] or "", r["id"]))


def write_rows(path, rows):
    with path.open("w", encoding="utf-8") as stream:
        for row in rows:
            print(json.dumps(row, ensure_ascii=False, separators=(",", ":")), file=stream)


def main():
    parser = argparse.ArgumentParser(description=__doc__, epilog=dictionary_queue.__doc__)
    parser.add_argument("--job", type=Path, required=True)
    parser.add_argument("--output", type=Path, help="Separate screening job directory (defaults to --job)")
    parser.add_argument("--research", type=Path, required=True)
    parser.add_argument("--wine-details", type=Path, help="Original wine detail JSONL indexed by detail ID")
    parser.add_argument("--wine-abv", type=Path, help="Product IDs, imported ABV and dated observations (JSONL)")
    parser.add_argument("--discovery", type=Path, help="Discovery job with normalized import labels and matches")
    parser.add_argument("--producer-directory", type=Path, action="append", default=[],
                        help="Producer IDs and names or previously reviewed directory leads (JSONL)")
    parser.add_argument("--registrations", type=Path, help="Original product identities for producer reviews")
    parser.add_argument("--producer-reviews", type=Path, help="Product-specific producer decisions (JSONL)")
    parser.add_argument("--profiles", type=Path, help="Matching ID and three tag lists per row (profiles.jsonl)")
    parser.add_argument("--dictionary-only", action="store_true", help="Refresh only dictionary_queue.jsonl")
    parser.add_argument("--year", type=int, default=datetime.date.today().year)
    args = parser.parse_args()
    if bool(args.registrations) != bool(args.producer_reviews):
        parser.error("Producer reviews require their original registration inputs")
    output = args.output or args.job
    if output.resolve().name.endswith(("_abv_evidence", "_grape_evidence", "_making_evidence", "_dictionary_evidence")):
        parser.error("Use a separate screening directory to preserve observations and reviews.")
    if output.resolve() == args.research.resolve():
        parser.error("Use a separate output job to preserve existing research.")
    if args.discovery and output.resolve() == args.discovery.resolve():
        parser.error("Keep the discovery job separate from the screening output.")
    if not args.dictionary_only and (output / "out_1.jsonl").exists() and not (output / "screened.jsonl").exists():
        parser.error("Refusing to overwrite a different collection job.")
    items = read_inputs(args.job, args.research)
    profiles = args.profiles or next((p for p in (args.job / "profiles.jsonl", output / "profiles.jsonl")
                                      if p.exists()), None)
    dictionary = dictionary_queue.build(items, args.research.parent, profiles)
    print("dictionary", dict(Counter(r["route"] for r in dictionary)),
          "profiles", profiles or ("inline" if any("aroma_tags" in i for i in items.values()) else "not supplied"))
    if args.dictionary_only:
        output.mkdir(parents=True, exist_ok=True)
        write_rows(output / "dictionary_queue.jsonl", dictionary)
        return
    vocab = check.Vocab.load()
    estimates = {}
    problems = issues(items, vocab, args.year, profiles, estimates=estimates)
    originals = {}
    if args.registrations:
        for _, row in records(args.registrations):
            if row["id"] in originals:
                raise ValueError("Duplicate registration ID")
            originals[row["id"]] = row
    makers = producer_review.review(
        items, (r for path in args.producer_directory for _, r in records(path)), originals,
        (r for _, r in records(args.producer_reviews)) if args.producer_reviews else (),
    )
    # Read evolving batch results after the expensive catalog-only checks.
    prior = index_history(items, args.research, wine_details=args.wine_details, wine_abv=args.wine_abv)
    labels = list(import_strength.label_checks(args.discovery, items)) if args.discovery else []
    filings = import_strength.link_labels(labels, prior)
    strengths = abv_evidence.screen(items, args.research.parent, prior, problems, filings=filings)
    blends = grape_evidence.screen(items, args.research.parent, prior, problems, vocab.grapes)
    making = making_evidence.screen(items, args.research.parent, prior, problems, vocab)
    making_by_id = defaultdict(list)
    for result in making:
        making_by_id[result["id"]].append(result)
    by_bottle = defaultdict(list)
    for result in blends:
        if result["target_id"] is not None:
            by_bottle[result["target_id"]].append(result)
    by_target = {r["target_id"]: r for r in strengths if r["target_id"] is not None}
    decisions = [classify(item, problems.get(uid, {}), prior.get(uid) or History(),
                          strength=by_target.get(uid), blends=by_bottle.get(uid, ()),
                          making=making_by_id.get(uid, ()), estimates=estimates.get(uid, ()))
                 for uid, item in items.items()]
    tasks = [assignment(r, items[r["id"]]) for r in dispatch(decisions)]
    signals = strength_work(decisions)
    topics = (("abv", strengths), ("grape", blends), ("making", making))
    queue = list(review_queue.combine(items, decisions, tasks, signals, topics,
                                      review_queue.grape_traces(args.research.parent),
                                      makers=makers,
                                      market=strength_reviews(args.discovery, items) if args.discovery else ()))
    output.mkdir(parents=True, exist_ok=True)
    write_rows(output / "screened.jsonl", decisions)
    write_rows(output / "candidates.jsonl", tasks)
    write_rows(output / "review_queue.jsonl", queue)
    write_rows(output / "fit_holds.jsonl", fit_holds(items, topics, signals))
    write_rows(output / "dictionary_queue.jsonl", dictionary)
    write_rows(output / "abv_review.jsonl", signals)
    write_rows(output / "label_checks.jsonl", labels)
    for topic, results in topics:
        write_rows(output / f"{topic}_decisions.jsonl", results)
        write_rows(output / f"{topic}_candidates.jsonl", (r for r in results if r["state"] == "candidate"))
        write_rows(output / f"{topic}_recheck.jsonl", (r for r in results if r["state"] == "review"))
    write_rows(output / "out_1.jsonl", review_log(decisions))
    counts = defaultdict(Counter)
    for r in decisions:
        counts[r["category"], r["scope"]][r["route"]] += 1
    for group, stats in sorted(counts.items()):
        print(*group, stats.total(), dict(stats))
    print("candidates", len(tasks), "producer groups",
          len({(r["category"], r["producer"] or r["id"]) for r in tasks}))


if __name__ == "__main__":
    main()
