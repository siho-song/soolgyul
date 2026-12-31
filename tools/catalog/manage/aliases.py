"""Reviewed spellings for local intake. Built-in dictionaries retain ownership of their keys."""

import json
import unicodedata
from collections import defaultdict
from functools import cached_property

from tools.catalog import intake
from tools.catalog.dictionary import project
from tools.catalog.evidence_store import digest
from tools.catalog.field_contract import BLEND, destination_fields
from tools.catalog.field_rules import check, producer_review
from tools.catalog.manage import grape_names, review, store
from tools.catalog.normalization import labels
from tools.catalog.sensory import expressions as sense
from tools.catalog.support import canonical_json as encode

GRAPE = "grape_variety_keys"
PROCESS = "production_process_keys"
MAKER = "producer_key"
TAGS = set(check.TAG_FIELDS)
TERMS = {"ingredient_keys", PROCESS, "style_key"}
FIELDS = {GRAPE, MAKER, "country_code", "region_key", *TERMS, *TAGS}
MODES = ("link", "synonym", "search", "hold", "revoke")


def domain(field):
    if field in BLEND or field == "grape_name_alignment":
        return GRAPE
    if field == "producer_id":
        return MAKER
    targets = destination_fields(field)
    if PROCESS in targets or field == "making_amounts":
        return PROCESS
    return next(iter(targets & FIELDS), None)


def scope(category, field, word, country=None):
    field = domain(field)
    if not field or category not in project.DRINKS or (field == GRAPE and category != "wine"):
        raise ValueError("invalid alias field or drink")
    if field == "country_code":
        country = None
    elif country:
        country = labels.country(country)
    form = labels.text(word).casefold()
    if field == GRAPE and all(c.isalpha() or c in " _" for c in form):
        # Only a known legacy key can absorb its accented or spaced spelling.
        simple = "".join(c for c in unicodedata.normalize("NFD", form) if not unicodedata.combining(c))
        legacy = simple.replace(" ", "_")
        if labels.alias_review(legacy):
            form = legacy
    if field == MAKER:
        forms = producer_review.name_forms(form)
        if not forms:
            raise ValueError("missing producer name")
        form = next(iter(forms))
    return category, field, country, form


