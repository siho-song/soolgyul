"""Compare evidence for the grape list and proportions independently, without updating bottles."""

from __future__ import annotations

from collections import defaultdict
from itertools import chain
from pathlib import Path

from tools.catalog.dictionary.item_facts import grape_issues, grape_key, grape_list_issues
from tools.catalog.field_rules import evidence as ledger

LIST = "grape_variety_keys"
SHARES = "grape_shares"
FULL = "complete_grape_list"
LIST_ERRORS = {"invalid_grape", "duplicate_grape", "overlapping_grape", "unknown_grape", "unlisted_grape"}
IDENTITY_RULES = {"I8", "I9", "C1", "G1", "C5", "N3", "N5"}


def _amount(value):
    if isinstance(value, list) and len(value) == 2 and value[0] == value[1]:
        value = value[0]
    if isinstance(value, list):
        return [float(n) for n in value]
    return float(value)


def _blend(row, vocab, *, catalog=False):
    """Canonicalize only after checking aliases. Never drop a duplicate percentage."""
    names = row.get(LIST)
    complete = row.get(FULL, False)
    shares = row.get(SHARES)
    issues = {code for code, _ in grape_issues(row, review=catalog or complete)}
    issues.update(code for code, _ in grape_list_issues(names, vocab))
    if not catalog and not names:
        issues.add("invalid_grape")
    names = [] if "invalid_grape" in issues else sorted(grape_key(g) for g in names or [])
    if shares is None:
        shares = {}
    if not issues.intersection({"duplicate_share", "invalid_share", "invalid_shares", "invalid_grape"}):
        shares = {grape_key(g): _amount(value) for g, value in shares.items()}
    return {LIST: names, SHARES: shares, FULL: complete, "issues": sorted(issues)}


def _observation(row, items, vocab):
    scope = ledger.observation_scope(row, items, {LIST, SHARES, FULL})
    if items[scope["id"]]["category"] != "wine" or type(row.get(FULL, False)) is not bool:
        raise ValueError(f"Invalid wine observation {scope['evidence_id']}")
    return {**scope, **_blend(row, vocab)}


def _compare_lists(claims, current):
    reasons = set()
    lists = {tuple(r[LIST]) for r in claims if r[FULL]}
    if not any(ledger.direct(r) and r[FULL] and not r["issues"] for r in claims):
        reasons.add("no_verified_full_list")
    if any(not r[FULL] for r in claims) and not lists:
        reasons.add("partial_list")
    for r in [*claims, current]:
        reasons.update(LIST_ERRORS.intersection(r["issues"]))
    for names in lists:
        if any(not set(r[LIST]).issubset(names) for r in claims):
            reasons.add("conflicting_lists")
        if current[LIST] and tuple(current[LIST]) != names:
            reasons.add("catalog_list_difference")
    if current[LIST] and any(set(r[LIST]) - set(current[LIST]) for r in claims):
        reasons.add("catalog_list_difference")
    agreed = list(next(iter(lists))) if len(lists) == 1 else None
    return reasons, agreed


def _compare_shares(claims, current):
    reasons = set()
    known = defaultdict(set)
    complete_lists = set()
    full = {}
    for r in [*claims, current]:
        reasons.update(set(r["issues"]) - LIST_ERRORS)
        if r["issues"]:
            continue
        if r[FULL]:
            complete_lists.add(tuple(r[LIST]))
        for name, value in r[SHARES].items():
            known[name].add(tuple(value) if isinstance(value, list) else (value, value))
        if r is not current and r[FULL] and ledger.direct(r) and set(r[SHARES]) == set(r[LIST]):
            full[ledger.fingerprint(r[SHARES])] = r[SHARES]
    # Even disjoint partial disclosures can exceed 100% together. Only a
    # declared full list can establish that the unreported remainder is missing.
    if known:
        bounds = {name: [max(a for a, _ in spans), min(b for _, b in spans)]
                  for name, spans in known.items()}
        names = {key for r in [*claims, current] if not r["issues"] for key in r[LIST]}
        complete = len(complete_lists) == 1 and names == set(next(iter(complete_lists)))
        if grape_issues({LIST: list(names), SHARES: bounds}, review=complete):
            reasons.add("conflicting_shares")
        elif any(len(spans) > 1 for spans in known.values()):
            reasons.add("different_precision")
    if not full:
        reasons.add("no_verified_full_shares")
        if any(
            r[SHARES] and (not r[FULL] or set(r[LIST]) - set(r[SHARES]))
            for r in claims
            if isinstance(r[SHARES], dict)
        ):
            reasons.add("partial_shares")
    agreed = next(iter(full.values())) if len(full) == 1 else None
    if agreed and current[SHARES] and current[SHARES] != agreed:
        reasons.add("catalog_share_difference")
    return reasons, agreed


