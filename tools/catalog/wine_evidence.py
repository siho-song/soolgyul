"""Screen short wine observations against a single identified source in memory.

A clean result is eligible for sampling. It does not establish product identity,
completeness of the source, or permission to update a catalog.
"""

import re
import unicodedata
from collections import defaultdict

from tools.catalog.discovery import PACK, SHORT_VINTAGE, VOLUME, YEAR, key
from tools.catalog.research_batch import strength_mismatch
from tools.catalog.review_batch import index_cases, sample_cases
from tools.catalog.wine_readings import flat

PROCESS = "no_process_keys"
PHASES = {
    "aroma_tags": r"코에서|아로마|부케|노즈|(?<![정성방영남지경잔])향(?!신료|후|해|미|상)",
    "palate_tags": r"입(?:안|속|에|으로|천장|가득)|혀(?:에|를|끝)|미각|팔레트|팔렛|머금|(?:mid-)?palate|(?<![끝뒷])맛(?:은|에)",
    "finish_tags": r"피[니뉘][시쉬슈]|여운|끝맛|뒷맛|후미|마무리|잔향|잔미|끝에는",
}
PROCESS_CUE = re.compile(
    r"숙성|발효|양조|침용|효모|도사주|dosage|압착|마세라|여과|바토나|데고르|병입|침출|주정강화|제경|손수확|전통방식|블[렌랜]딩"
)
NON_CLAIM = re.compile(
    r"잠재|숙성력|숙성(?:이|에)?(?:적합|가능|할수|시킬수|시키면|될수록)|보관|향후|"
    r"추후|앞으로|거치면|추천|어울리|하지않|하지못|않은|않았|미사용|사용안|오크[×x]|아니|없(?:이|다|는)|할예정|예정이"
)
CONDITION = re.compile(
    r"\d+(?:[.,]\d+)?(?:[~–—-]\d+(?:[.,]\d+)?)?(?:개월|년|주|일|시간|분|%|리터|도|°c|hl|ml|l)?"
    r"|프렌치|프랑스산|아메리칸|미국산|오크|스테인리스|스테인레스|콘크리트|배럴|바리크|새(?=오크)|뉴(?=오크)|병(?=숙성)|약(?=\d)|최소|최대|이상|이하|이내|미만|초과|일부|나머지|절반|리저브|블렌딩[전후]|추가|각각"
)
SPLIT = re.compile(r"(?<!\d)\.|\.(?!\d)|[!?。;\n]")
CUES = {field: re.compile(pattern) for field, pattern in PHASES.items()}
CUES[PROCESS] = PROCESS_CUE


ENGLISH_PATTERNS = {
    "aroma_tags": r"nose|aromas?|bouquet|olfactory",
    "palate_tags": r"palate|mouth(?:feel)?|attack",
    "finish_tags": r"finish(?:es)?|finale?|aftertaste",
    PROCESS: r"age(?:d|ing)|aging|matur(?:ed|ation)|ferment(?:ed|ation)|macerat(?:ed|ion)|vinification|vinified|blend(?:ed|ing)|bottl(?:ed|ing)",
}
ENGLISH_CUES = {
    field: re.compile(r"\b(?:" + pattern + r")\b", re.IGNORECASE)
    for field, pattern in ENGLISH_PATTERNS.items()
}
ENGLISH_CONTEXT = re.compile(
    r"\b(?:no|not|without|never|potential|will|could|can|should|may|would|recommend\w*)\b",
    re.IGNORECASE,
)
ENGLISH_CONDITION = re.compile(
    r"\b(?:months?|years?|days?|weeks?|hours?|minimum|maximum|at least|at most|up to|"
    r"approx(?:imately)?|about|new|used|seasoned|french|american|oak|barrels?|casks?|"
    r"vats?|tanks?|steel|concrete|stainless|bottles?|lees|partly|partially|only|rest)\b",
    re.IGNORECASE,
)


