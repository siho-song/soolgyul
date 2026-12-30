"""Catalog storage groups and the names used in historical collection files."""

from tools.catalog.dictionary.item_facts import PRICE, TEMP
from tools.catalog.field_rules import check, making_evidence as making
from tools.catalog.normalization.abv import ABV_FIELDS
from tools.catalog.sensory.level_source_grades import DISPLAY, LEVELS
from tools.catalog.dictionary import project

PROFILE = {*LEVELS, *check.TAG_FIELDS, "level_sources"}
TITLES = {"name_ko", "name_en", "other_names"}
STRENGTH = {*ABV_FIELDS, "abv_needs_review"}
BLEND = {"grape_variety_keys", "grape_shares"}
PROCESS = {"production_process_keys", "making_amounts"}
PLACE = {"country_code", "region_key"}
FACT_GROUPS = (
    BLEND,
    PROCESS,
    PLACE,
    PRICE,
    TEMP,
    {"style_key", "carbonation"},
    {*check.FIELDS, "style_key"},
)
HOLD_FIELDS = {
    *LEVELS,
    *check.TAG_FIELDS,
    *BLEND,
    *PLACE,
    "style_key",
    "producer_key",
    "production_process_keys",
    making.AGE,
    making.CASK,
    making.FINISH,
    making.PEAT,
    making.RICE,
    making.POLISH,
    making.INGREDIENTS,
    *making.METHODS,
    *making.SWITCHES,
}
WRITABLE = {
    *TITLES,
    *STRENGTH,
    *BLEND,
    *PROCESS,
    *PLACE,
    *PRICE,
    *TEMP,
    *PROFILE,
    "style_key",
    "vintage_year",
    "age_statement_years",
    "fit_review_fields",
    making.INGREDIENTS,
    making.POLISH,
    "korea_sale_seen",
}


# Each stored column has one owner. Only direct measurements reach the evidence converter.
FIELD_ROLE = {
    **dict.fromkeys(
        (
            "id",
            "category",
            "publish_status",
            "wine_item_id",
            "producer_id",
            "producer_key",
            "producer_en",
            "producer_ko",
            "has_profile",
            "wine_vintage_links",
        ),
        "identity",
    ),
    **dict.fromkeys(("updated_at", "updated_profile"), "revision"),
    **dict.fromkeys((*PRICE, "legacy_price_estimate"), "excluded_price"),
    **dict.fromkeys(("fit_review_fields", "abv_needs_review"), "review"),
    **dict.fromkeys(TITLES, "title"),
    **dict.fromkeys(ABV_FIELDS, "strength"),
    **dict.fromkeys(BLEND, "blend"),
    **dict.fromkeys(PLACE, "place"),
    **dict.fromkeys(("style_key", "ingredient_keys", "production_process_keys"), "term"),
    **dict.fromkeys((*TEMP, "age_statement_years", "vintage_year", "rice_polishing_percent"), "measure"),
    **dict.fromkeys(check.TAG_FIELDS, "sensory_term"),
    **dict.fromkeys(LEVELS, "level"),
    "making_amounts": "process_measure",
    "korea_sale_seen": "listing",
    "level_sources": "derived",
    DISPLAY: "display_only",
}
COLLECTIBLE = {
    k for k in WRITABLE if FIELD_ROLE[k] not in {"review", "excluded_price", "derived", "strength"}
}

ALIASES = {
    **{k: v for k, v in project.catalog_names(project.gauges()).items() if v in LEVELS and k != v},
    "region_key": "region",
    "producer_key": "producer",
    "grapes": "grape_variety_keys",
    "grape_variety": "grape_variety_keys",
    "ingredients": "ingredient_keys",
    "ingredient_details": "ingredient_keys",
    "rice_polishing_components": "rice_polishing_percent",
    "rice_polishing_by_role": "rice_polishing_percent",
    "rice_grains": "rice_varieties",
    "rice_variety": "rice_varieties",
    "peated_malt": "peat_details",
    "product_identity": "identity",
    "release_identity": "identity",
    "production_process_keys": "process",
    "production_process": "process",
    "no_process_keys": "process",
    "age_years": "age_statement_years",
}

# Do not collapse named parts of a process (peat, casks, finishing) into
# a single "process present" bit. Their applicability is drink-specific.
COLUMNS = {"process": "production_process_keys", "producer": "producer_key", "region": "region_key"}
REQUESTS = {"process": "no_process_keys"}


def field_name(key):
    return ALIASES.get(key, key)


def request_name(key):
    return REQUESTS.get(key, key)


def destination_fields(question):
    """Columns that can be informed by a reviewed question, never inferred values."""
    key = field_name(question)
    if key == "abv_percent":
        return set(ABV_FIELDS) | {"abv_text"}
    if key == making.RICE:
        return {making.INGREDIENTS}
    if key == making.AGE:
        return {"age_statement_years"}
    if key in {making.PEAT, making.CASK, *making.METHODS, *making.SWITCHES, "sparkling_method", "oak_use"}:
        return PROCESS
    if key in LEVELS:
        return {key, "level_sources"}
    return {COLUMNS.get(key, key)}


def same_value(left, right):
    # A JSON boolean is never a numeric measurement.
    if isinstance(left, dict) and isinstance(right, dict):
        return left.keys() == right.keys() and all(same_value(v, right[k]) for k, v in left.items())
    if isinstance(left, list) and isinstance(right, list):
        return len(left) == len(right) and all(same_value(a, b) for a, b in zip(left, right))
    return left == right and isinstance(left, bool) == isinstance(right, bool)
