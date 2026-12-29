import json
from itertools import permutations

import pytest

from tools.catalog.field_rules import check, triage
from tools.catalog.field_rules import making_evidence as m
from tools.catalog.field_rules.research_history import History, add_result

VOCAB = check.Vocab.load()


def test_cask_roles_depend_on_the_dictionary_not_the_spelling():
    for key in ("ex_fake_cask", "new_unknown_cask", "oak_wood", "toasted_cask", "wooden_cask",
                "cask_finishing", "cask_strength", "single_cask_maturation", None):
        assert not m.is_cask(key)
        assert m.CASK in triage.missing(bottle(production_process_keys=[key]))[0]
    for key in ("new_oak_cask", "ex_sherry_cask", "ex_rye_cask"):
        assert m.is_cask(key)
        assert m.CASK not in triage.missing(bottle(production_process_keys=[key]))[0]


def test_rice_requires_a_registered_variety_not_a_prefix_or_form():
    for key in ("rice", "rice_unregistered", "glutinous_rice", "koji_starter"):
        sake = bottle("sake", ingredient_keys=[key])
        assert m.RICE in triage.missing(sake)[0]
        assert m.RICE not in m._catalog(sake)
        assert m._invalid(m.RICE, [key], VOCAB) == "unknown_key"
    sake = bottle("sake", ingredient_keys=["rice", "rice_yamada_nishiki", "rice_omachi"])
    assert m.RICE not in triage.missing(sake)[0]
    assert m._catalog(sake)[m.RICE] == ["rice_omachi", "rice_yamada_nishiki"]


def bottle(category="whisky", **changes):
    return {
        "category": category,
        "id": "a",
        "name_en": "Bottle",
        "name_ko": "상품",
        "publish_status": "published",
        "producer_key": "producer",
        "country_code": "KR",
        "vintage_year": None,
        "wine_item_id": None,
        "style_key": {
            "whisky": "single_malt_whisky",
            "sake": "junmai",
            "korean_traditional": "distilled_soju",
        }[category],
        "age_statement_years": None,
        "ingredient_keys": [],
        "production_process_keys": [],
        "rice_polishing_percent": None,
        "abv_percent": 16,
        **changes,
    }


def claim(field, value, key="one", **changes):
    return {
        "id": "a",
        "field": field,
        "value": value,
        "verified": True,
        "scope": "product",
        "evidence_id": key,
        "vintage_year": None,
        **changes,
    }


def run(item, *claims, history=None, reviews=(), **kwargs):
    return {
        r["field"]: r
        for r in m.decisions(
            {"a": item}, claims, reviews, vocab=VOCAB, history={"a": history} if history else None, **kwargs
        )
    }


def previous(item, **findings):
    h = History()
    add_result(
        h, item, {"field": "multi_field_research", "result": "confirmed", "findings": findings}, "entry"
    )
    return h


def defer(row):
    return {
        **{k: row[k] for k in ("id", "field", "vintage_year", "basis")},
        "result": "deferred",
        "reason_key": "missing_release_key",
        "next_evidence": "label",
    }


def test_invalid_amount_blocks_only_the_affected_process():
    item = bottle(making_amounts={"ex_bourbon_cask": {"share": [20, 120]}})
    inputs = [claim(m.CASK, ["ex_bourbon_cask"], complete=True),
              claim(m.PEAT, "unpeated_malt", key="peat"), claim(m.AGE, 12, key="age")]
    issues = triage.issues({"a": item}, VOCAB, 2026)
    fields = triage.classify(item, issues["a"], History())["fields"]
    assert fields[m.CASK]["route"] == "internal" and fields[m.PEAT]["route"] == "research"
    result = run(item, *inputs, problems=issues)
    assert "invalid_making_amounts" in result[m.CASK]["reasons"]
    assert result[m.CASK]["state"] == "review" and "proposal" not in result[m.CASK]
    assert result[m.PEAT]["state"] == result[m.AGE]["state"] == "candidate"
    item["making_amounts"]["ex_bourbon_cask"]["share"] = [20, 140]
    changed = run(item, *inputs, problems=issues)
    assert changed[m.CASK]["basis"] != result[m.CASK]["basis"]
    assert changed[m.PEAT] == result[m.PEAT]
    item["making_amounts"]["unpeated_malt"] = {"months": [12, 0]}
    assert run(item, *inputs)[m.CASK] == changed[m.CASK]


