"""Scope and replay rules shared by catalog observation jobs."""

from __future__ import annotations

import hashlib
import json
import re
from collections import defaultdict
from pathlib import Path

OBSERVATION_FIELDS = {
    "id",
    "evidence_id",
    "scope",
    "vintage_year",
    "market",
    "ml",
    "release",
    "verified",
}


def _unique_keys(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise ValueError(f"Duplicate field in observation or review: {key}")
        result[key] = value
    return result


def _records(path):
    with path.open(encoding="utf-8") as source:
        for line in source:
            if line.strip():
                yield json.loads(line, object_pairs_hook=_unique_keys)


def observation_scope(row, items, fields):
    # IDs identify collected observations, never a source name or a URL.
    key = row.get("evidence_id")
    # Older review jobs number their inputs within each sheet. The local
    # number is neither a product identifier nor part of the evidence.
    numbered = "case" in row
    if numbered:
        if type(row["case"]) is not int or row["case"] < 1:
            raise ValueError(f"Invalid review case for {key}")
        row = {k: v for k, v in row.items() if k != "case"}
    if not isinstance(key, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,100}", key):
        raise ValueError("Invalid catalog evidence ID")
    item = items.get(row.get("id"))
    # Those sheets referenced the vintage row by its own ID. Join only an
    # exact child/year to its published parent, retaining the year and the
    # original lack of verification. Ambiguous children fail in decisions().
    if numbered and item and item.get("publish_status") == "vintage":
        parent = items.get(item.get("wine_item_id"))
        if (
            item.get("category") != "wine" or not parent or parent.get("category") != "wine"
            or row.get("scope") != "vintage" or row.get("verified") is not False
            or item.get("vintage_year") != row.get("vintage_year")
        ):
            raise ValueError(f"Invalid archived vintage for {key}")
        item = parent
    if (
        not item
        or item["publish_status"] != "published"
        or item.get("wine_item_id")
        # A non-wine release can carry a year on the product itself.
        # Only wine observations can address a separate vintage below.
        or (item.get("vintage_year") is not None and item.get("category") == "wine")
    ):
        raise ValueError(f"Expected a product ID for catalog evidence {key}")
    year = row.get("vintage_year")
    if year is not None and (type(year) is not int or not 1000 <= year <= 9999 or item["category"] != "wine"):
        raise ValueError(f"Invalid vintage for catalog evidence {key}")
    scope = row.get("scope")
    if scope not in {"product", "vintage", "unscoped", "release"} or (
        scope == "vintage" and year is None or scope in ("product", "unscoped") and year is not None
    ):
        raise ValueError(f"Invalid scope for catalog evidence {key}")
    ml, market, release = row.get("ml"), row.get("market"), row.get("release")
    if ml is not None and (type(ml) is not int or ml <= 0):
        raise ValueError(f"Invalid volume for catalog evidence {key}")
    if market is not None and (not isinstance(market, str) or not re.fullmatch("[A-Z]{2}", market)):
        raise ValueError(f"Invalid market for catalog evidence {key}")
    # Bottler initials and cask numbers can contain & and #.
    if release is not None and (
        not isinstance(release, str) or not re.fullmatch(r"[\w .&#-]{1,80}", release) or not re.search(r"\w", release)
    ):
        raise ValueError(f"Invalid release for catalog evidence {key}")
    if row.keys() - OBSERVATION_FIELDS - fields:
        raise ValueError(f"Unexpected catalog evidence attributes for {key}")

    if type(row.get("verified", False)) is not bool:
        raise ValueError(f"Invalid verification flag for {key}")
    return {
        "evidence_id": key,
        "id": item["id"],
        "scope": scope,
        "vintage_year": year,
        "ml": ml,
        "market": market,
        "release": release,
        "verified": row.get("verified", False),
    }


def identity(item):
    if not item:
        return None
    return [
        item.get(k)
        for k in (
            "id",
            "wine_item_id",
            "vintage_year",
            "publish_status",
            "category",
            "name_en",
            "name_ko",
            "producer_key",
            "style_key",
            "country_code",
            "region_key",
        )
    ]


def fingerprint(payload):
    data = json.dumps(payload, sort_keys=True, separators=(",", ":"), allow_nan=False)
    return hashlib.sha256(data.encode()).hexdigest()


def direct(obs):
    return (
        obs["verified"]
        and obs["scope"] in ("product", "vintage")
        and not (obs["ml"] or obs["market"] or obs["release"])
    )


def jobs(folder: Path, topic: str):
    inputs = sorted(folder.glob(f"*_{topic}_evidence/inputs.jsonl"))
    observations = (row for path in inputs for row in _records(path))
    reviews = (
        row for path in inputs for log in sorted(path.parent.glob("out_*.jsonl")) for row in _records(log)
    )
    return observations, reviews


def group_observations(observations, topic):
    groups = defaultdict(list)
    seen = {}
    for obs in observations:
        key = obs["evidence_id"]
        if key in seen:
            if fingerprint(seen[key]) != fingerprint(obs):
                raise ValueError(f"Changed {topic} evidence ID {key}. Append a new observation.")
            continue
        seen[key] = obs
        groups[obs["id"], obs["vintage_year"]].append(obs)
    for group in groups.values():
        group.sort(key=lambda o: o["evidence_id"])
    return groups


def review_index(reviews, groups, topic, valid_confirmation):
    prior = defaultdict(dict)
    for row in reviews:
        key = (row["id"], row["vintage_year"], row["field"])
        status = row.get("result")
        if (
            key not in groups
            or status not in ("deferred", "confirmed")
            or (status == "deferred" and not (row.get("next_evidence") and row.get("reason_key")))
            or (status == "confirmed" and not valid_confirmation(row["field"], row.get("value")))
            or not re.fullmatch("[a-f0-9]{64}", row.get("basis", ""))
        ):
            raise ValueError(f"Invalid {topic} review for {key}")
        previous = prior[key].setdefault(row["basis"], row)
        if previous != row:
            raise ValueError(f"Conflicting {topic} reviews for {key}")
    return prior


def confirmed_fill(prior, *empty_bases):
    """A matching fill changes the snapshot. Only a confirmation of the empty slot
    can follow it, with the same identity, observations and checks. Never carry a
    deferral forward. Callers still validate the confirmed value against the evidence.
    """
    for basis in empty_bases:
        old = prior.get(basis)
        if old and old["result"] == "confirmed":
            return old
    return None