def _annual_difference(field, agreed, row):
    if field == LIST:
        return bool(set(row[LIST]) - set(agreed)) or (row[FULL] and row[LIST] != agreed)
    return isinstance(row[SHARES], dict) and any(agreed.get(g) != v for g, v in row[SHARES].items())


def _valid_confirmation(field, value):
    if field == LIST:
        return (
            isinstance(value, list) and bool(value) and all(isinstance(g, str) and g.strip() for g in value)
        )
    return (
        field == SHARES
        and isinstance(value, dict)
        and bool(value)
        and not grape_issues({LIST: list(value), SHARES: value}, review=True)
    )


def _outcome(result, prior, held, agreed, old):
    reasons = result["reasons"]
    if old and old["result"] == "deferred":
        result.update(reason_key=old["reason_key"], next_evidence=old["next_evidence"])
        return "held"
    if old:
        value = old["value"]
        value = (
            sorted(grape_key(g) for g in value)
            if result["field"] == LIST
            else {grape_key(g): _amount(v) for g, v in value.items()}
        )
        if reasons or value != agreed:
            reasons.add("unsupported_confirmation")
    elif held and not prior and not result["observations"]:
        result.update(reason_key="already_deferred", next_evidence=held[1])
        return "held"
    elif prior or held:
        reasons.add("new_evidence")
    if reasons:
        return "review"
    if result["current"][result["field"]]:
        return "consistent"
    result["proposal"] = {result["field"]: agreed}
    return "candidate"


def _catalog_scopes(items, groups, problems, vocab):
    for uid, hits in problems.items():
        item = items[uid]
        if "C4" not in hits or item["category"] != "wine":
            continue
        if item["publish_status"] == "published":
            groups.setdefault((uid, None), [])
        elif item.get("wine_item_id") in items and item.get("vintage_year"):
            groups.setdefault((item["wine_item_id"], item["vintage_year"]), [])
    children, annual = {}, defaultdict(list)
    for item in items.values():
        uid, year = item.get("wine_item_id"), item.get("vintage_year")
        if item["publish_status"] != "vintage" or not uid or not year:
            continue
        if (uid, year) in groups:
            if (uid, year) in children:
                raise ValueError(f"Ambiguous catalog vintage {(uid, year)}")
            children[uid, year] = item
        if (uid, None) in groups:
            annual[uid].append(_blend(item, vocab, catalog=True))
    for (uid, year), claims in groups.items():
        if year is not None:
            annual[uid].extend(claims)
    return children, annual