def test_unreadable_amounts_cannot_be_assigned_to_a_specific_process():
    item = bottle(making_amounts=[])
    result = run(item, claim(m.PEAT, "unpeated_malt"), claim(m.AGE, 12, key="age"))
    assert "invalid_making_amounts" in result[m.PEAT]["reasons"]
    assert result[m.AGE]["state"] == "candidate"


def test_no_cask_sequence_or_peat_inference_and_unordered_complete_list():
    item = bottle(production_process_keys=["wooden_cask"])
    values = ["ex_sherry_cask", "ex_bourbon_cask"]
    a = claim(m.CASK, values, complete=True)
    b = claim(m.CASK, values[::-1], complete=True)
    assert run(item, a, b) == run(item, b)
    row = run(item, a)[m.CASK]
    assert row["proposal"] == {m.CASK: sorted(values)}
    assert m.FINISH not in run(item, a) and m.PEAT not in run(item, a)
    assert run(item, claim(m.CASK, values))[m.CASK]["state"] == "review"
    assert run(item, claim(m.FINISH, False))[m.FINISH]["proposal"] == {m.FINISH: False}
    assert run(item, claim(m.CASK, ["wooden_cask"], complete=True))[m.CASK]["state"] == "review"


def test_peat_strength_plus_generic_is_not_a_contradiction():
    item = bottle(production_process_keys=["heavily_peated_malt", "peated_malt"])
    assert run(item) == {}
    assert run(item, claim(m.PEAT, "peated_malt"))[m.PEAT]["state"] == "consistent"
    assert "conflicting_values" in run(item, claim(m.PEAT, "unpeated_malt"))[m.PEAT]["reasons"]
    mixed = bottle(production_process_keys=["unpeated_malt", "lightly_peated_malt"])
    assert "multiple_methods" in run(mixed)[m.PEAT]["reasons"]


def test_absent_age_is_not_nas_and_edition_does_not_become_general():
    item = bottle()
    assert m.AGE not in run(item)
    nas = claim(m.AGE, "NAS")
    assert run(item, nas)[m.AGE]["state"] == "not_applicable"
    assert run(bottle(age_statement_years=12), nas)[m.AGE]["state"] == "review"
    assert run(item, claim(m.AGE, 12))[m.AGE]["proposal"] == {m.AGE: 12}
    for meta in (
        {"release": "EditionA"},
        {"market": "US"},
        {"ml": 750},
        {"verified": False},
        {"scope": "unscoped"},
        {"scope": "release"},
    ):
        assert run(item, claim(m.AGE, 12, **meta))[m.AGE]["state"] == "review"
    h = previous(item, initial_cask="bourbon", finishing_cask="sherry", age_years=11, release_code="x")
    rows = run(item, history=h)
    assert rows[m.AGE]["observations"][0]["scope"] == "release"
    assert set(rows) == {m.CASK, m.FINISH, m.AGE} and all("proposal" not in r for r in rows.values())


@pytest.mark.parametrize(
    "field,value",
    [
        (m.AGE, 0),
        (m.AGE, 101),
        (m.AGE, True),
        (m.AGE, 10.5),
        (m.FINISH, 1),
        (m.PEAT, "smoky"),
        (m.CASK, ["ex_rum_cask", "ex_rum_cask"]),
    ],
)
def test_invalid_whisky_observations_remain_visible(field, value):
    result = run(bottle(), claim(field, value))[field]
    assert result["state"] == "review" and "proposal" not in result