def _has_cue(field, text):
    return CUES[field].search(flat(text)) or ENGLISH_CUES[field].search(text)


_LABELS = re.compile(
    r"(?im)^\s*(?:(?P<aroma_tags>nose|aromas?|코향|향)|"
    r"(?P<palate_tags>palate|taste|flavou?r|입안|맛)|"
    r"(?P<other>finish|aftertaste|여운|style|스타일))\s*[:：]"
)


def _outside_section(note, field, spans):
    # A finish can be stated within the palate, so do not force it to have its own heading.
    if field not in ("aroma_tags", "palate_tags") or not spans:
        return False
    labels = list(_LABELS.finditer(note))
    if not any(m.lastgroup == field for m in labels):
        return False
    sections = [
        flat(note[m.end() : labels[i + 1].start() if i + 1 < len(labels) else None])
        for i, m in enumerate(labels)
        if m.lastgroup == field
    ]
    return any(
        span in flat(note) and not any(span in section for section in sections)
        for span in spans
    )


def inspect_note(note, field, expressions):
    """Check contiguous spans and the surrounding sentence, including omissions."""
    if not isinstance(expressions, list) or any(
        not isinstance(e, str) or not flat(e) for e in expressions
    ):
        raise ValueError("Expected a list of short nonempty expressions")
    parts = SPLIT.split(unicodedata.normalize("NFKC", note))
    if field not in CUES:
        raise ValueError("Unsupported wine field")
    spans = [flat(e) for e in expressions]
    cue = CUES[field]
    eligible = [s for s in parts if _has_cue(field, s)]
    issues = set()
    if _outside_section(note, field, spans):
        issues.add("outside_section")
    if len(set(spans)) != len(spans):
        issues.add("duplicate")
    if any(len(s) > (90 if field == PROCESS else 25) or len(s) < 2 for s in spans):
        issues.add("span_length")
    if any(not any(span in flat(s) for s in eligible) for span in spans):
        issues.add("unsupported")
    # These terms can describe a wine generally. Request a reading, never
    # turn them into positive phase anchors for matching a proposed span.
    if field == "finish_tags" and re.search(
        r"\b(?:persistence|length)\b", note, re.IGNORECASE
    ):
        issues.add("unclear_section")
    for original in eligible:
        sentence = flat(original)
        phrases = [e for e in expressions if flat(e) in sentence]
        selected = [flat(e) for e in phrases]
        if not selected:
            issues.add("missing_cue")
            continue
        if field == "aroma_tags" and re.search(
            r"\baromas?\s+(?:and|&)\s+flavou?rs?\b", original, re.IGNORECASE
        ):
            issues.add("mixed_section")
        if field == "finish_tags" and re.search(
            r"\b(?:delightful|pleasant|lovely|enjoyable)\s+(?:finish|aftertaste|finale)\b",
            original,
            re.IGNORECASE,
        ):
            issues.add("unspecific")
        if NON_CLAIM.search(sentence) or ENGLISH_CONTEXT.search(original):
            issues.add("context")
        if YEAR.search(sentence):
            issues.add("year")
        if field == PROCESS:
            if any(not _has_cue(field, e) for e in phrases):
                issues.add("stage")
            for pattern, issue in ((CONDITION, "condition"), (cue, "stage")):
                if pattern.findall(sentence) != [
                    x for span in selected for x in pattern.findall(span)
                ]:
                    issues.add(issue)
            for pattern, issue in (
                (ENGLISH_CONDITION, "condition"),
                (ENGLISH_CUES[field], "stage"),
            ):
                if pattern.findall(original.lower()) != pattern.findall(
                    " ".join(phrases).lower()
                ):
                    issues.add(issue)
        elif any(_has_cue(k, original) for k in CUES if k != field):
            issues.add("mixed_section")
        else:
            if any(re.search(r"\d", s) for s in selected):
                issues.add("numeric")
            if field == "palate_tags":
                for descriptor in ("산도", "산미", "타닌", "탄닌", "질감", "바디"):
                    if descriptor in sentence and not any(
                        descriptor in v for v in selected
                    ):
                        issues.add("partial_list")
            # A substring match cannot establish that a list was read to the end.
            if any(
                not any(span in item or item in span for span in selected)
                for item in re.split("[,，、·]", sentence)
                if item
            ):
                issues.add("partial_list")
            if (
                field == "palate_tags"
                and not ENGLISH_CUES[field].search(original)
                and not re.search(r"입|혀|미각|팔레트|팔렛|머금|palate", sentence)
            ):
                issues.add("unclear_section")
    return sorted(issues)


