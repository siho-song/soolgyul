"""Match reviewed maker names to scoped directory leads. A name never assigns a producer ID."""

from collections import defaultdict
import re

from tools.label_bench.match.fold import fold

ROLES = {"wine": "winery", "sake": "brewery", "korean_traditional": "manufacturer"}
LEGAL = re.compile(r"^(?:(?:농업회사법인|주식회사|유한회사|㈜|\(주\)|\(농\))\s*)+"
                   r"|(?:\s*(?:주식회사|㈜|\(주\)|\b(?:co\.?,?\s*)?ltd\.?))+$", re.I)


def role(item):
    if item["category"] == "whisky":
        if item.get("style_key") in ("blended_whisky", "blended_malt_whisky"):
            return "brand"
        if item.get("style_key") in ("single_malt_whisky", "single_pot_still_whisky"):
            return "distillery"
        return "distillery_or_brand"
    return ROLES[item["category"]]


def name_forms(value):
    parts = [value.get(k) for k in ("ko", "en", "native")] if isinstance(value, dict) else [value]
    return {key for part in parts if isinstance(part, str) and
            (key := fold(LEGAL.sub("", part.strip())).replace(" ", ""))}


def review(items, directory, originals, decisions):
    """Scope candidates by observed drink and country, plus the exact registration reviewed."""
    scopes = defaultdict(set)
    for item in items.values():
        if item.get("producer_id") and item.get("country_code"):
            scopes[item["producer_id"]].add((item["category"], item["country_code"]))
    index, leads = defaultdict(set), defaultdict(set)
    for producer in directory:
        pid = producer["id"]
        labels = [producer.get(k) for k in ("name_en", "name_ko", "name_native")]
        labels.extend(producer.get("other_names") or ())
        for category, country in scopes[pid]:
            for name in labels:
                for form in name_forms(name):
                    index[category, country, form].add(pid)
            for uid in producer.get("matches", ()):
                leads[uid, category, country].add(pid)

    reviewed = {}
    for decision in decisions:
        if decision["field"] != "producer":
            continue
        uid = decision["id"]
        if uid in reviewed and reviewed[uid] != decision:
            raise ValueError(f"Conflicting producer decisions for {uid}")
        reviewed[uid] = decision
    for uid, item in items.items():
        if item.get("producer_id") or item.get("producer_key"):
            continue
        decision = reviewed.get(uid, {})
        original = originals.get(uid)
        name = decision.get("value")
        forms = name_forms(name)
        candidates = set()
        if decision.get("result") != "confirmed" or not decision.get("reason") or not forms:
            state = "verify_maker"
        elif (not original or original["id"] != uid or decision.get("scope") != item["publish_status"]
              or decision.get("vintage_year") != item.get("vintage_year")
              or original.get("country", original.get("country_code")) != item.get("country_code")
              or any(original.get(k) != item.get(k) for k in (
                  "category", "publish_status", "vintage_year", "wine_item_id"))
              or not (original.get("name_ko") or original.get("name_en"))
              or any(original.get(k) is not None and original[k] != item.get(k)
                     for k in ("name_ko", "name_en", "style_key", "abv_percent"))):
            state = "verify_identity"
        else:
            category, country = item["category"], item.get("country_code")
            candidates.update(leads[uid, category, country])
            for form in forms:
                candidates.update(index[category, country, form])
            state = ("multiple_candidates" if len(candidates) > 1 else
                     "verify_candidate" if candidates else "no_candidate")
        yield dict(id=uid, role=role(item), state=state, reviewed_name=name, candidates=sorted(candidates),
                   previous=decision.get("src") or decision.get("ref"), review_only=True)