@pytest.mark.parametrize("value", [True, 0, 100.1, -1, 45.32, "35", {}, {"koji": 40, "kake": 101}, [45, 50]])
def test_invalid_polishing_numbers_are_not_promoted(value):
    item = bottle("sake")
    assert "invalid_polishing" in run(item, claim(m.POLISH, value))[m.POLISH]["reasons"]
    assert run(bottle("sake", rice_polishing_percent=value))[m.POLISH]["state"] == "review"


def test_role_values_stay_separate_even_when_equal():
    item = bottle("sake")
    roles = claim(m.POLISH, {"koji": 35, "kake": 35})
    assert "role_specific_only" in run(item, roles)[m.POLISH]["reasons"]
    direct = claim(m.POLISH, 35, "individual")
    assert run(item, roles, direct)[m.POLISH]["proposal"] == {m.POLISH: 35}
    assert run(dict(item, rice_polishing_percent=35.0), roles, direct)[m.POLISH]["state"] == "consistent"
    other = claim(m.POLISH, {"kake": 40}, "other")
    assert "same_role_conflict" in run(item, roles, other)[m.POLISH]["reasons"]
    assert "role_difference" in run(item, roles, other, direct)[m.POLISH]["reasons"]


@pytest.mark.parametrize(
    "details",
    [
        {"rice_by_use": {"koji": 50, "kake": 55}},
        {"rice_polishing_by_role": {"koji": 50, "kake": 55}},
        {
            "rice_polishing_components": [
                {"use": "koji_rice", "percent": 50},
                {"use": "kake_rice", "percent": 55},
            ]
        },
        {"rice_polishing_details": {"koji_rice_percent": 50, "kake_rice_percent": 55}},
        {
            "rice_polishing_details": [
                {"rice_role": "koji", "rice_polishing_percent": 50},
                {"rice_role": "kake", "rice_polishing_percent": 55},
            ]
        },
    ],
)
def test_legacy_role_forms_do_not_clear_a_single_catalog_number_or_rice_variety(details):
    item = bottle("sake", rice_polishing_percent=55)
    h = previous(item, **details)
    result = run(item, history=h)
    assert m.RICE not in h.checked and m.RICE not in result
    row = result[m.POLISH]
    assert row["state"] == "review" and "role_difference" in row["reasons"]
    assert row["observations"][0]["value"] == {"koji": 50, "kake": 55}


@pytest.mark.parametrize(
    "details,reason",
    [
        ({"body_percent": 55, "specification_table_percent": 60}, "source_disagreement"),
        ({"launch_2016_percent": 45, "current_percent": 50}, "release_specific"),
        ([45, 50], "polishing_scope_unknown"),
    ],
)
def test_release_and_unassigned_numbers_cannot_be_averaged(details, reason):
    item = bottle("sake")
    h = previous(item, rice_polishing_details=details)
    row = run(item, claim(m.POLISH, 50), history=h)[m.POLISH]
    assert row["state"] == "review" and reason in row["reasons"]


def test_partial_ingredient_lists_never_infer_completeness_or_delete_others():
    item = bottle("korean_traditional", ingredient_keys=["apple_fruit", "rice"])
    partial = claim(m.INGREDIENTS, ["apple_fruit"])
    assert "partial_list" in run(item, partial)[m.INGREDIENTS]["reasons"]
    complete = claim(m.INGREDIENTS, ["apple_fruit"], complete=True)
    assert "catalog_difference" in run(item, complete)[m.INGREDIENTS]["reasons"]
    empty = bottle("korean_traditional")
    assert run(empty, complete)[m.INGREDIENTS]["proposal"] == {m.INGREDIENTS: ["apple_fruit"]}
    h = previous(item, conflicting_catalog_ingredients=["쌀"])
    assert run(item, history=h)[m.INGREDIENTS]["state"] == "review"
    assert item["ingredient_keys"] == ["apple_fruit", "rice"]


