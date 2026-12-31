"""Recompute the alias review list from current rows, archived labels and open findings."""

import json
from collections import Counter, defaultdict
from functools import lru_cache

from tools.catalog import discovery, observations
from tools.catalog.manage import aliases, sensory_history, store
from tools.catalog.normalization import labels, measurements
from tools.catalog.sensory import expressions as sense
from tools.catalog.support import canonical_json as encode


def tokens(field, row, *, finding=False):
    """Only read named fields. A process description or tasting paragraph is not a synonym."""
    key = aliases.domain(field)
    if not key:
        return
    value = row.get("value")
    if key in aliases.TAGS:
        if sense.section(row.get("section", key)) != key or not sense.attributable(row, row.get("id")):
            return
        for observed in row.get("observations") or ():
            if (
                sense.attributable(observed, row.get("id"))
                and sense.section(observed.get("section")) == key
                and isinstance(observed.get("expression"), str)
            ):
                yield observed["expression"]
        if row.get("observations") and not row.get("expression"):
            return
    if key == aliases.GRAPE:
        grapes = row.get(aliases.GRAPE, value if field != "grape_shares" else None)
        if grapes:
            for word in observations.words(grapes):
                yield measurements.grape_part(word)[0]
        amounts = row.get("grape_shares", value if field == "grape_shares" else None)
        if isinstance(amounts, dict):
            yield from amounts
        return
    if key in aliases.TAGS and row.get("expression"):
        if sense.section(row.get("section")) == key:
            yield row["expression"]
        return
    if value is None:
        value = row.get(field, row.get(key))
    if key == aliases.MAKER and isinstance(value, dict):
        yield from (value[k] for k in ("ko", "en", "native") if value.get(k))
    elif field == "making_amounts" and isinstance(value, dict):
        yield from value
    elif key == aliases.PROCESS and isinstance(value, dict):
        for name in (*observations.PROCESS_PARTS, "cask_type", "cask_types"):
            part = value.get(name)
            if isinstance(part, list):
                yield from (word for word in part if isinstance(word, str))
            elif isinstance(part, str):
                yield part
    elif isinstance(value, dict) and key == "region_key" and value.get(key):
        yield value[key]
    elif isinstance(value, list):
        yield from (v for v in value if isinstance(v, str))
    elif isinstance(value, str):
        if key in aliases.TAGS:
            yield from observations.sensory_words(value)
        elif field in (aliases.PROCESS, "ingredient_keys") or (finding and key in aliases.TERMS):
            yield from observations.words(value)
        elif key in {
            "country_code",
            "region_key",
            "style_key",
            aliases.MAKER,
            aliases.PROCESS,
            "ingredient_keys",
        }:
            yield value


def recheck(db, key):
    """Replay only open inputs. Never release holds, write products or enqueue a delivery."""
    from tools.catalog.manage import changes

    category, field, country, form = key[:4]
    results = defaultdict(list)
    for fid, raw, status, code, region in db.execute(
        """
        select f.id,f.reading,f.status,i.country_code,i.region_key from finding f join item i on i.id=f.item
        where f.status in ('review','held') and i.category=? order by f.id
    """,
        (category,),
    ):
        if len(key) == 5 and key[4] != region:
            continue
        data = json.loads(raw)
        if aliases.domain(data["field"]) != field or (country and country != code):
            continue
        try:
            if not any(
                aliases.scope(category, field, word, country)[-1] == form
                for word in tokens(data["field"], data, finding=True)
            ):
                continue
        except (ValueError, TypeError):
            continue
        if status == "held":
            results["held"].append(fid)
            continue
        try:
            plan = changes.preview(db, [fid])
        except (TypeError, ValueError, KeyError):
            results["review"].append(fid)
        else:
            results["review" if plan["pending_findings"] and not plan["patch"] else "preview"].append(fid)
    return dict(results)


def inventory(book):
    """Count ambiguous built-in entries too, even before an observation needs them."""
    results = {}

    def count(domain, groups):
        groups = list(groups)
        results[domain] = dict(forms=len(groups), conflicts=sum(len(v) > 1 for v in groups))

    grapes, places = labels.dictionaries()
    count(aliases.GRAPE, grapes.values())
    count("region_key", (v for p in places.values() for v in p.by_name.values()))
    count("country_code", labels.country_index().values())
    count(aliases.MAKER, book.makers.values())
    for field in sorted(aliases.TERMS):
        count(field, (keys for (_, f, _), keys in labels.catalog_labels().items() if f == field))
    for field in sorted(aliases.TAGS):
        count(
            field,
            (keys for (phase, _), keys in labels.sensory_labels().items() if phase + "_tags" == field),
        )
    conversions = labels.sensory_conversions()
    count("sensory_conversion", conversions.values())
    count("making_hint", labels.making_hints().values())
    return results