def shared_notes(listings):
    """Find reused descriptions even outside the current gap queue."""
    owners = defaultdict(set)
    for ref, note in listings:
        if isinstance(note, str) and flat(note):
            owners[flat(note)].add(ref)
    return {ref for refs in owners.values() if len(refs) > 1 for ref in refs}


def shared_process_sentences(listings):
    """Find repeated process sentences within one producer, for scope review only.

    Use one reference per product, not one per translation. Keep the text in
    memory so the reader can check the subject alongside adjacent sentences.
    """
    owners = defaultdict(dict)
    for ref, text in listings:
        if not isinstance(text, str):
            continue
        for sentence in SPLIT.split(text):
            if _has_cue(PROCESS, sentence):
                owners[flat(sentence)][ref] = sentence.strip()
    shared = defaultdict(list)
    for group in owners.values():
        if len(group) > 1:
            for ref, sentence in group.items():
                shared[ref].append(sentence)
    return dict(shared)


def _source_conflict(task, source):
    if (
        source.get("identity_checked") is not True
        or task.get("prior_conflicts")
        or source.get("conflicts")
        or any(source[k] != task[k] for k in ("scope", "parent", "year"))
        or (
            task["scope"] == "vintage"
            and not (
                task["parent"]
                and type(task["year"]) is int
                and YEAR.fullmatch(str(task["year"]))
            )
        )
        or (
            task["scope"] == "published"
            and (task["parent"] is not None or task["year"] is not None)
        )
        or task["scope"] not in ("published", "vintage")
    ):
        return "identity"
    if strength_mismatch(task, {"evidence": [source]}):
        return "strength"
    return None


def reading_routes(tasks, sources):
    """Route fields before sending text to a reader. Never close a queue item.

    A named importer listing can be reviewed separately from its bottling.
    The caller must still check the product and the domestic listing itself.
    """
    expected, evidence = index_cases(tasks), index_cases(sources)
    if expected.keys() != evidence.keys():
        raise ValueError("Incomplete source coverage")
    routes = {}
    seen = set()
    for n, t in expected.items():
        src = evidence[n]
        pair = t["id"], t["ref"]
        if (
            not all(pair)
            or pair != (src["id"], src["ref"])
            or pair in seen
            or t.get("category") != "wine"
            or not t["fields"]
            or len(t["fields"]) != len(set(t["fields"]))
        ):
            raise ValueError("Invalid or repeated wine assignment")
        seen.add(pair)
        conflict = _source_conflict(t, src)
        for field in t["fields"]:
            if field == "korea_sale_seen":
                route = (
                    "listing_review"
                    if conflict != "identity"
                    and t["scope"] == "published"
                    and src.get("domestic_listing") is True
                    else "identity"
                )
            elif field in CUES:
                route = conflict or "read"
            else:
                raise ValueError("Unsupported wine field")
            routes[n, field] = route
    return routes