@pytest.mark.parametrize(
    "keys", [["water_material", "yeast"], ["nuruk_starter"], ["koji_starter", "lactic_bacteria"]]
)
def test_water_and_starters_are_not_a_complete_ingredient_list(keys):
    item = bottle("korean_traditional", style_key="takju", ingredient_keys=keys)
    outcome = run(item)[m.INGREDIENTS]
    assert outcome["state"] == "review" and "missing_main_ingredient" in outcome["reasons"]
    task = triage.classify(item, {}, History(), making=[outcome])
    assert task["fields"][m.INGREDIENTS] == {"route": "research", "reason": "missing_main_ingredient"}
    assert item["ingredient_keys"] == keys
    empty = bottle("korean_traditional")
    result = run(empty, claim(m.INGREDIENTS, keys, complete=True))[m.INGREDIENTS]
    assert result["state"] == "review" and "proposal" not in result


def test_supplementary_ingredients_can_be_listed_and_do_not_trigger_repeat_research():
    item = bottle("korean_traditional", ingredient_keys=["water_material", "rice", "yeast"])
    assert m.INGREDIENTS not in run(item)
    partial = claim(m.INGREDIENTS, ["yeast"], role="starter")
    assert "missing_main_ingredient" not in run(item, partial)[m.INGREDIENTS]["reasons"]
    held = dict(item, ingredient_keys=["water_material", "yeast"])
    history = History(held={m.INGREDIENTS: ("old", "label")})
    outcome = run(held, history=history)[m.INGREDIENTS]
    assert outcome["state"] == "held" and "missing_main_ingredient" in outcome["reasons"]
    assert not list(triage.dispatch([triage.classify(held, {}, history, making=[outcome])]))


def test_percent_is_not_parts_and_does_not_imply_full_list():
    item = bottle("korean_traditional")
    for parts, reason in [
        ([{"percent": 80}, {"percent": 40}], "over_total"),
        ([{"ratio_parts": 100}, {"ratio_parts": 10}], "partial_proportions"),
        ([{"percent": 70}, {"ratio_parts": 30}], "invalid_proportions"),
    ]:
        h = previous(item, ingredient_proportions=parts)
        row = run(item, history=h)[m.INGREDIENTS]
        assert reason in row["reasons"] and "proposal" not in row


def test_pressure_and_pasteurisation_are_separate_and_scoped():
    item = bottle(
        "korean_traditional", production_process_keys=["atmospheric_distillation", "vacuum_distillation"]
    )
    row = run(item)[m.PRESSURE]
    assert "multiple_methods" in row["reasons"] and "proposal" not in row
    assert (
        run(
            bottle(
                "korean_traditional", style_key="korean_fruit_wine", production_process_keys=["pasteurised"]
            )
        )
        == {}
    )
    with pytest.raises(ValueError):
        run(item, claim(m.PASTEUR, "unpasteurised"))
    takju = bottle("korean_traditional", style_key="takju")
    assert run(takju, claim(m.PASTEUR, "unpasteurised"))[m.PASTEUR]["state"] == "candidate"
    assert run(bottle("sake"), claim(m.RICE, ["rice"], complete=True))[m.RICE]["state"] == "review"


def test_no_majority_or_manual_override_of_conflict():
    item = bottle("sake")
    claims = [claim(m.POLISH, 50), claim(m.POLISH, 55, "two"), claim(m.POLISH, 50, "three")]
    expected = run(item, *claims)
    for ordered in permutations(claims):
        assert run(item, *ordered, ordered[0]) == expected
    row = expected[m.POLISH]
    assert "conflicting_values" in row["reasons"]
    confirm = dict(defer(row), result="confirmed", value=50)
    assert "unsupported_confirmation" in run(item, *claims, reviews=[confirm])[m.POLISH]["reasons"]
    with pytest.raises(ValueError, match="Changed"):
        run(item, claim("undiluted", False), claim("undiluted", 0))