def stored_names(db, add, groups):
    # Catalog observations carry a field, a drink and sometimes a country. Product
    # names stay in their own directory and can never become producer aliases.
    products = {}
    titles = defaultdict(set)
    title_aliases = {}
    supplements = {aliases.GRAPE: "grape_shares", aliases.PROCESS: "making_amounts"}
    stored = [aliases.GRAPE, "ingredient_keys", aliases.PROCESS, *sorted(aliases.TAGS)]
    for row in db.execute("""select i.id,i.category,i.country_code,i.name_ko,i.name_en,i.other_names,
      i.publish_status,i.region_key,i.style_key,i.grape_variety_keys,i.grape_shares,i.making_amounts,
      i.ingredient_keys,i.production_process_keys,
      t.aroma_tags,t.palate_tags,t.finish_tags from item i left join tasting t on t.id=i.id"""):
        uid, cat, code = row["id"], row["category"], row["country_code"]
        products[uid] = (cat, code, row["region_key"])
        for field in ("style_key", "region_key", "country_code"):
            value = row[field]
            if value and not (field == "region_key" and value == (code or "").lower()):
                add(cat, code, field, value, "product", uid)
        for field in stored:
            words = json.loads(row[field] or "[]")
            measurements_key = supplements.get(field)
            if measurements_key:
                words.extend(k for k in json.loads(row[measurements_key] or "{}") if k not in words)
            for word in words:
                add(cat, code, field, word, "product", uid, region=row["region_key"])
        if row["publish_status"] == "published":
            for word in (row["name_ko"], row["name_en"]):
                if word:
                    titles[cat, code, discovery.key(word)].add(uid)
            for word in json.loads(row["other_names"] or "[]"):
                key = cat, code, discovery.key(word)
                titles[key].add(uid)
                title_aliases.setdefault(key, word)

    for cat, code, form in sorted(title_aliases, key=encode):
        ids = titles[cat, code, form]
        if len(ids) > 1:
            key = cat, "other_names", code, form
            groups[key] = dict(
                scope=key,
                status="conflict",
                word=title_aliases[cat, code, form],
                candidates=sorted(ids),
                sources={"directory": 1},
                items=ids,
                records=[],
                findings=set(),
                hints=set(),
            )

    return products, len(title_aliases)


def archived_words(field, data):
    """Past survey answers also used nested fields. Only inspect explicit labels, never promote them."""
    facts = data.get("findings")
    if not isinstance(facts, dict):
        return
    key = aliases.domain(field)
    if key not in aliases.TAGS | aliases.TERMS | {aliases.MAKER, "region_key", "country_code"}:
        return
    for name, value in facts.items():
        if name == "observations" and key in aliases.TAGS:
            yield from tokens(field, {"observations": value})
        elif key == aliases.PROCESS and name in (
            *observations.PROCESS_PARTS,
            "initial_cask",
            "finishing_cask",
        ):
            yield from tokens(field, {"value": value})
        elif name != "producer_id" and aliases.domain(name) == key:
            yield from tokens(name, {"value": value})


def sensory_coverage(db, products, add):
    """Count each spelling once per product and section, retaining every reference for review."""
    seen = set()
    forms = defaultdict(set)
    categories, sections, roles = defaultdict(Counter), defaultdict(Counter), Counter()
    for uid, field, word, rid, _, _ in sensory_history.records(db):
        cat, code, region = products[uid]
        match = add(cat, code, field, word, "record", uid, rid, None, region)
        form = word.casefold()
        row = uid, field, form
        if row in seen:
            continue
        seen.add(row)
        matched = sensory_history.interpretation(match) if match else dict(status="invalid")
        roles[sense.meaning(word, matched.get("key"))["role"]] += 1
        status = matched["status"]
        categories[cat][status] += 1
        sections[field][status] += 1
        forms[form].add(status)
    return dict(
        observations=len(seen),
        distinct_forms=len(forms),
        forms_by_status=Counter(next(iter(v)) if len(v) == 1 else "mixed" for v in forms.values()),
        by_category=categories,
        by_field=sections,
        by_role=roles,
    )