def screen_batch(tasks, sources, proposals, *, shared=()):
    """Keep the case, evidence reference, field and release bound together.

    Source rows come from the collector, not the proposal. A collector supplies
    identity_checked only after matching the actual title and release.
    """
    expected, evidence, responses = map(index_cases, (tasks, sources, proposals))
    if expected.keys() != evidence.keys() or expected.keys() != responses.keys():
        raise ValueError("Incomplete case coverage")
    if len({t["id"] for t in expected.values()}) != len(expected):
        raise ValueError("Repeated target")
    reused = set(shared) | shared_notes(
        (r["ref"], r["note"]) for r in evidence.values()
    )
    result = {}
    by_expression = defaultdict(set)
    for n, t in expected.items():
        src, row = evidence[n], responses[n]
        if (
            not t["id"]
            or not t["ref"]
            or any(r[k] != t[k] for r in [src, row] for k in ("id", "ref"))
        ):
            raise ValueError("Wrong product or evidence")
        fields = row["answers"]
        if not isinstance(fields, dict) or not fields:
            raise ValueError("Missing answers")
        if fields.keys() != set(t["fields"]) or len(fields) != len(t["fields"]):
            raise ValueError("Invalid field coverage")
        if not isinstance(src["note"], str) or not flat(src["note"]):
            raise ValueError("Missing source text")
        blocked = _source_conflict(t, src)
        for field, values in fields.items():
            issues = inspect_note(src["note"], field, values)
            if blocked:
                issues.append("identity")
            if t["ref"] in reused:
                issues.append("shared_note")
            for value in values:
                by_expression[field, flat(value)].add(n)
            result[n, field] = issues
    for (field, expr), cases in by_expression.items():
        if len(cases) > 1 and len(expr) >= 10:
            for n in cases:
                result[n, field].append("repeated_span")
    return {k: sorted(set(v)) for k, v in result.items()}


# A dedicated ageing field is required. Never feed a combined product description
# or a fermentation field to these rules. Preserve the entire unit for review.
VESSELS = {
    "oak_wood": r"오크|\boak\b",
    "wooden_cask": r"오크(?:통|배럴|바리크)|나무통|목재(?:통|배럴)|\b(?:oak|wooden) (?:barrels?|barriques?|casks?)\b",
    "european_oak": r"(?:프렌치|프랑스(?:산)?|유럽산?)(?:새|뉴)?오크|\bfrench (?:new )?oak\b",
    "american_oak": r"(?:아메리칸|미국(?:산)?)(?:새|뉴)?오크|\bamerican (?:new )?oak\b",
    "new_oak_cask": r"(?:새|뉴)(?:프렌치|프랑스(?:산)?|아메리칸|미국(?:산)?)?오크|\bnew (?:(?:french|american) )?oak\b",
    "stainless_steel_vessel": r"스테인(?:리|레)스(?:스틸|배럴|탱크)|\bstainless steel\b",
    "concrete_vessel": r"콘크리트|\bconcrete\b",
    "bottle_ageing": r"병(?:입후|입|에서|내)?(?:추가)?(?:\d+개월간?)?숙성|\bin (?:the )?bottles?\b",
}
OTHER_STAGE = re.compile(
    r"발효|양조|압착|침용|향|칩|대체|풍미|비사용|미사용|제외|하지|아닌|후보|가능|전용|빈티지|없|불사용|미실시|[×✕]|(?:^|[^a-z])x(?![a-z])|"
    r"(?<![\d.])0(?:[.]0+)?%|\b(?:no|not|without|ferment\w*|potential|chips?|aromas?|flavou?rs?)\b"
)


def ageing_keys(ageing):
    """Partial key candidates only, never infer an unlisted material or duration."""
    text = unicodedata.normalize("NFKC", ageing or "").lower()
    dense = flat(text)
    if (
        not dense
        or YEAR.search(dense)
        or NON_CLAIM.search(dense)
        or OTHER_STAGE.search(text)
        or OTHER_STAGE.search(dense)
    ):
        return []
    return sorted(
        k
        for k, pattern in VESSELS.items()
        if re.search(pattern, dense) or re.search(pattern, text)
    )