def decisions(items, observations, reviews=(), *, vocab, history=None, problems=None):
    history, problems = history or {}, problems or {}
    groups = ledger.group_observations((_observation(r, items, vocab) for r in observations), "grape")
    children, annual = _catalog_scopes(items, groups, problems, vocab)
    # A catalog-only C4 issue can disappear after correction. Its old hold remains
    # valid history but must not create a new task on a clean bottle.
    reviews = list(reviews)
    scopes = set(groups)
    inactive = {(r["id"], r["vintage_year"]) for r in reviews if r.get("result") == "deferred"} - scopes
    if inactive:
        for item in items.values():
            key = (item.get("wine_item_id") or item["id"], item.get("vintage_year"))
            if item["category"] == "wine" and key in inactive:
                scopes.add(key)
    prior = ledger.review_index(
        reviews,
        {(uid, y, field) for uid, y in scopes for field in (LIST, SHARES)},
        "grape",
        _valid_confirmation,
    )
    for uid, year in sorted(groups, key=lambda k: (k[0], k[1] or 0)):
        product, claims = items[uid], groups[uid, year]
        target = product if year is None else children.get((uid, year))
        current = _blend(target or {}, vocab, catalog=True)
        h = history.get(target["id"]) if target else None
        reasons = set()
        if not target:
            reasons.add("no_catalog_vintage")
        for item in (product, target):
            if not item:
                continue
            previous = history.get(item["id"])
            if (
                item["category"] != "wine"
                or IDENTITY_RULES.intersection(problems.get(item["id"], {}))
                or (
                    previous
                    and (
                        {"identity", "vintage_link", "*"}.intersection(previous.held)
                        or previous.pilot.get("vintage_link") == "series_only"
                    )
                )
            ):
                reasons.add("identity_unresolved")
        list_reasons, names = _compare_lists(claims, current)
        share_reasons, shares = _compare_shares(claims, current)
        fields = []
        if claims or "unlisted_grape" in current["issues"]:
            fields.append((LIST, list_reasons, names))
        has_ratios = any(r[SHARES] or "invalid_shares" in r["issues"] for r in claims)
        catalog_issue = target and "C4" in problems.get(target["id"], {})
        if has_ratios or catalog_issue or (current[SHARES] and current["issues"]):
            fields.append((SHARES, share_reasons, shares))
        list_state = None
        for field, flags, agreed in fields:
            flags.update(reasons)
            if h and field in h.conflicts:
                flags.add("existing_discrepancy")
            if field == SHARES and list_state in ("review", "held"):
                flags.add("unresolved_list")
            relevant_years = []
            if year is None and agreed:
                relevant_years = sorted(
                    ledger.fingerprint(r) for r in annual[uid] if _annual_difference(field, agreed, r)
                )
            if relevant_years:
                flags.add("different_vintage_list" if field == LIST else "different_vintage_shares")
            scope = [ledger.identity(product), ledger.identity(target), field]
            proof = [claims, sorted(flags), relevant_years]
            basis = ledger.fingerprint([*scope, current, *proof])
            field_reviews = prior[uid, year, field]
            old = field_reviews.get(basis)
            if not old and field_reviews and not flags and agreed and current[field] == agreed:
                # Shares may have been filled alongside the list or after it.
                before = [{**current, field: [] if field == LIST else {}}]
                if current[LIST] == names and current[SHARES] == shares:
                    before.append({**current, LIST: [], SHARES: {}})
                old = ledger.confirmed_fill(field_reviews, *(ledger.fingerprint([*scope, b, *proof]) for b in before))
            result = {
                "id": uid,
                "vintage_year": year,
                "target_id": target["id"] if target else None,
                "field": field,
                "current": current,
                "observations": claims,
                "basis": basis,
                "reasons": flags,
            }
            hold = h.held.get(field) if h else None
            if not claims and h and field == LIST:
                hold = hold or h.held.get(SHARES)
            result["state"] = _outcome(result, field_reviews, hold, agreed, old)
            if field == SHARES and result["state"] == "candidate" and list_state == "candidate":
                result["requires"] = {LIST: names}
            result["reasons"] = sorted(flags)
            if field == LIST:
                list_state = result["state"]
                if (list_state == "review" and flags == {"no_verified_full_list", "partial_list"}
                        and not current[LIST] and year is None
                        and not any(v[LIST] or v["issues"] for v in annual[uid])):
                    parts = [c for c in claims if not c["issues"] and c[LIST] and not c[FULL]]
                    direct = [c["evidence_id"] for c in parts if ledger.direct(c)]
                    if direct:
                        result["partial_evidence_ids"] = direct
                    elif h and parts and all(
                        c["scope"] == "unscoped" and not (c["ml"] or c["market"] or c["release"])
                        and any(c["evidence_id"] == old["evidence_id"] for old in h.blends)
                        for c in claims
                    ):
                        result["comparison_only_ids"] = [c["evidence_id"] for c in parts]
            yield result


def screen(items, folder: Path, history, problems, vocab):
    observations, reviews = ledger.jobs(folder, "grape")
    prior = (r for h in history.values() for r in h.blends)
    return list(
        decisions(items, chain(prior, observations), reviews, vocab=vocab, history=history, problems=problems)
    )
