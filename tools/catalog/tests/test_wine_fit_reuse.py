import pytest

from tools.catalog.wine_fit_reuse import bottle_value, grape_facts, nose_observations

ITEM = {
    "id": "w",
    "category": "wine",
    "publish_status": "published",
    "grape_variety_keys": ["merlot", "syrah"],
    "grape_shares": {"merlot": 100},
}
CONFLICT = {
    "id": "w",
    "scope": "published",
    "existing": {k: ITEM[k] for k in ("grape_variety_keys", "grape_shares")},
    "aligned": {
        "grape_variety_keys": ["syrah", "merlot"],
        "remaining_issues": ["no_room"],
    },
    "evidence_ids": ["e"],
    "list_evidence_id": "e",
    "grape_list_result": "confirmed",
    "confirmed_grapes": ["merlot", "syrah"],
    "list_scope": "current_specification",
}
EVIDENCE = {
    "id": "w",
    "scope": "product",
    "verified": True,
    "evidence_id": "e",
    "complete_grape_list": True,
    "grape_variety_keys": ["syrah", "merlot"],
}
REVIEW = {"id": "w", "decision": "same", "grapes": ["merlot", "syrah"]}


def test_verified_list_can_be_compared_without_a_ratio():
    result = grape_facts(ITEM, CONFLICT, REVIEW, [EVIDENCE], ["region_key"])
    assert result == {
        "supported_grapes": ["merlot", "syrah"],
        "complete_grape_list": True,
        "fit_review_fields": ["grape_shares", "region_key"],
        "evidence_ids": ["e"],
    }
    assert ITEM["grape_shares"] == {"merlot": 100}


def test_only_supported_presence_survives_incomplete_evidence():
    e = dict(EVIDENCE, complete_grape_list=False, grape_variety_keys=["syrah"])
    review = dict(REVIEW, decision="partial", grapes=["syrah"])
    result = grape_facts(ITEM, CONFLICT, review, [e])
    assert result["supported_grapes"] == ["syrah"]
    assert not result["complete_grape_list"]
    assert not grape_facts(ITEM, CONFLICT, REVIEW, [e])
    assert not grape_facts(ITEM, CONFLICT, dict(review, grapes=["merlot"]), [e])


@pytest.mark.parametrize(
    "changes",
    [
        {"verified": False},
        {"scope": "release"},
        {"market": "US"},
        {"ml": 750},
        {"vintage_year": 2021},
        {"id": "other"},
        {"evidence_id": "other"},
        {"issues": ["unresolved"]},
        {"complete_grape_list": False},
    ],
)
def test_never_promote_inconsistent_lists(changes):
    assert not grape_facts(ITEM, CONFLICT, REVIEW, [EVIDENCE | changes])


def test_no_overrides_or_silent_removals():
    assert not grape_facts(ITEM, CONFLICT, REVIEW, [EVIDENCE], ["grape_variety_keys"])
    assert not grape_facts(dict(ITEM, grape_shares={}), CONFLICT, REVIEW, [EVIDENCE])
    assert not grape_facts(
        dict(ITEM, publish_status="vintage"), CONFLICT, REVIEW, [EVIDENCE]
    )
    assert not grape_facts(ITEM, CONFLICT, dict(REVIEW, decision="hold"), [EVIDENCE])
    for names, permitted in [
        (["merlot", "syrah", "gamay"], True),
        (["merlot", "gamay"], False),
    ]:
        r = grape_facts(
            ITEM,
            dict(CONFLICT, confirmed_grapes=names),
            dict(REVIEW, decision="supplement", grapes=names),
            [dict(EVIDENCE, grape_variety_keys=names)],
        )
        assert bool(r) is permitted


IDENTITY = ["w", "wine", "published", None, None, "이름", "Wine", "FR", 13]
RECORD = {
    "id": "w",
    "scope": "product",
    "result": "confirmed",
    "observations": [
        {"section": "aroma", "expression": "배", "tag": None},
        {"section": "aroma", "expression": "꽃 향", "tag": None},
        {"section": "aroma", "expression": "미확인", "tag": None},
        {"section": "palate", "expression": "딸기", "tag": "strawberry"},
        {"section": "finish", "expression": "배", "tag": "pear"},
    ],
}
VOCAB = (
    {"pear", "strawberry", "floral"},
    {("aroma", "배"): "pear"},
    {("w", "꽃 향"): "floral", ("other", "미확인"): "floral"},
)