class Registry:
    """A transaction's directory. Only locally reviewed decisions are stored, once, as events."""

    def __init__(self, db):
        self.db = db
        self.rules = {}
        for seq, raw in db.execute("select seq,detail from event where kind='alias' order by seq"):
            entry = json.loads(raw)
            self.rules[tuple(entry["scope"])] = dict(entry, seq=seq)

        self.fields = {k[1] for k in self.rules}

    @cached_property
    def local_grapes(self):
        index = defaultdict(set)
        for raw, entry in grape_names.index(self.db).items():
            for word in (raw, entry.get("key"), entry.get("official_name")):
                if word:
                    index[labels.fold(word.replace("_", " "))].add(entry.get("key"))
        return index

    @cached_property
    def makers(self):
        result = defaultdict(set)
        for pid, category, country, ko, en, raw in self.db.execute("""
            select distinct p.id,i.category,i.country_code,p.producer_ko,p.producer_en,r.data
            from producer p join item i on i.producer_id=p.id
            left join reference r on r.kind='maker' and r.id=p.id where i.country_code is not null
        """):
            row = json.loads(raw or "{}")
            for word in (ko, en, row.get("name_native"), *(row.get("other_names") or [])):
                for form in producer_review.name_forms(word):
                    result[category, country, form].add(pid)
        return result

    @cached_property
    def roles(self):
        roles = defaultdict(set)
        for pid, category, country, style in self.db.execute("""
            select distinct producer_id, category, country_code, style_key from item
            where producer_id is not null and country_code is not null
        """):
            roles[category, country, pid].add(producer_review.role(dict(category=category, style_key=style)))
        return roles

    @cached_property
    def targets(self):
        result = defaultdict(set)
        for (cat, field, _), keys in labels.catalog_labels().items():
            result[cat, field].update(keys)
        return result

    @cached_property
    def vocab(self):
        return check.Vocab.load()

    def valid(self, key, target):
        cat, field, country, _ = key[:4]
        if not isinstance(target, str) or not target:
            return False
        if field == GRAPE:
            return target in labels.grape_keys()
        if field == MAKER:
            return bool(
                self.db.execute(
                    "select 1 from item where producer_id=? and category=? and country_code=?",
                    (target, cat, country),
                ).fetchone()
            )
        if field == "region_key":
            places = labels.dictionaries()[1][cat]
            return bool(
                country
                and target in places.above
                and target != country.lower()
                and places.inside(target, {country.lower()})
            )
        if field == "country_code":
            return target in labels.country_index().get(target.casefold(), ())
        if field in TAGS:
            try:
                intake._storage_tags(field, [target], self.vocab)
            except ValueError:
                return False
            return True
        return target in self.targets[cat, field]

    def base(self, key):
        cat, field, country, form = key[:4]
        if field in (MAKER, "region_key") and not country:
            return "need_country", set()
        if field == MAKER:
            return "search", {
                pid
                for word in producer_review.name_forms(form)
                for pid in self.makers.get((cat, country, word), ())
            }
        if field == GRAPE:
            blocked = labels.alias_review(form)
            if blocked:
                return "conflict", set(blocked)
            known = labels.grape(form)
            if known in labels.grape_keys():
                return "exact", {known}
            local = self.local_grapes.get(labels.fold(form.replace("_", " ")))
            if local:
                return ("conflict" if None in local else "name_only"), local - {None}
            return "search", set(labels.grape_candidates(form))
        if field == "region_key":
            places = labels.dictionaries()[1][cat]
            if form in places.above:
                return ("exact" if self.valid(key, form) else "conflict"), {form}
            keys = places.path_keys(country.lower(), form)
            if not keys and any(mark in form for mark in (">", "›", ",", "，", "(", ")", "/", ";", " 또는 ")):
                return "conflict", set()
            if country.lower() in keys:
                return "conflict", keys
            return "exact", keys
        if field == "country_code":
            return "exact", set(labels.country_index().get(form, ()))
        if field in TAGS:
            return labels.sensory_match(field, form)
        choices = labels.catalog_labels().get((cat, field, form))
        if choices:
            return "exact", set(choices)
        hints = set(labels.making_hints().get((cat, field, form), ()))
        if hints and not any(self.valid(key, target) for target in hints):
            return "reference_only", hints
        return "search", hints

    def item_key(self, category, field, word, country, region):
        key = scope(category, field, word, country)
        if region and key[1] == GRAPE and (*key, region) in self.rules:
            return (*key, region)
        return key

    def synonym_allowed(self, key, target):
        """A reviewed local synonym can only confirm an unambiguous legacy mapping."""
        cat, field, country, form = key[:4]
        if cat != "wine" or field != GRAPE or not country or not self.valid(key, target):
            return False
        if len(key) == 5 and not self.valid((cat, "region_key", country, ""), key[4]):
            return False
        # An abbreviated name and a more specific cultivar must remain distinct.
        if form.startswith(target + "_") or target.startswith(form + "_"):
            return False
        blocked = labels.alias_review(form)
        local = self.local_grapes.get(labels.fold(form.replace("_", " ")), set())
        return (
            set(blocked) == {target}
            and "also_keys" in blocked[target]
            and bool({"find", "on_labels"} & set(blocked[target]))
            and form not in labels.grape_keys()
            and not (local - {target})
        )

    def lookup(self, key):
        status, choices = self.base(key)
        cat, field, country, form = key[:4]
        if len(choices) > 1 or (
            status == "exact" and choices and not self.valid(key, next(iter(choices)))
        ):
            status = "conflict"
        elif not choices and status in {"search", "exact"}:
            status = "missing"
        rule = self.rules.get(key)
        if country and not rule and field not in (MAKER, "region_key"):
            rule = self.rules.get((cat, field, None, form))
        if rule and rule["mode"] != "revoke":
            mode, target = rule["mode"], rule["target"]
            if mode == "hold":
                status = "hold"
            elif mode == "synonym":
                status = (
                    "reviewed"
                    if tuple(rule["scope"]) == key and self.synonym_allowed(key, target)
                    else "conflict"
                )
            elif (
                status in {"conflict", "name_only", "need_country", "reference_only"}
                or not self.valid(key, target)
                or choices - {target}
            ):
                status = "conflict"
            elif status != "exact":
                status = "reviewed" if mode == "link" else "search"
            if target:
                choices = choices | {target}
        result = dict(scope=key, status=status, candidates=sorted(choices))
        if status in ("exact", "reviewed"):
            result["target"] = next(iter(choices))
        if field == "region_key" and result.get("target"):
            places = labels.dictionaries()[1][cat]
            path = [result["target"]]
            while parent := places.above.get(path[-1]):
                path.append(parent)
            result["path"] = path[::-1]
        if field == MAKER and choices:
            result["roles"] = {pid: sorted(self.roles[cat, country, pid]) for pid in sorted(choices)}
        if field == GRAPE and (group := labels.grape_groups().get(result.get("target", form))):
            result["group"] = group
        if rule:
            result["revision"] = rule["seq"]
        return result

    def for_item(self, item):
        def resolve(field, word):
            if domain(field) not in self.fields:
                return word
            key = self.item_key(
                item["category"], field, word, item.get("country_code"), item.get("region_key")
            )
            cat, field, country, form = key[:4]
            if key not in self.rules and (cat, field, None, form) not in self.rules:
                return word
            match = self.lookup(key)
            if match["status"] in ("hold", "conflict", "need_country"):
                raise ValueError("alias_requires_review " + word)
            return match.get("target", word)

        return resolve