_MONTH_SPAN = re.compile(
    r"(?<![\d.,])([1-9]\d*)(?:\s*(?:[-~–—]|to)\s*([1-9]\d*))?\s*(?:months?\b|개월)",
    re.IGNORECASE,
)
_AGEING = re.compile(
    r"\b(?:age[ds]|age?ing|mature[ds]|maturation)\b|숙성", re.IGNORECASE
)


def missing_ageing_months(passages, proposal):
    """Flag unrepresented numeric month spans for rereading, never infer a stage.

    Pass the product's process and summary sections separately. A range is
    distinct from either endpoint. A match says nothing about the vessel,
    vintage, portion or whether a duration is a recommendation.
    """

    def spans(text):
        return {(int(a), int(b or a)) for a, b in _MONTH_SPAN.findall(text)}

    mentioned = set()
    for passage in passages:
        for clause in SPLIT.split(passage):
            if _AGEING.search(clause):
                mentioned.update(spans(clause))
    return sorted(mentioned - spans(proposal))


def ageing_conflicts(claims):
    """Compare exact months for the same release, stage, vessel and portion.

    Callers split the source sections and identify the scope first. A range,
    approximation or an unspecified portion must be read before comparison.
    """
    months = defaultdict(set)
    for claim in claims:
        key = tuple(
            claim.get(k) for k in ("id", "release", "stage", "vessel", "portion")
        )
        if any(not isinstance(v, str) or not v.strip() for v in key):
            continue
        value = claim["months"]
        if claim.get("exact") is True and type(value) is int and value > 0:
            months[key].add(value)
    return {k: sorted(v) for k, v in months.items() if len(v) > 1}


def review_signals(field, value, *, risks=(), conflicts=()):
    """Triage old proposals without the passage. Never a substitute for a check."""
    issues = set(risks) | set(conflicts)
    if not value:
        return sorted(issues)
    if field == PROCESS:
        if NON_CLAIM.search(flat(value)):
            issues.add("context")
        if len(re.findall(r"\d+개월", flat(value))) > 1:
            issues.add("multiple_durations")
    else:
        # Generic impressions may lack the actual sensory quality.
        if not re.search(r"[,，、/]", value) and re.search(
            r"밸런스|균형감|긴장감|즐거운|훌륭한|인상적인|기분좋은", flat(value)
        ):
            issues.add("unspecific")
    return sorted(issues)


def review_plan(tasks, proposals, flags, *, seed, percent=10):
    """Plan re-reading at field granularity, sampling blank and positive answers separately.

    The caller sends the original passage and requested fields, without proposals.
    Identity failures wait for new evidence. Only verified source conflicts merit
    escalation. A sampled answer alone never makes the other answers confirmed.
    """
    expected, responses = index_cases(tasks), index_cases(proposals)
    universe = {(n, f) for n, t in expected.items() for f in t["fields"]}
    if universe != flags.keys() or expected.keys() != responses.keys():
        raise ValueError("Incomplete review plan")
    routes = {}
    strata = {"blank": set(), "proposed": set()}
    for n, t in expected.items():
        r = responses[n]
        if (t["id"], t["ref"]) != (r["id"], r["ref"]) or set(t["fields"]) != r[
            "answers"
        ].keys():
            raise ValueError("Inconsistent review target")
        for field, values in r["answers"].items():
            issues = flags[n, field]
            if {"identity", "shared_note"} & set(issues):
                route = "evidence"
            elif issues:
                route = "reread"
            else:
                route = "proposed" if values else "blank"
                strata[route].add(n)
            routes[n, field] = route
    for group, cases in strata.items():
        selected = sample_cases(
            [expected[n] for n in cases], percent=percent, seed=f"{seed}:{group}"
        )
        for (n, field), route in routes.items():
            if n in selected and route == group:
                routes[n, field] = "sample"
    return routes