def test_holds_reopen_only_for_changed_field_or_identity(tmp_path):
    item = bottle("sake")
    first = claim(m.POLISH, 45)
    hold = defer(run(item, first)[m.POLISH])
    next_observation = claim("undiluted", True, "second")
    job = tmp_path / "2026-12-24_batch_making_evidence"
    job.mkdir()
    (job / "inputs.jsonl").write_text(json.dumps(first) + "\n" + json.dumps(next_observation))
    (job / "out_1.jsonl").write_text(json.dumps(hold))
    results = m.screen({"a": item}, tmp_path, {}, {}, VOCAB)
    assert {r["field"]: r["state"] for r in results} == {m.POLISH: "held", "undiluted": "candidate"}
    row = triage.classify(item, {}, History(), making=results)
    task = triage.assignment(row, item)
    assert set(task["fields"]) == {m.RICE} and "undiluted" not in task["alongside"]
    changed = run(dict(item, abv_percent=15), first, reviews=[hold])[m.POLISH]
    assert "new_evidence" in changed["reasons"]
    new = claim(m.POLISH, 45, "new")
    changed = run(item, first, new, reviews=[hold])[m.POLISH]
    confirmed = dict(defer(changed), result="confirmed", value=45)
    assert run(item, first, new, reviews=[hold, confirmed])[m.POLISH]["state"] == "candidate"
    filled = dict(item, rice_polishing_percent=45)
    done = run(filled, first, new, reviews=[hold, confirmed])[m.POLISH]
    assert done["state"] == "consistent" and "proposal" not in done
    assert run(filled, first, reviews=[hold])[m.POLISH]["state"] == "review"
    renamed = dict(filled, name_ko="다른 이름")
    assert "new_evidence" in run(renamed, first, new, reviews=[confirmed])[m.POLISH]["reasons"]
    assert run(item, first, problems={"a": {"I8": []}})[m.POLISH]["state"] == "review"


def test_specific_roles_remain_independent_and_cannot_be_declared_product_wide():
    item = bottle()
    initial = claim(m.CASK, ["ex_bourbon_cask"], role="initial")
    finish = claim(m.CASK, ["ex_wine_cask"], "second", role="finish")
    rows = run(item, initial, finish, claim(m.FINISH, False, "negative"))
    assert rows[m.CASK]["state"] == "review" and "finishing_disagreement" in rows[m.FINISH]["reasons"]
    with pytest.raises(ValueError):
        run(item, dict(initial, complete=True))
    sake = bottle("sake")
    rice = claim(m.RICE, ["rice_omachi"], role="koji")
    assert run(sake, rice)[m.RICE]["state"] == "review"


def test_new_ingredient_proportions_validate_names_and_units_without_combining_sources():
    item = bottle("korean_traditional")
    ingredients = ["rice", "wheat"]
    parts = [{"name": "rice", "percent": 80}, {"name": "wheat", "percent": 40}]
    a = claim(m.INGREDIENTS, ingredients, proportions=parts, complete=True)
    assert "over_total" in run(item, a)[m.INGREDIENTS]["reasons"]
    b = dict(a, proportions=parts[:1])
    assert run(item, b)[m.INGREDIENTS]["proposal"] == {m.INGREDIENTS: ingredients}
    c = dict(a, evidence_id="second", proportions=[{"name": "rice", "percent": 70}])
    assert "conflicting_proportions" in run(item, b, c)[m.INGREDIENTS]["reasons"]
    d = dict(a, proportions=[{"name": "yeast", "percent": 50}])
    assert "invalid_proportions" in run(item, d)[m.INGREDIENTS]["reasons"]


