"""Public names and explicitly verified bottle uses. Never export research or tasting guesses."""

import json
from collections import Counter

from tools.catalog.evidence_store import digest
from tools.catalog.manage import grape_names, store
from tools.catalog.support import canonical_json as encode


def projection(db):
    if grape_names.register(db)["updates"]:
        raise ValueError("refresh grape-names before exporting")
    registry = grape_names.index(db)
    names = {}
    for raw, name in sorted(registry.items()):
        if "key" not in name:
            continue
        key = name["key"]
        entry = names.setdefault(key, dict(key=key, label=name["official_name"], spellings=[]))
        entry["spellings"].append(raw)
    if not names:
        raise ValueError("empty grape dictionary")

    uses = []
    counts = Counter()
    for uid, keys, blocked in db.execute("""
        select i.id, i.grape_variety_keys,
            s.item is null or s.identity_hold or s.scope_changed or j.id is not null
            or coalesce(r.status in ('보류','재확인'),0)
        from item i left join inspection s on s.item=i.id
        left join incoming j on j.id=i.id left join review r on r.item=i.id
        where i.category='wine' order by i.id
    """):
        if not registry.keys() & set(json.loads(keys or "[]")):
            continue
        item = store.flat(store.product(db, uid))
        for raw, name in grape_names.for_item(db, item, registry).items():
            if name["status"] != "usage_evidence":
                counts[name["status"]] += 1
                continue
            if (
                blocked
                or item["publish_status"] != "published"
                or item["wine_item_id"] is not None
                or item["vintage_year"] is not None
                or not item["producer_id"]
                or not item["style_key"]
                or {"grape_variety_keys", "style_key", "producer_key"}.intersection(
                    item["fit_review_fields"] or []
                )
                or len(set(item["grape_variety_keys"])) != len(item["grape_variety_keys"])
            ):
                counts["held"] += 1
                continue
            identity = [
                item[k] for k in ("producer_id", "style_key", "name_ko", "name_en", "grape_variety_keys")
            ]
            uses.append(dict(item_id=uid, raw_key=raw, key=name["key"], identity=identity))
    data = dict(names=[names[k] for k in sorted(names)], uses=uses)
    summary = dict(
        basis=digest(encode(data).encode()),
        cultivars=len(names),
        spellings=sum(len(v["spellings"]) for v in names.values()),
        products=len({u["item_id"] for u in uses}),
        links=len(uses),
        excluded=dict(counts),
    )
    return data, summary


def export(db, out=None, expected=None):
    data, summary = projection(db)
    if out is None and expected is None:
        return summary
    if out is None or expected != summary["basis"]:
        raise ValueError("need --out and fresh grape-service --accept basis")
    payload = encode(data).replace("'", "''")
    with out.open("x", encoding="utf-8") as f:
        f.write("begin;\nset local lock_timeout='5s';\nset local standard_conforming_strings=on;\n")
        f.write(f"select catalog_data.replace_grape_names('{payload}'::jsonb);\ncommit;\n")
    return summary
