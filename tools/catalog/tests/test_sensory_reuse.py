import pytest

from tools.catalog.sensory_reuse import conflict_entries, observations, unique_terms

SNAPSHOT = [
    "b",
    "wine",
    "vintage",
    "p",
    2023,
    "이름",
    "Bottle",
    "FR",
    13.5,
    [],
    False,
    "Maker",
    None,
]
ITEM = {"section": "palate", "expression": "가수 후 자두", "tag": None}
RECORD = {
    "id": "b",
    "result": "confirmed",
    "scope": 2023,
    "observations": [ITEM, {"section": "finish", "expression": "긴 여운"}],
}


def test_section_and_condition_survive_reuse():
    assert observations(SNAPSHOT, SNAPSHOT, RECORD, "palate_tags") == [ITEM]
    assert observations(SNAPSHOT, SNAPSHOT, RECORD, "aroma_tags") == []
    assert observations(SNAPSHOT, SNAPSHOT, RECORD, "palate") == []
    assert observations(
        SNAPSHOT, SNAPSHOT, dict(RECORD, scope=None, vintage_year=2023), "palate_tags"
    ) == [ITEM]


@pytest.mark.parametrize(
    "changes",
    [
        {"result": "deferred"},
        {"id": "c"},
        {"scope": "product"},
        {"scope": None},
        {"vintage_year": 2024},
        {"parent_id": "different"},
        {"scope": 2021, "vintage_year": 2023},
    ],
)
def test_ignore_other_scopes_and_unverified_values(changes):
    assert not observations(SNAPSHOT, SNAPSHOT, RECORD | changes, "palate_tags")


def test_reject_changed_bottling_and_vintage_on_parent():
    changed = list(SNAPSHOT)
    changed[8] = 13
    assert not observations(changed, SNAPSHOT, RECORD, "palate_tags")
    parent = ["b", "wine", "published", None, None, *SNAPSHOT[5:]]
    assert not observations(parent, parent, RECORD, "palate_tags")
    assert observations(
        parent, parent, dict(RECORD, scope="product"), "palate_tags"
    ) == [ITEM]


def test_ambiguous_alias_must_be_reviewed_only_in_affected_section():
    terms = [
        {
            "k": "plum",
            "s": ["aroma", "palate"],
            "l": "자두",
            "a": ["자두", "노란 자두"],
        },
        {"k": "other", "s": ["palate"], "l": "다른 표현", "a": ["노란 자두"]},
    ]
    exact = unique_terms(terms)
    assert exact["aroma", "노란 자두"] == "plum"
    assert exact["palate", "자두"] == "plum"
    assert ("palate", "노란 자두") not in exact
    assert ("aroma", "가수 후 자두") not in exact
    assert ("finish", "자두") not in exact


def test_flag_conflicts_from_other_fields_separately():
    item = {
        "individual_results": [
            {"entry": "sale:1", "reason_key": "color_variant_unresolved"}
        ],
        "previous_results": [
            {"entry": "abv:2", "reason_key": "conflicting_abv"},
            {"entry": "notes:3", "reason_key": "source_unavailable"},
        ],
    }
    assert conflict_entries(item) == ["sale:1", "abv:2"]


def test_only_read_pending_fields_and_reconcile_previous_references():
    from tools.catalog.sensory_reuse import candidates

    ref = {"field": "sensory_observations", "entry": "entry:1", "result": "confirmed"}
    check = {
        "id": "b",
        "next_fields": ["palate_tags", "finish_tags"],
        "previous_results": [
            ref,
            dict(ref, entry="entry:3", result="deferred", reason_key="source_conflict"),
        ],
        "individual_results": [
            ref,
            dict(ref, entry="stale:1"),
            {"entry": "legacy:1", "fields": ["abv_percent"], "result": "confirmed"},
        ],
    }
    records = {
        "entry:1": dict(RECORD, field="sensory_observations"),
        "stale:1": dict(RECORD, field="abv"),
        "legacy:1": {
            "id": "b",
            "field": "abv_percent",
            "result": "confirmed",
            "value": 13.5,
        },
    }
    result = list(
        candidates(
            check,
            ["palate_tags", "aroma_tags"],
            SNAPSHOT,
            SNAPSHOT,
            records.__getitem__,
        )
    )
    assert result == [
        {
            "id": "b",
            "field": "palate_tags",
            "previous": "entry:1",
            "observations": [ITEM],
            "conflict_entries": ["entry:3"],
            "review_only": True,
        }
    ]
    assert not list(
        candidates(check, ["peat_details"], SNAPSHOT, SNAPSHOT, {}.__getitem__)
    )
    assert not list(candidates(check, ["palate_tags"], SNAPSHOT, None, {}.__getitem__))


def test_confirmed_reference_with_legacy_field_list():
    from tools.catalog.sensory_reuse import candidates

    check = {
        "id": "b",
        "next_fields": ["palate_tags"],
        "previous_results": [
            {"entry": "prior:1", "fields": ["cask_details"], "result": "confirmed"}
        ],
    }
    record = dict(RECORD, field="cask_details")
    leads = list(
        candidates(check, ["palate_tags"], SNAPSHOT, SNAPSHOT, lambda ref: record)
    )
    assert [x["previous"] for x in leads] == ["prior:1"]
