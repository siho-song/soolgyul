"""Local name resolution. It never supplies a service key, a blend or a sensory profile."""

import json
import re
from collections import defaultdict

from tools.catalog.dictionary.item_facts import grape_key
from tools.catalog.evidence_store import digest
from tools.catalog.manage import review, store
from tools.catalog.normalization import labels
from tools.catalog.support import canonical_json as encode
from tools.label_bench.match.fold import fold


def checked_name(row, record):
    """Match both the reviewed decision and the precise archived line behind it."""
    rid, job, origin, source = record
    decision = row["review"]
    key = decision.get("proposed_key")
    if (
        row["issues"] != ["missing_term"]
        or not isinstance(key, str)
        or not re.fullmatch(r"[a-z][a-z0-9_]*", key)
        or decision.get("domain") != "grape"
        or decision.get("category") != "wine"
        or not source.get("evidence")
        or not isinstance(source.get("official_name"), str)
        or not source["official_name"].strip()
        or source.get("field") != "grape_dictionary"
        or source.get("id") != row["key"]
        or source.get("canonical_key")
        or decision.get("canonical_key")
        or decision.get("detail") != job + "/" + origin
    ):
        return None
    for data in (source, decision):
        if (
            data.get("basis") != row["basis"]
            or data.get("key") != row["key"]
            or data.get("classification") != "new"
            or data.get("scope") != "name_only"
            or data.get("result") != "confirmed"
            or data.get("proposed_key") != key
            or data.get("review_only") is not True
            or data.get("next_evidence")
        ):
            return None
    return dict(key=key, official_name=labels.text(source["official_name"]), record=rid)


def attach(db, rows):
    """Rebuild the local index against the current review and label vocabulary."""
    requested = defaultdict(list)
    for row in rows:
        decision = row.get("review") or {}
        if (
            row["domain"] == "grape"
            and row["category"] == "wine"
            and row["route"] == "previous"
            and decision.get("classification") == "new"
        ):
            ref = decision.get("detail")
            if isinstance(ref, str) and "/" in ref:
                requested[ref].append(row)
    if not requested:
        return
    sources = defaultdict(list)
    for job in {s.rpartition("/")[0] for s in requested}:
        for rid, origin, raw in db.execute(
            """select id,origin,payload from record where job=? and kind='history'
          and field='grape_dictionary' and scope='name_only' and release='{}' and parent='' and year=0 and item=json_extract(payload,'$.key')""",
            (job,),
        ):
            sources[job + "/" + origin].append((rid, job, origin, json.loads(raw)))
    by_key = defaultdict(set)
    by_label = defaultdict(set)
    accepted = []
    for ref, group in requested.items():
        if len(group) != 1 or len(sources[ref]) != 1:
            continue
        row = group[0]
        name = checked_name(row, sources[ref][0])
        if not name:
            continue
        tokens = (row["key"], name["key"], name["official_name"])
        forms = {fold(word.replace("_", " ")) for word in tokens}
        by_key[name["key"]].add(name["official_name"])
        for token in forms:
            by_label[token].add(name["key"])
        accepted.append((row, name, forms))
    for row, name, forms in accepted:
        competitors = set()
        for word in forms:
            competitors.update(labels.grape_candidates(word))
            competitors.update(by_label[word] - {name["key"]})
        for key in (row["key"], name["key"]):
            if grape_key(key) in labels.grape_keys():
                competitors.add(grape_key(key))
        if competitors or len(by_key[name["key"]]) != 1 or "" in forms:
            row["route"] = "conflict"
            row["name_conflict"] = dict(name, candidates=sorted(competitors))
        else:
            row["route"] = "name_only"
            row["local_name"] = name


def index(db):
    names = {}
    for (raw,) in db.execute(
        "select detail from term_review where route in ('name_only','conflict') and decision is null"
    ):
        row = json.loads(raw)
        if "local_name" in row:
            names[row["key"]] = row["local_name"]
        elif "name_conflict" in row:
            names[row["key"]] = dict(status="name_conflict")
    return names