def test_rice_proportions_stay_with_their_varieties_and_role():
    item = bottle("sake")
    rice = "rice_yamada_nishiki"
    parts = [{"name": rice, "percent": 100}]
    jp = claim(m.RICE, [rice], proportions=parts, market="JP", verified=False, complete=True)
    result = run(item, jp)[m.RICE]
    assert result["state"] == "review" and "proposal" not in result
    assert result["observations"][0]["proportions"] == parts
    excessive = dict(jp, value=[rice, "rice_omachi"], proportions=[*parts, {"name": "rice_omachi", "percent": 20}])
    assert "over_total" in run(item, excessive)[m.RICE]["reasons"]
    koji = claim(m.RICE, [rice], role="koji", proportions=parts)
    kake = claim(m.RICE, [rice], "two", role="kake", proportions=[{"name": rice, "percent": 80}])
    assert "conflicting_proportions" not in run(item, koji, kake)[m.RICE]["reasons"]
    assert "conflicting_proportions" in run(item, koji, dict(kake, role="koji"))[m.RICE]["reasons"]
    with pytest.raises(ValueError, match="Ingredient proportions"):
        run(item, claim(m.POLISH, 65, proportions=parts))


def test_explicit_product_history_still_requires_full_field_and_current_identity():
    item = bottle("sake")
    def replay(**changes):
        h = History()
        row = claim(m.RICE, ["rice_omachi"], result="confirmed", complete=True)
        add_result(h, item, {**row, **changes}, "archive")
        return run(item, history=h)[m.RICE]

    assert replay()["proposal"] == {m.RICE: ["rice_omachi"]}
    partial = replay(complete=False, role="koji")
    assert "proposal" not in partial
    assert partial["partial_evidence_ids"] == [partial["observations"][0]["evidence_id"]]
    assert partial["observations"][0]["role"] == "koji"
    for change in ({"market": "JP"}, {"ml": 720}, {"scope": "release"}, {"scope": "unscoped"},
                   {"verified": False}, {"release_code": "2024"}, {"batch": "B"}, {"value": ["fake"]}):
        row = replay(**change)
        assert "proposal" not in row and "partial_evidence_ids" not in row
    with pytest.raises(ValueError, match="role-specific"):
        replay(role="koji")
    assert "over_total" in replay(proportions=[{"name": "rice_omachi", "percent": 120}])["reasons"]
    h = History()
    add_result(h, item, claim(m.POLISH, 50, id="other", result="confirmed"), "mismatch")
    assert not h.making


def test_multi_field_history_never_promotes_filtered_list_or_averages_polishing():
    item = bottle("sake")
    h = previous(item, scope="product", verified=True, complete=True,
                 ingredient_keys=["rice_omachi", "unmapped"], rice_polishing_by_role={"koji": 50, "kake": 60})
    rows = run(item, history=h)
    assert all("proposal" not in r and r["partial_evidence_ids"] for r in rows.values())
    assert rows[m.POLISH]["observations"][0]["value"] == {"koji": 50, "kake": 60}
    assert rows[m.RICE]["observations"][0]["value"] == ["rice_omachi"]
    assert run(item, history=previous(item, scope="product", verified=True,
                                      rice_polishing_percent=45))[m.POLISH]["proposal"] == {m.POLISH: 45}
    h = previous(item, scope="product", verified=True, rice_varieties=["rice_omachi"])
    assert run(item, history=h)[m.RICE]["partial_evidence_ids"]
    malt = bottle()
    h = previous(malt, scope="product", verified=True, peat_details="unpeated_malt", peated_malt=True)
    assert "conflicting_values" in run(malt, history=h)[m.PEAT]["reasons"]


