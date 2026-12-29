from tools.catalog.field_rules.fit_holds import fit_holds


def decision(field, reason, **overrides):
    return {
        "field": field,
        "state": "review",
        "id": "wine",
        "target_id": "v",
        "current": {field: ["merlot"]},
        "reasons": [reason],
        **overrides,
    }


def test_only_a_conflicting_field_on_the_exact_target_is_proposed_and_old_holds_survive():
    items = {
        "wine": {"abv_percent": 12},
        "v": {
            "vintage_year": 2021,
            "fit_review_fields": ["grape_shares"],
            "abv_percent": 13,
        },
    }
    results = [
        decision("grape_variety_keys", "conflicting_lists", state="held"),
        decision("grape_shares", "conflicting_shares"),
        decision("grape_shares", "catalog_share_difference", target_id=None),
        decision(
            "grape_variety_keys",
            "catalog_list_difference",
            target_id="wine",
            current={},
        ),
    ]
    signals = [
        {"id": "wine", "checks": ["midpoint_candidate", "vintage_only_value"]},
        {"id": "v", "checks": ["label_difference"]},
    ]
    result = list(fit_holds(items, [("grape", results)], signals))
    assert result == [
        {
            "id": "v",
            "vintage_year": 2021,
            "proposal": {
                "fit_review_fields": ["grape_shares", "grape_variety_keys"],
                "abv_needs_review": True,
            },
        }
    ]
    assert items["v"]["fit_review_fields"] == ["grape_shares"]
    items["v"].update(result[0]["proposal"])
    assert not list(fit_holds(items, [("grape", results)], signals))


def test_proposals_do_not_treat_weak_leads_absence_or_retained_notes_as_disputes():
    rows = [
        decision("peat_details", "text_only", state="held"),
        decision("cask_details", "partial_list"),
        decision("ingredient_keys", "existing_discrepancy", current=None),
        decision("rice_polishing_percent", "role_difference", current=55),
        decision("age_statement_or_nas", "invalid_age", state="retained"),
    ]
    abv = [decision("abv_percent", "conflicting_values", state="held")]
    assert list(fit_holds({"v": {}}, [("making", rows), ("abv", abv)], [])) == [
        {
            "id": "v",
            "vintage_year": None,
            "proposal": {"fit_review_fields": ["rice_polishing_percent"]},
        },
    ]
    abv[0].pop("field")
    (result,) = fit_holds({"v": {"abv_percent": 0}}, [("abv", abv)], [])
    assert result["proposal"] == {"abv_needs_review": True}