def for_item(db, item, registry=None, *, aliases=None):
    if item["category"] != "wine":
        return {}
    registry = index(db) if registry is None else registry
    result = {}
    for raw in item.get("grape_variety_keys") or []:
        if group := labels.grape_groups().get(raw):
            result[raw] = dict(status="group_member", group=group)
            if aliases is not None:
                key = aliases.item_key(
                    "wine", "grape_variety_keys", raw, item.get("country_code"), item.get("region_key")
                )
                if aliases.lookup(key)["status"] == "hold":
                    result[raw]["status"] = "alias_hold"
            continue
        if labels.alias_review(raw):
            result[raw] = dict(status="alias_review")
            if aliases is not None:
                key = aliases.item_key(
                    "wine", "grape_variety_keys", raw, item.get("country_code"), item.get("region_key")
                )
                match = aliases.lookup(key)
                if match["status"] == "reviewed":
                    result[raw] = dict(match, status="reviewed_synonym")
                elif match["status"] == "hold":
                    result[raw] = dict(match, status="alias_hold")
            continue
        if raw not in registry:
            continue
        name = registry[raw]
        if name.get("status") == "name_conflict":
            result[raw] = name
            continue
        job, origin, payload = db.execute(
            "select job,origin,payload from record where id=?", (name["record"],)
        ).fetchone()
        source = json.loads(payload)
        uid = item["id"]
        if uid in (source.get("scope_exception_ids") or []):
            result[raw] = dict(status="scope_exception")
            continue
        entry = result[raw] = dict(name, status="name_only")
        if uid not in source.get("item_ids", []):
            continue
        observations = []
        for rid, doc in db.execute(
            """select id,payload from record where item=? and scope=? and parent=? and year=?
            and release='{}' and field='grape_variety_keys' and kind='history' and job=?""",
            (uid, item["publish_status"], item["wine_item_id"] or "", item["vintage_year"] or 0, job),
        ):
            data = json.loads(doc)
            if data.get("key") == raw:
                observations.append((rid, data))
        if len(observations) != 1:
            continue
        rid, data = observations[0]
        if (
            data.get("scope_of_decision") == "name_resolution"
            and data.get("field") == "grape_variety_keys"
            and data.get("usage_verified") is True
            and data.get("review_only") is True
            and data.get("result") == "confirmed"
            and data.get("id") == uid
            and data.get("scope") == item["publish_status"]
            and data.get("parent_id") == item["wine_item_id"]
            and data.get("vintage_year") == item["vintage_year"]
            and data.get("classification") == "new"
            and data.get("proposed_key") == name["key"]
            and str(data.get("term_line")) == origin.rsplit(":", 1)[-1]
            and data.get("product_check")
            and not data.get("next_evidence")
            and not data.get("usage_next_evidence")
        ):
            entry.update(status="usage_evidence", usage_record=rid)
    return result


def register(db, expected=None):
    """Only update derived name metadata. No service dictionary release or product write."""
    store.check_books(db)
    rows = []
    previous = {}
    for (
        basis,
        route,
        raw,
    ) in db.execute("""select basis,route,detail from term_review where route in ('previous','name_only','conflict')
        and decision is null and json_extract(detail,'$.domain')='grape'
        and json_extract(detail,'$.review.classification')='new' order by basis"""):
        old = dict(json.loads(raw), basis=basis, route=route)
        if route == "conflict" and "name_conflict" not in old:
            continue
        previous[basis] = old
        row = dict(old, route="previous")
        row.pop("local_name", None)
        row.pop("name_conflict", None)
        rows.append(row)
    attach(db, rows)
    changes = [r for r in rows if r != previous[r["basis"]]]
    stamp = digest(encode(changes).encode())
    result = dict(
        basis=stamp,
        unchanged=len(rows) - len(changes),
        updates=len(changes),
        conflicts=sum("name_conflict" in r for r in changes),
        spellings=sum("local_name" in r for r in changes),
        cultivars=len({r["local_name"]["key"] for r in changes if "local_name" in r}),
    )
    if expected is None:
        return result
    if expected != stamp or not changes:
        raise ValueError("need a fresh nonempty grape name preview")
    backup = store.backup(db, "local review of grape names " + stamp[:12])
    for row in changes:
        basis, route = row.pop("basis"), row.pop("route")
        if (
            db.execute(
                """update term_review set route=?,detail=? where basis=?
                and route=? and decision is null""",
                (route, encode(row), basis, previous[basis]["route"]),
            ).rowcount
            != 1
        ):
            raise ValueError("stale grape name review")
    review.log(db, None, "grape_names", dict(result, backup=backup.name))
    return dict(result, backup=backup.name)


def group_items(db, key):
    """Find bottles by a group or member. Never infer which member a group-only listing meant."""
    store.check_books(db)
    groups = labels.grape_groups()
    key = labels.grape(key)
    group = groups.get(key, key)
    members = sorted(k for k, parent in groups.items() if parent == group)
    if not members:
        raise ValueError("unknown grape group")
    wanted = {group, *members}
    items = []
    for uid, names in db.execute(
        "select id,grape_variety_keys from item where category='wine' order by id"
    ):
        stated = [k for k in json.loads(names or "[]") if k in wanted]
        if stated:
            items.append(dict(id=uid, stated=stated, overlap=group in stated and len(stated) > 1))
    return dict(group=group, members=members, count=len(items), items=items)