# A single, literal two-stage statement. The duration may precede the vessel.
_MONTHS = r"[1-9]\d?개월(?:간)?"
_OAK = r"(?:\d{3,4}리터들이)?(?:프랑스산|프렌치|미국산|아메리칸)?(?:대용량)?오크(?:통|배럴|바리크통)?(?:에서)?"
_BOTTLE = r"병(?:안에서|에서|입후)"
_OAK_THEN_BOTTLE = re.compile(
    rf"(?:(?:스테인리스(?:스틸)?탱크에서)?발효후)?"
    rf"(?:{_OAK}{_MONTHS}|{_MONTHS}{_OAK})(?:숙성)?,"
    rf"(?:{_BOTTLE}{_MONTHS}|{_MONTHS}{_BOTTLE})(?:더|추가)?숙성(?:해출시)?"
)


def detail_signals(
    field, value, signals, *, target, listing, match, profile, note, shared
):
    """Refine warnings only with a unique, freshly matched detail and its text.

    Callers supply the original profile and the full set of repeated detail refs.
    Keep all other flags and never infer that a proposal has been verified.
    """
    issues = set(signals)
    ref = listing.get("ref")
    iid = target.get("id")
    if (
        not value
        or not note
        or not flat(note)
        or not ref
        or not iid
        or shared is None
        or ref in shared
        or match.get("route") != "existing"
        or match.get("issues") != []
        or match.get("target_id") != iid
        or match.get("refs") != [ref]
        or profile.get("id") != iid
        or profile.get("ref") != ref
        or listing.get("issues") != []
        or target.get("prior_conflicts")
        or not target.get("country")
        or target["country"] != listing.get("country")
        or profile.get("country") != target["country"]
        or profile.get("region_match") is not True
        or profile.get("grapes_match") is not True
        or set(profile.get("flags", ())) - {"producer"}
        or target.get("scope") != "published"
        or target.get("parent", False) is not None
        or target.get("year", False) is not None
        or listing.get("vintage_year", False) is not None
        or match.get("vintage_year", False) is not None
        or YEAR.search(note)
        or YEAR.search(listing.get("listed_name") or "")
        or (listing.get("abv") is not None and target.get("abv") != listing["abv"])
        or not key(target.get("name"))
        or key(target["name"]) != key(listing.get("listed_name"))
        or (issues - {"producer", "multiple_durations"})
    ):
        return sorted(issues)

    maker = key(target.get("producer"))
    if maker and maker == key(listing.get("producer_en")):
        issues.discard("producer")

    if field == PROCESS and _OAK_THEN_BOTTLE.fullmatch(flat(value)):
        sentences = [flat(s) for s in SPLIT.split(note) if "개월" in flat(s)]
        if (
            len(sentences) == 1
            and re.search(r"(?<![\d.,])" + re.escape(flat(value)), sentences[0])
            and len(re.findall(r"\d+개월", sentences[0])) == 2
            and not NON_CLAIM.search(sentences[0])
            and not re.search(
                r"[~–—%-]|최소|최대|약(?=\d)|일부|각각|이상|이하|미만|초과|\d+년|\d개월(?:에서|부터)|절반|나머지|혼합|품종별",
                sentences[0],
            )
        ):
            issues.discard("multiple_durations")
    return sorted(issues)


def producer_checks(rows):
    """Ask once per unresolved product and evidence, retaining every field.

    An answer can resolve the producer check only. Rows with no evidence link
    or additional signals still require their own review.
    """
    grouped = defaultdict(set)
    individual = set()
    seen = set()
    for row in rows:
        n, iid, ref, field = (row[k] for k in ("case", "id", "ref", "field"))
        if not iid or not field or (n, field) in seen:
            raise ValueError("Invalid or repeated review field")
        seen.add((n, field))
        if not row["signals"]:
            continue
        if ref and set(row["signals"]) == {"producer"}:
            grouped[n, iid, ref].add(field)
        else:
            individual.add((n, field))
    return dict(grouped), individual