def test_comparison_requires_matching_archive_and_screened_value():
    item = bottle("sake")
    h = previous(item, rice_grains=["Omachi"])
    source = claim(m.RICE, ["rice_omachi"], scope="unscoped", verified=False)
    row = run(item, source, history=h)[m.RICE]
    review = dict(defer(row), reason_key="partial_or_unscoped_recipe")
    row = run(item, source, history=h, reviews=[review])[m.RICE]
    overlay = {"tier": "historical_preview", "references": ["entry"], "parts": [{"key": "rice_omachi"}]}
    assert m.historical_evidence(row, overlay) == ["one"]
    assert "partial_evidence_ids" not in row and "proposal" not in row
    for changes in ({"tier": "whole"}, {"references": ["other"]}, {"parts": [{"key": "rice_kame_no_o"}]},
                    {"parts": [{"key": "rice_omachi", "role": "koji"}]}):
        assert not m.historical_evidence(row, dict(overlay, **changes))
    assert not m.historical_evidence(dict(row, reasons=["new_evidence"]), overlay)
    assert not m.historical_evidence(dict(row, reasons=["identity_unresolved"]), overlay)
    assert not m.historical_evidence(dict(row, current=["rice_omachi"]), overlay)
    assert not m.historical_evidence(dict(row, reason_key="limited_scope"), overlay)
    archived = run(bottle(), history=previous(bottle(), production_process_keys=["ex_bourbon_cask"]))
    assert m.historical_evidence(archived[m.CASK])
    assert "proposal" not in archived[m.CASK]


def test_reuse_sheet_checks_evidence_and_basis_and_ignores_preview(tmp_path):
    item = bottle("sake")
    part = claim(m.POLISH, {"koji": 35, "kake": 60})
    row = run(item, part)[m.POLISH]
    job = tmp_path / "2026-12-27_sake_fit_reuse"
    job.mkdir()
    hold = dict(defer(row), reason_key="partial_or_scoped", job=job.name, review_only=True,
                evidence_ids=["one"])
    (job / "inputs.jsonl").write_text(json.dumps(part))
    (job / "out_1.jsonl").write_text("not a review")
    def read(**changes):
        (job / "reviews.jsonl").write_text(json.dumps({**hold, **changes}))
        return m.screen({"a": item}, tmp_path, {}, {}, VOCAB)[0]
    held = read()
    assert held["state"] == "held" and held["partial_evidence_ids"] == ["one"]
    assert "proposal" not in held and "partial_evidence_ids" not in read(reason_key="identity_unresolved")
    stale = read(basis="0" * 64)
    assert stale["state"] == "review" and "partial_evidence_ids" not in stale
    with pytest.raises(ValueError, match="Unmatched"):
        read(evidence_ids=["other"])
    conflict = run(item, part, claim(m.POLISH, {"koji": 40}, "new"))[m.POLISH]
    assert "partial_evidence_ids" not in conflict


def test_unscoped_history_is_never_a_candidate_and_fresh_scope_does_not_repeat_old_hold():
    item = bottle("sake")
    h = previous(item, rice_polishing_percent=35)
    assert run(item, history=h)[m.POLISH]["state"] == "retained"
    h.held[m.POLISH] = ("prior", "spec")
    assert run(item, history=h)[m.POLISH]["state"] == "held"
    renewed = run(item, claim(m.POLISH, 35), history=h)[m.POLISH]
    assert renewed["state"] == "review" and "new_evidence" in renewed["reasons"]
    fixed = run(
        item, claim(m.POLISH, 35), history=h, reviews=[dict(defer(renewed), result="confirmed", value=35)]
    )
    assert fixed[m.POLISH]["proposal"] == {m.POLISH: 35}