def past_names(db, products, add, skipped):
    for source, query in (
        ("finding", "select item,field,id,reading from finding where status in ('review','held')"),
        (
            "record",
            """select item,field,id,payload from record
           where kind in ('history','individual','extraction','observation','expression')
           and field is not null order by id""",
        ),
    ):
        for uid, field, ref, raw in db.execute(query):
            if uid not in products or not aliases.domain(field) or field == "producer_id":
                continue
            cat, code, region = products[uid]
            data = json.loads(raw)
            if source == "record" and field in aliases.TAGS:
                if not sense.attributable(data, uid):
                    continue
                if data.get("expression") or data.get("observations") or "catalog_identity" in data:
                    data.pop("value", None)
                # Expression records have already been indexed above. Keep other named fields.
                data.pop("expression", None)
                data.pop("observations", None)
                if isinstance(data.get("findings"), dict):
                    data["findings"].pop("observations", None)
            try:
                direct = set(tokens(field, data, finding=source == "finding"))
                words = direct if source == "finding" else direct | set(archived_words(field, data))
            except (ValueError, TypeError):
                skipped[source] += 1
                continue
            for word in sorted(words, key=str):
                origin = source if word in direct else "nested"
                add(cat, code, field, word, origin, uid, ref, data.get("candidate_keys"), region)


def scan(db, out=None):
    store.check_books(db)
    book = aliases.Registry(db)
    lookup = lru_cache(maxsize=65536)(book.lookup)
    groups = {}
    totals = Counter()
    skipped = Counter()
    spellings = defaultdict(set)
    by_source = defaultdict(Counter)

    def add(cat, code, field, word, source, uid=None, ref=None, candidates=(), region=None):
        if not isinstance(word, str) or not word.strip() or "://" in word:
            skipped[source] += 1
            return
        try:
            key = book.item_key(cat, field, word, code, region)
        except ValueError:
            skipped[source] += 1
            return
        result = lookup(key)
        if key[1] in aliases.TAGS and result["status"] == "reference_only" and source == "product":
            # A suggested fold never legitimizes a retired key already stored on a bottle.
            result = dict(result, status="stored_key")
        if (
            source == "product"
            and field == aliases.GRAPE
            and result["status"] == "exact"
            and labels.stored_grape_needs_review(word)
        ):
            result = dict(result, status="stored_key")
            result.pop("target")
        status = result["status"]
        totals[status] += 1
        by_source[source][status] += 1
        if key[1] in aliases.TAGS and source != "product" and sense.note(word):
            return result
        if status == "exact":
            if word != result["target"]:
                spellings[key[1]].add(key)
            return result
        if status == "search" and key[1] == aliases.MAKER and source == "directory":
            return
        group = groups.setdefault(
            key,
            dict(
                **result, word=word, sources=Counter(), items=set(), records=[], findings=set(), hints=set()
            ),
        )
        group["sources"][source] += 1
        if uid:
            group["items"].add(uid)
        if source == "finding":
            group["findings"].add(ref)
        elif source in ("record", "nested") and len(group["records"]) < 5:
            group["records"].append(ref)
        if isinstance(candidates, list):
            group["hints"].update(v for v in candidates if isinstance(v, str))
        return result

    products, title_count = stored_names(db, add, groups)
    for (cat, code, form), ids in book.makers.items():
        if len(ids) > 1:
            add(cat, code, aliases.MAKER, form, "directory")
    for form, keys in labels.dictionaries()[0].items():
        if len(keys) > 1:
            add("wine", None, aliases.GRAPE, form, "dictionary")
    for (phase, word), choices in labels.sensory_labels().items():
        if len(choices) > 1:
            field = phase + "_tags"
            key = None, field, None, word
            groups[key] = dict(
                scope=key,
                status="conflict",
                word=word,
                candidates=sorted(choices),
                sources={"dictionary": 1},
                items=set(),
                records=[],
                findings=set(),
                hints=set(),
            )
    for key, entry in book.rules.items():
        if entry["mode"] != "revoke":
            cat, field, code, _ = key[:4]
            add(cat, code, field, entry["word"], "decision", region=key[4] if len(key) == 5 else None)

    sensory = sensory_coverage(db, products, add)
    past_names(db, products, add, skipped)
    rows = []
    for group in groups.values():
        for field in ("items", "findings", "hints"):
            group[field] = sorted(group[field])
        rows.append(group)
    rows.sort(key=lambda g: (not g["findings"], -len(g["items"]), encode(g["scope"])))
    if out:
        with out.open("x", encoding="utf-8") as file:
            for row in rows:
                file.write(encode(row) + "\n")
    return dict(
        products=len(products),
        directory=inventory(book),
        sensory=sensory,
        title_aliases=title_count,
        reused={f: len(words) for f, words in spellings.items()},
        occurrences=totals,
        by_source=dict(by_source),
        skipped=skipped,
        groups=Counter(r["status"] for r in rows),
        fields=Counter(r["scope"][1] for r in rows),
    )