def test_nose_preserves_unclassified_terms_without_assigning_them():
    result = nose_observations(IDENTITY, IDENTITY, RECORD, *VOCAB)
    assert [(r["expression"], r["tag"]) for r in result] == [
        ("배", "pear"),
        ("꽃 향", "floral"),
        ("미확인", None),
    ]
    assert not nose_observations(IDENTITY, IDENTITY[:-1] + [14], RECORD, *VOCAB)
    conflict = dict(
        RECORD, observations=[{"section": "aroma", "expression": "배", "tag": "floral"}]
    )
    assert nose_observations(IDENTITY, IDENTITY, conflict, *VOCAB)[0]["tag"] is None


@pytest.mark.parametrize(
    "changes",
    [
        {"scope": "vintage"},
        {"vintage_year": 2021},
        {"release": "special"},
        {"strength_mismatch": True},
        {"conditional": True},
        {"verified": False},
        {"result": "deferred"},
        {"id": "other"},
        {"parent_id": "p"},
    ],
)
def test_avoid_leaking_other_releases(changes):
    assert not nose_observations(IDENTITY, IDENTITY, RECORD | changes, *VOCAB)


def test_explicit_gauge_matches_its_own_bottle_and_field_only():
    profile = {"id": "w", "body": 3, "level_sources": {"body": 4}}
    obs = {
        "id": "w",
        "case": 1,
        "ref": "a",
        "field": "body",
        "registered": 3,
        "registered_grade": 4,
        "observed": 5,
        "route": "estimate",
    }
    scope = {
        "id": "w",
        "case": 1,
        "ref": "a",
        "scope": "published",
        "parent_id": None,
        "vintage_year": None,
        "origin": "importer",
        "dev_matched": True,
        "strength": "same",
        "abv": 13,
        "country": "FR",
        "title": "Wine",
        "listed_ko": "이름",
    }
    listing = {
        "ref": "a",
        "assigned_id": "w",
        "matched_ids": ["w"],
        "detail": True,
        "levels": {"body": 5},
        "level_review": [],
        "name": "Wine",
        "ko": "이름",
    }
    check = {
        "id": "w",
        "case": 1,
        "verified": True,
        "checked_refs": ["a"],
        "checked_text": True,
        "flags": [],
    }
    args = [IDENTITY, profile, obs, scope, listing, check]
    assert bottle_value(*args) == 5
    migrated = dict(profile, body=None, level_sources={}, display_level_estimates={"body": 3})
    assert bottle_value(IDENTITY, migrated, obs, scope, listing, check) == 5
    assert bottle_value(IDENTITY, dict(migrated, body=3, level_sources={"body": 1}), obs, scope, listing, check) is None
    for pos, changes in [
        (1, {"body": 4}),
        (1, {"level_sources": {"body": 1}}),
        (2, {"observed": True}),
        (2, {"route": "abv_conflict"}),
        (3, {"strength": "different"}),
        (3, {"abv": 14}),
        (3, {"vintage_year": 2018}),
        (4, {"matched_ids": ["w", "b"]}),
        (4, {"level_review": ["body"]}),
        (4, {"name": "Other"}),
        (5, {"flags": ["identity"]}),
        (5, {"checked_refs": ["b"]}),
    ]:
        modified = args.copy()
        modified[pos] = args[pos] | changes
        assert bottle_value(*modified) is None


def test_conditional_observations_do_not_leak_into_common_notes():
    row = RECORD | {
        "observations": [RECORD["observations"][0] | {"condition": "숙성 후"}]
    }
    assert not nose_observations(IDENTITY, IDENTITY, row, *VOCAB)
    blocked = ITEM | {"fit_review_fields": ["grape_variety_keys"]}
    assert not grape_facts(blocked, CONFLICT, REVIEW, [EVIDENCE])