def test_detail_drafts_need_verified_roles_and_linked_terms():
    item = bottle(production_process_keys=["ex_bourbon_cask", "ex_wine_cask", "cask_finishing"])
    initial = claim(m.CASK, ["ex_bourbon_cask"], role="initial")
    finish = claim(m.CASK, ["ex_wine_cask"], "finish", role="finish")
    def draft(*claims):
        return m.detail_draft(item, run(item, *claims).values())

    assert draft(initial, finish) == {"casks": [
        {"key": "ex_wine_cask", "role": "finish"},
        {"key": "ex_bourbon_cask", "role": "initial"},
    ]}
    assert draft(dict(initial, verified=False)) is None
    assert draft(dict(initial, release="edition_a")) is None
    assert draft(claim(m.CASK, ["ex_rum_cask"], role="initial")) is None
    assert draft(claim(m.CASK, ["ex_bourbon_cask", "ex_wine_cask"], complete=True)) is None
    assert draft(claim(m.AGE, "NAS")) == {"age_nas": True}
    nas = run(item, claim(m.AGE, "NAS"))[m.AGE]
    queue = list(triage.review_queue.combine({"a": item}, [], [], [], [("making", [nas])], {}))
    assert queue[0]["target_id"] == item["id"]
    assert queue[0]["fields"]["making_details"] == {
        "route": "internal", "draft": {"age_nas": True}, "basis": [nas["basis"]]}
    assert "proposal" not in nas and "making_details" not in item
    item["making_details"] = {"age_nas": True}
    assert draft(claim(m.AGE, "NAS")) is None
    assert m.AGE not in triage.missing(item)[1]
    assert run(item, claim(m.AGE, 12))[m.AGE]["state"] == "review"


def test_rice_roles_and_quantities_do_not_cross_scopes():
    item = bottle("sake", ingredient_keys=["rice_yamada_nishiki"])
    key = "rice_yamada_nishiki"
    claims = [claim(m.RICE, [key], role, role=role, proportions=[{"name": key, "percent": 100}])
              for role in ("kake", "koji")]
    claims.append(claim(m.POLISH, {"koji": 40, "kake": 60}))
    draft = m.detail_draft(item, run(item, *claims).values())
    assert draft == {"ingredients": [
        {"key": key, "role": "kake", "percent": 100, "polishing_percent": 60},
        {"key": key, "role": "koji", "percent": 100, "polishing_percent": 40},
    ]}
    assert m.detail_draft(item, run(item, claims[-1]).values()) is None
    item = bottle("korean_traditional", ingredient_keys=["rice", "nuruk_starter"])
    facts = [claim(m.INGREDIENTS, [k], role, role=role, proportions=[{"name": k, "percent": n}])
             for k, role, n in [("rice", "main", 90), ("nuruk_starter", "starter", 30)]]
    assert m.detail_draft(item, run(item, *facts).values()) is None


def test_role_polish_without_a_variety_stays_on_generic_rice():
    item = bottle("sake", ingredient_keys=["rice", "rice_omachi"], fit_review_fields=["aroma_tags"])
    levels = claim(m.POLISH, {"kake": 60, "koji": 50})
    decisions = list(run(item, levels).values())
    assert m.detail_draft(item, decisions) == {"ingredients": [
        {"key": "rice", "role": "kake", "polishing_percent": 60},
        {"key": "rice", "role": "koji", "polishing_percent": 50},
    ]}
    for field in (m.POLISH, m.INGREDIENTS, m.RICE, "producer_key"):
        assert m.detail_draft(dict(item, fit_review_fields=[field]), decisions) is None
    assert m.detail_draft(item, run(item, dict(levels, verified=False)).values()) is None
    with pytest.raises(ValueError, match="another product"):
        m.detail_draft(dict(item, id="other"), decisions)
    conflict = claim(m.POLISH, {"kake": 40}, "other")
    for pair in permutations([levels, conflict]):
        assert m.detail_draft(item, run(item, *pair).values()) is None


def test_role_draft_keeps_named_rice_when_only_polishing_is_held():
    item = bottle("sake", ingredient_keys=["rice", "rice_omachi"])
    named = claim(m.RICE, ["rice_omachi"], "named", role="koji")
    levels = claim(m.POLISH, {"koji": 50})
    decisions = list(run(item, levels, named).values())
    screened = [{"id": "a", "fields": {m.POLISH: {"route": "held"}}, "internal": {}}]
    queue = list(triage.review_queue.combine({"a": item}, screened, [], [], [("making", decisions)], {}))
    assert queue[0]["fields"]["making_details"]["draft"] == {
        "ingredients": [{"key": "rice_omachi", "role": "koji"}],
    }
