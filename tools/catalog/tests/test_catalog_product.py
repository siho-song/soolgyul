import json
from pathlib import Path

import pytest

from tools.catalog.dictionary.item_facts import grape_key, problems
from tools.catalog.field_rules import check
from tools.catalog.field_rules.triage import estimated_levels
from tools.catalog.normalization.abv import stated_strength
from tools.catalog.sensory.level_source_grades import KIND, stored_grade, valid_level

CASES = json.loads((Path(__file__).resolve().parents[3] / "tests/fixtures/catalog_product_cases.json").read_text())


@pytest.mark.parametrize("value,source,expected", CASES["levels"])
def test_catalog_level(value, source, expected):
    assert (stored_grade(source) if valid_level(value) else None) == expected
    row = {"body": value, "level_sources": {"body": source}}
    assert estimated_levels(row) == (["body"] if expected == KIND else [])


@pytest.mark.parametrize("row,expected", CASES["strengths"])
def test_strength_eligible_for_catalog(row, expected):
    try:
        span = stated_strength(row)
    except ValueError:
        span = None
    kind = None
    if span and not span.upper_exclusive and not row.get("abv_needs_review"):
        kind = "point" if span.low == span.high else "range"
    assert kind == expected


@pytest.fixture(scope="module")
def vocab():
    return check.Vocab.load()


@pytest.mark.parametrize("grapes,shares,conflict,leader", CASES["blends"])
def test_catalog_blend(grapes, shares, conflict, leader, vocab):
    row = {"item": dict(id="p", category={"category_key": "wine"}, publish_status="staging",
                        grape_variety_keys=grapes, grape_shares=shares)}
    report = check.Report()
    check.check_facts(row, vocab, 2026, report)
    assert bool({"C2", "C3", "C4", "C6"} & report.hits.keys()) == conflict
    if leader is not None:
        assert leader in {grape_key(key) for key in grapes}


def test_raw_input_preserves_partial_percentages_but_flags_ambiguous_grapes():
    assert not problems([{"grape_variety_keys": ["merlot"], "grape_shares": {"merlot": 75}}])
    errors = problems([{"id": "x", "grape_variety_keys": ["touriga", "touriga_nacional", "unknown_grape"]}])
    assert len(errors) == 2
    assert any("unknown_grape" in text for text in errors)
    assert any("미연결 touriga" in text for text in errors)
    assert grape_key("touriga") == "touriga"
