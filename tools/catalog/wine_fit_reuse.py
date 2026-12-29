"""Build comparison inputs without changing the reported recipe or tasting profile."""

from tools.catalog.sensory_reuse import observations
from tools.catalog.sensory.level_source_grades import KIND, display_estimates, stored_grade, valid_level


def product_evidence(row, item_id):
    return (
        row.get("id") == item_id
        and row.get("scope") == "product"
        and row.get("verified") is True
        and not row.get("issues")
        and all(
            row.get(k) is None
            for k in ("parent_id", "vintage_year", "release", "market", "ml")
        )
    )


def grape_facts(item, conflict, review, evidence, held=()):
    """Only support positive membership. Never use the reported ratios to fill a list."""
    iid = item["id"]
    if (
        item.get("category") != "wine"
        or item.get("publish_status") != "published"
        or item.get("wine_item_id") is not None
        or item.get("vintage_year") is not None
        or "grape_variety_keys" in held
        or "grape_variety_keys" in (item.get("fit_review_fields") or [])
        or conflict["id"] != iid
        or review["id"] != iid
        or conflict.get("scope") != "published"
        or conflict.get("vintage_year") is not None
        or conflict.get("parent_id") is not None
        or not conflict["aligned"]["remaining_issues"]
        or any(
            item[k] != conflict["existing"][k]
            for k in ("grape_variety_keys", "grape_shares")
        )
    ):
        return None
    decision = review["decision"]
    if decision not in {"same", "partial", "supplement"}:
        return None
    keys = set(review["grapes"])
    if not keys or len(keys) != len(review["grapes"]):
        return None
    existing = set(conflict["aligned"]["grape_variety_keys"])
    if decision == "same" and existing != keys:
        return None
    if decision == "supplement" and not existing < keys:
        # A substitution may describe a new edition. Don't mask a deletion.
        return None
    matches = []
    prior = conflict.get("previous_observations", [])
    for row in [*prior, *evidence]:
        if not product_evidence(row, iid) or not row.get("evidence_id"):
            continue
        if row not in prior and row["evidence_id"] not in conflict["evidence_ids"]:
            continue
        named = set(row["grape_variety_keys"])
        if not keys <= named:
            continue
        if decision != "partial" and not (
            row.get("complete_grape_list") is True
            and keys == named
            and row["evidence_id"] == conflict.get("list_evidence_id")
            and set(conflict.get("confirmed_grapes") or []) == keys
            and conflict.get("grape_list_result") in ("confirmed", "previous")
            and conflict.get("list_scope")
            in ("current_specification", "previous_product")
        ):
            continue
        matches.append(row["evidence_id"])
    if not matches:
        return None
    return {
        "supported_grapes": sorted(keys),
        "evidence_ids": sorted(set(matches)),
        "complete_grape_list": decision != "partial",
        "fit_review_fields": sorted(
            set(held) | set(item.get("fit_review_fields") or []) | {"grape_shares"}
        ),
    }


def nose_observations(current, archived, record, allowed, exact, reviewed):
    """Keep unknown terms alongside their original section. Reviews are per item."""
    if (
        not current
        or current[1:5] != ["wine", "published", None, None]
        or record.get("conflicts")
        or record.get("strength_mismatch")
        or record.get("conditional")
        or any(record.get(k) is not None for k in ("release", "market", "ml", "year"))
        or record.get("verified") is False
    ):
        return []
    result = []
    for item in observations(current, archived, record, "aroma_tags"):
        if any(item.get(k) for k in ("condition", "vintage_year", "release", "market")):
            continue
        label = item["expression"].strip()
        tag = item.get("tag")
        match = exact.get(("aroma", label))
        if tag not in allowed:
            tag = match or reviewed.get((current[0], label))
        elif match and tag != match:
            tag = None
        result.append(
            {
                "section": "aroma",
                "expression": label,
                "tag": tag if tag in allowed else None,
            }
        )
    return result


def bottle_value(identity, profile, observation, scope, listing, check):
    """A numeric gauge printed for this wine can be tested separately from a kind estimate."""
    iid, field, score = observation["id"], observation["field"], observation["observed"]
    if (
        identity[:5] == [iid, "wine", "published", None, None]
        and profile["id"] == scope["id"] == check["id"] == iid
        and field in ("body", "sweetness")
        and valid_level(score)
        and observation["route"] == "estimate"
        and stored_grade(observation["registered_grade"]) == KIND
        and valid_level(observation["registered"])
        and display_estimates(profile).get(field) == observation["registered"]
        and scope["scope"] == "published"
        and scope["parent_id"] is None
        and scope["vintage_year"] is None
        and scope["dev_matched"] is True
        and scope["strength"] == "same"
        and scope["abv"] == identity[8]
        and scope["country"] == identity[7]
        and scope["origin"] == "importer"
        and scope["ref"] == observation["ref"] == listing["ref"]
        and scope["case"] == observation["case"] == check["case"]
        and scope["title"] == listing["name"]
        and scope["listed_ko"] == listing["ko"] == identity[5]
        and listing["detail"]
        and listing["assigned_id"] == iid
        and listing["matched_ids"] == [iid]
        and listing["levels"].get(field) == score
        and field not in listing["level_review"]
        and check["checked_refs"] == [scope["ref"]]
        and check["verified"] is True
        and check["checked_text"]
        and "identity" not in check["flags"]
    ):
        return score
    return None
