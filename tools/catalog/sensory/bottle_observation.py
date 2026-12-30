"""Typed bottle evidence in the local record store. These are not app profile columns."""

import re
from functools import cache

from tools.catalog.dictionary import project
from tools.catalog.sensory.level_source_grades import valid_level

# A field name alone does not identify what was measured. The sake gauge
# describes richness. A savory note, chemical assay or SMV cannot fill it.
GAUGES = {
    "peat": "perceived_peat",
    "spice": "perceived_stimulation",
    "umami": "perceived_richness",
}
METHODS = {"yeast_strain": "sake", "distillation_count": "whisky"}
EXTRA = GAUGES.keys() | METHODS.keys()


@cache
def visible(category, style):
    sheet = project.gauges()
    fields = project.catalog_names(sheet)
    return frozenset(
        fields[g["axis"]]
        for g in sheet["kinds"][category]["palate"]
        if ("styles" not in g.get("show", {}) or style in g["show"]["styles"])
        and style not in g.get("show", {}).get("except_styles", ())
    )


def read(item, field, observation):
    """Require a specific, matching measurement, not a converted estimate."""
    a = observation
    if (
        not isinstance(a, dict)
        or a.get("field") != field
        or a.get("applies_to") != "bottle"
        or a.get("status") != "verified"
        or a.get("method") != "direct"
    ):
        raise ValueError("expected verified direct bottle evidence")
    value = a.get("value")
    keys = {"method", "field", "value", "schema", "status", "applies_to"}
    if field in GAUGES:
        keys.update(("series", "basis", "unit", "scale"))
        if (
            field not in visible(item["category"], item["style_key"])
            or a.get("schema") != "sensory.v1"
            or a.get("series") != "gauge_v2"
            or a.get("basis") != GAUGES[field]
            or a.get("unit") != "score"
            or a.get("scale") != ["1", "5"]
            or not valid_level(value)
        ):
            raise ValueError("incompatible gauge, scale or sensory meaning")
    elif field in METHODS:
        if (
            item["category"] != METHODS[field]
            or a.get("schema") != "making.v1"
            or (field == "distillation_count" and (type(value) is not int or value < 1))
            or (
                field == "yeast_strain"
                and (
                    not isinstance(value, str)
                    or not re.fullmatch(r"[\w][\w .()-]{0,78}[\w)]", value)
                    or value.casefold() in {"unknown", "미상", "불명", "미공개", "효모", "yeast"}
                )
            )
        ):
            raise ValueError("incompatible manufacturing observation")
    else:
        raise ValueError("unknown extended field")
    if a.keys() != keys:
        raise ValueError("unexpected attributes on direct measurement")
    return value


def validate_capture(db, row):
    from tools.catalog.manage import store, work

    item = store.flat(store.product(db, row["id"]))
    if (
        item["publish_status"] != "published"
        or row["scope"] != "published"
        or item.get("wine_item_id")
        or item.get("vintage_year")
        or any(row.get(k) is not None for k in ("market", "ml", "release"))
        or work.identity(item) != row.get("catalog_identity")
        or row.get("result") != "confirmed"
        or row.get("reason")
        or row.get("risks")
        or row.get("estimated")
        or row.get("grade") is not None
        or row.get("source_type") != "producer"
        or row.get("reason_key")
        or row.get("next_evidence")
        or row.keys()
        & {
            "value",
            "expression",
            "unit",
            "scale",
            "upper_exclusive",
            "grape_variety_keys",
            "grape_shares",
            "making_amounts",
            "abv_percent",
        }
        or any(not isinstance(row.get(k), str) or not row[k].strip() for k in ("title", "section"))
        or not isinstance(row.get("observations"), list)
        or len(row["observations"]) != 1
    ):
        raise ValueError("extended evidence requires a matching product, scope and section")
    return read(item, row["field"], row["observations"][0])


def current_values(db, uid):
    """Keep only non-conflicting, bottle-specific values from directly captured evidence."""
    import json
    from collections import defaultdict

    readings = defaultdict(set)
    for field, scope, raw in db.execute(
        """select field,scope,payload from record where item=? and kind='extraction' and doc is not null
           and parent='' and year=0 and release='{}'""",
        (uid,),
    ):
        if field not in EXTRA:
            continue
        try:
            row = dict(json.loads(raw), field=field, id=uid, scope=scope)
            readings[field].add(validate_capture(db, row))
        except (ValueError, TypeError, KeyError):
            continue
    return {k: next(iter(values)) for k, values in readings.items() if len(values) == 1}