def plan(
    book,
    category,
    field,
    word,
    *,
    country=None,
    region=None,
    mode=None,
    target=None,
    owner="",
    reason="",
):
    key = scope(category, field, word, country)
    if region is not None:
        if key[1] != GRAPE or mode not in (None, "synonym", "hold", "revoke"):
            raise ValueError("region scope is for reviewed grape synonyms")
        key = (*key, labels.region(region, category, key[2]))
    current = book.lookup(key)
    if mode is None:
        if target:
            raise ValueError("specify an alias decision")
        return current
    if mode not in MODES or not owner.strip() or not reason.strip():
        raise ValueError("give the mode, reviewer and basis for this alias")
    if mode == "revoke":
        if key not in book.rules or book.rules[key]["mode"] == "revoke" or target:
            raise ValueError("no such active alias")
    else:
        if current["status"] in ("exact", "need_country") or key[1] == MAKER and mode == "link":
            raise ValueError("protected name or missing scope")
        if mode == "hold":
            if target:
                raise ValueError("a hold has no target")
        else:
            if current.get("target") and current["target"] != target:
                raise ValueError("revoke the existing link before changing the target")
            if key[1] in TAGS and sense.note(word):
                raise ValueError("a qualitative observation cannot become a tag alias")
            if not book.valid(key, target) or any(c in word for c in "%％/+,;，、?") or "://" in word:
                raise ValueError("invalid alias target or compound label")
            status, choices = book.base(key)
            if mode == "synonym":
                if not book.synonym_allowed(key, target):
                    raise ValueError("expected a country-specific grape synonym with one matching key")
            elif status in ("conflict", "name_only", "reference_only") or choices - {target}:
                raise ValueError("ambiguous or reserved name")
    proposal = dict(scope=key, word=labels.text(word), mode=mode, target=target, owner=owner, reason=reason)
    basis = digest(encode([current, proposal]).encode())
    return dict(basis=basis, previous=current, proposed=proposal)


def decide(db, category, field, word, *, expected=None, **options):
    store.check_books(db)
    book = Registry(db)
    preview = plan(book, category, field, word, **options)
    if expected is None:
        return preview
    if not preview.get("basis") or expected != preview["basis"]:
        raise ValueError("alias preview changed")
    proposal = preview["proposed"]
    key = proposal["scope"]
    review.log(db, None, "alias", dict(proposal, basis=expected))
    from tools.catalog.manage.alias_queue import recheck

    return dict(Registry(db).lookup(key), recheck=recheck(db, key))


def audit_items(db, items):
    """Use verified scoped identities for comparisons only. Preserve every original in storage."""
    book = Registry(db)
    words = {k[3] for k, r in book.rules.items() if r["mode"] == "synonym"}
    if not words:
        return items
    result = items.copy()
    for uid, row in items.items():
        grapes = row.get(GRAPE) or []
        shares = row.get("grape_shares") or {}
        if row.get("category") != "wine" or not isinstance(grapes, list) or not isinstance(shares, dict):
            continue
        if not all(isinstance(k, str) for k in grapes):
            continue
        rename = {}
        for raw in words.intersection([*grapes, *shares]):
            key = book.item_key("wine", GRAPE, raw, row.get("country_code"), row.get("region_key"))
            match = book.lookup(key)
            if match["status"] == "reviewed":
                rename[raw] = match["target"]
        if not rename:
            continue
        names = [rename.get(k, k) for k in grapes]
        amounts = {rename.get(k, k): v for k, v in shares.items()}
        # Keep both original spellings visible if an amount would be overwritten.
        if len(amounts) == len(shares):
            result[uid] = dict(row, grape_variety_keys=names, grape_shares=amounts)
    return result
