import json
from collections import defaultdict

import pytest

from tools.catalog.field_rules import abv_evidence, triage
from tools.catalog.field_rules import import_strength as labels
from tools.catalog.field_rules.research_history import History

PRODUCT = {
    "id": "a",
    "category": "wine",
    "publish_status": "published",
    "wine_item_id": None,
    "vintage_year": None,
    "style_key": "red_wine",
    "country_code": "FR",
    "name_en": "Château Étoile",
    "name_ko": "샤토 에투알",
    "producer_en": "Saint-Jean",
    "producer_key": "saint_jean",
    "abv_percent": 13,
    "region_key": "fr_bordeaux",
    "grape_variety_keys": ["merlot"],
    "production_process_keys": [],
    "ingredient_keys": [],
}
LABEL = {
    "ref": "L-1",
    "name_en": "CHATEAU ETOILE",
    "name_ko": "샤토 에투알",
    "producer_en": "Saint Jean",
    "observed": "20261101",
    "filing_type": "과실주",
    "category": "wine",
    "country": "FR",
    "abv": 14.5,
}
MATCH = {"candidate_id": "one", "catalog_ids": ["a"], "route": "review", "issues": ["abv"], "refs": ["L-1"]}


@pytest.mark.parametrize(
    "text",
    [
        "제품명 샤토 에투알 14.5%",
        "알콜분 14~14.5%",
        "도수 14.5% 미만",
        "알코올 14% / 14.5%",
        "알코올 14%\n알코올 14.5%",
        "원재료 알코올 14.5%",
        "알콜분 - 14.5%",
        "ABV 14 to 14.5%",
        "알콜분 14.5% ± 0.3%",
        "알콜분 별도표기\n정미보합 14.5%",
        {},
        None,
    ],
)
def test_no_point_from_title_range_or_ambiguous_label(text):
    assert labels._body_strength(text) is None


@pytest.mark.parametrize(
    "text",
    [
        "용량 및 알콜 750ml / 14.5 %",
        "알콜도수 현품별도표기-14.5%",
        "알코올 14,5％ / 750ml",
        "ABV 14.5%\n알콜분 14.5%",
    ],
)
def test_explicit_percentage_with_volume_or_repeated_value(text):
    assert labels._body_strength(text) == 14.5


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("알코올 및 용량 14%,750㎖", 750),
        ("내용량 5L", 5000),
        ("용량 0,75 리터", 750),
        ("ABV 13% 50 cl", 500),
        ("알콜 12.5% vol.", None),
        ("용량 750 ml / 375 ml", None),
        ("내용량 375/750ml", None),
        ("제품명 상품 750ml\n알콜 14%", None),
        ("알콜 14%\n용량 0.125ml", None),
        ("내용량 750ml\n알콜 12.5% 0.75L", 750),
        (None, None),
    ],
)
def test_only_explicit_and_unambiguous_volume(text, expected):
    assert labels._body_ml(text) == expected


def discovery(tmp_path, matches, inputs=(LABEL,), bodies=("알콜분 14.5%",)):
    job = tmp_path / "discovery"
    job.mkdir()
    triage.write_rows(job / "inputs.jsonl", inputs)
    triage.write_rows(job / "discovery.jsonl", matches)
    folder = tmp_path / "2026-12-01_mfds_korea_sale"
    folder.mkdir()
    filing = {
        "PRDUCT_NM": LABEL["name_en"],
        "PRDUCT_KOREAN_NM": LABEL["name_ko"],
        "OVSMNFST_NM": LABEL["producer_en"],
        "PROCS_DTM": LABEL["observed"],
        "ITM_NM": LABEL["filing_type"],
    }
    records = [{"item": dict(filing, KORLABEL=body)} for body in bodies]
    (folder / "in_wine.json").write_text(json.dumps(records), encoding="utf-8")
    return job


def test_distinct_filings_produce_one_review_and_never_replace_the_product_value(tmp_path):
    job = discovery(
        tmp_path, [MATCH, dict(MATCH, candidate_id="two", refs=["L-2"])], [LABEL, dict(LABEL, ref="L-2")]
    )
    h = defaultdict(History)
    checks = list(labels.label_checks(job, {"a": PRODUCT}))
    labels.link_labels([*checks, checks[0]], h)
    row = triage.classify(PRODUCT, {}, h["a"])
    (review,) = triage.strength_work([row])
    assert review["label_abv"] == {"L-1": 14.5, "L-2": 14.5}
    assert review["checks"] == ["label_difference"]
    assert row["route"] == "internal" and PRODUCT["abv_percent"] == 13
    assert not list(triage.dispatch([row]))