def needs_identity_recheck(target, match):
    """Flag a proposed wine link that lacks a unique matching parent and release.

    A false result does not resolve other risks (region, ABV, producer, etc.).
    """
    iid, ref = target.get("id"), target.get("ref")
    parent, year = target.get("parent"), target.get("year")
    if target.get("scope") == "vintage":
        if not parent or type(year) is not int or not YEAR.fullmatch(str(year)):
            return True
    elif target.get("scope") != "published" or parent is not None or year is not None:
        return True
    return bool(
        not iid
        or not ref
        or target.get("category") != "wine"
        or match.get("category") != "wine"
        or match.get("catalog_ids") != [parent or iid]
        or match.get("vintage_year", False) != year
        or ref not in (match.get("refs") or [])
        or ref in (match.get("unavailable_refs") or [])
        or match.get("target_id") not in (None, iid)
        or match.get("route") not in ("existing", "review")
    )


def strength_wait(
    target,
    listing,
    match,
    *,
    product_refs,
    bottling_checked,
    other_checks,
    new_evidence,
):
    """Defer only a sole, exact ABV mismatch on one undated wine detail.

    This is an evidence request, never permission to link a bottle. The caller
    checks that the number refers to this bottling and supplies all other risks.
    """
    iid, ref = target.get("id"), listing.get("ref")
    current, observed = target.get("abv"), listing.get("abv")
    if (
        bottling_checked is not True
        or new_evidence is not False
        or other_checks not in ([], ())
        or needs_identity_recheck(target, match)
        or not ref
        or target.get("ref") != ref
        or product_refs != {ref}
        or listing.get("category") != "wine"
        or target.get("scope") != "published"
        or target.get("parent", False) is not None
        or target.get("year", False) is not None
        or target.get("prior_conflicts")
        or target.get("new_evidence")
        or listing.get("vintage_year", False) is not None
        or match.get("route") != "review"
        or match.get("issues") != ["abv"]
        or match.get("refs") != [ref]
        or match.get("related") != []
        or match.get("unavailable_refs")
        or match.get("target_id") is not None
        or match.get("parent_id") is not None
        or match.get("previous_result")
        or match.get("change") not in ("new", "unchanged")
        or listing.get("issues") != []
        or listing.get("strength_role", "bottling") != "bottling"
        or any(
            row.get(k) is not None
            for row in (target, listing)
            for k in (
                "abv_min_percent",
                "abv_max_percent",
                "market",
                "release",
                "lot",
                "volume_ml",
            )
        )
        or listing.get("flags")
        or not target.get("country")
        or target["country"] != listing.get("country")
        or not all(
            type(x) in (int, float) and 0 < x <= 100 for x in (current, observed)
        )
        or current == observed
    ):
        return None
    name, maker = target.get("name"), target.get("producer")
    names = (name, listing.get("name_en"), listing.get("listed_name"))
    if any(
        not s or any(p.search(s) for p in (YEAR, SHORT_VINTAGE, VOLUME, PACK))
        for s in names
    ):
        return None
    if not key(name) or not key(maker) or key(name) == key(maker):
        return None
    if key(maker) != key(listing.get("producer_en")) or any(
        key(name) != key(listing.get(k)) for k in ("name_en", "listed_name")
    ):
        return None
    return {
        "id": iid,
        "ref": ref,
        "catalog_abv": current,
        "observed_abv": observed,
        "reason_key": "source_conflict",
        "reason": f"등록 도수 {current}%와 해당 상품의 병입 도수 {observed}%가 다르고 동일 출시분을 입증할 자료가 없다.",
        "next_evidence": f"등록 도수 {current}%가 표기된 뒷라벨과 공식 {observed}% 사양의 출시 연도·유통 시장·로트를 대조할 자료",
    }