def test_body_match_provides_context_only_for_disputed_products(tmp_path):
    same = dict(LABEL, ref="L-2", observed="20261202", abv=13)
    title = dict(same, ref="L-3", name_ko="상품 (13%)")
    vintage = dict(same, ref="L-4", name_ko="상품 23")
    existing = dict(
        MATCH, candidate_id="existing", route="existing", target_id="a", issues=[], refs=["L-2", "L-3", "L-4"]
    )
    job = discovery(tmp_path, [existing], [LABEL, same, title, vintage], ["알콜 14.5% / 750ml"])
    path = tmp_path / "2026-12-01_mfds_korea_sale" / "in_wine.json"
    data = json.loads(path.read_text())
    sample = data[0]["item"]
    for label, body in ((same, "알코올 13%, 750ml"), (title, "용량 750ml"), (vintage, "알콜 13%")):
        data.append(
            dict(sample, PRDUCT_KOREAN_NM=label["name_ko"], PROCS_DTM=label["observed"], KORLABEL=body)
        )
    path.write_text(json.dumps(data))
    products = {"a": PRODUCT}
    assert not list(labels.label_checks(job, products))
    triage.write_rows(job / "discovery.jsonl", [existing, MATCH])
    checks = list(labels.label_checks(job, products))
    history = defaultdict(History)
    filings = labels.link_labels(checks, history)
    assert history["a"].label_abv == {"L-1": 14.5, "L-2": 13}
    assert history["a"].strength_checks == {"label_difference", "multiple_values"}
    (review,) = abv_evidence.screen(products, tmp_path, history, {}, filings=[*filings, *filings])
    assert review["catalog_strength"] == {"abv_percent": 13}
    assert review["state"] == "review" and "proposal" not in review
    assert {r["evidence_id"] for r in review["observations"]} == {"L-1", "L-2"}
    assert len(review["observations"]) == 2
    for obs in review["observations"]:
        assert not obs["verified"] and obs["market"] == "KR" and obs["ml"] == 750
        assert obs["scope"] == "release" and obs["vintage_year"] is None


def test_conflicting_package_sizes_do_not_pick_one_or_duplicate_the_filing(tmp_path):
    job = discovery(tmp_path, [MATCH], bodies=["알콜 14.5% 750ml", "알콜 14.5% 375ml"])
    (obs,) = labels.observations(labels.label_checks(job, {"a": PRODUCT}))
    assert obs["ml"] is None and obs["abv_percent"] == 14.5


def test_two_filings_are_not_a_stated_range_or_proof_of_a_midpoint():
    checks = [
        {"catalog_ids": ["a"], "reason": "different", "label_abv": {ref: value}}
        for ref, value in (("L-2", 13.0), ("L-1", 12.0))
    ]
    history = defaultdict(History)
    labels.link_labels(checks, history)
    item = dict(PRODUCT, abv_percent=12.5)
    row = triage.classify(item, {}, history["a"])
    (review,) = triage.strength_work([row])
    assert review["checks"] == ["label_difference", "multiple_values"]
    assert review["label_abv"] == {"L-1": 12.0, "L-2": 13.0}
    assert not history["a"].abv_ranges and item["abv_percent"] == 12.5


@pytest.mark.parametrize(
    ("product", "label", "reason"),
    [
        ({"producer_en": "Other"}, {}, "identity"),
        ({"name_en": "Château Étoile Reserve"}, {}, "identity"),
        ({}, {"filing_type": "청주"}, "identity"),
        ({}, {"country": "ES"}, "identity"),
        ({}, {"name_ko": "샤토 에투알 23"}, "scope"),
        ({}, {"name_ko": "샤토 에투알 2023"}, "scope"),
        ({}, {"ml": 750}, "scope"),
        ({"vintage_year": 2021}, {}, "scope"),
        ({"abv_percent": None, "abv_min_percent": 14, "abv_max_percent": 14.5}, {}, "compatible"),
        ({"abv_percent": None}, {}, "invalid_or_missing"),
        ({}, {"observed": "20261102"}, "unverified_label"),
    ],
)
def test_scope_identity_and_existing_ranges_are_rechecked(tmp_path, product, label, reason):
    job = discovery(tmp_path, [MATCH], [dict(LABEL, **label)])
    (check,) = labels.label_checks(job, {"a": dict(PRODUCT, **product)})
    assert check["reason"] == reason
    history = defaultdict(History)
    labels.link_labels([check], history)
    assert not history


def test_ambiguous_discovery_and_conflicting_originals_cannot_flag_an_item(tmp_path):
    job = discovery(
        tmp_path,
        [
            MATCH,
            dict(MATCH, catalog_ids=["a", "b"]),
            dict(MATCH, refs=["L-1", "W-1"]),
            dict(MATCH, previous_result="held"),
            dict(MATCH, issues=["abv", "release_scope"]),
            dict(MATCH, route="existing"),
        ],
        bodies=["도수 14.5%", "도수 13%"],
    )
    checks = labels.label_checks(job, {"a": PRODUCT})
    assert [r["reason"] for r in checks] == ["unverified_label", "identity", "identity", "identity", "scope"]


def test_discovery_requires_consistent_references(tmp_path):
    job = discovery(tmp_path, [MATCH], [])
    with pytest.raises(ValueError, match="missing label"):
        list(labels.label_checks(job, {"a": PRODUCT}))
    triage.write_rows(job / "inputs.jsonl", [LABEL, dict(LABEL, abv=13)])
    with pytest.raises(ValueError, match="Conflicting"):
        list(labels.label_checks(job, {"a": PRODUCT}))
