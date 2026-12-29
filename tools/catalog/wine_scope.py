"""Find alternate titles for a particular vintage. Similarity only selects work."""

import html
import re
from collections import defaultdict

from tools.catalog.discovery import VOLUME, YEAR
from tools.label_bench.match.fold import fold


def importer_sheet(markup, item_number):
    """Read a single bilingual detail, keeping tasting and description separate.

    This layout has related wines on the same page. Only use the current
    product's heading, information table and first description cell.
    """

    def text(raw):
        return " ".join(html.unescape(re.sub("<[^>]*>", " ", raw)).split())

    item = str(item_number)
    page = re.sub(r"<!--.*?-->", "", markup, flags=re.DOTALL)
    ids = re.findall(r'<meta property="og:url" content="[^"]*\?ps_goid=(\d+)"', page)
    if not item.isdigit() or ids != [item]:
        return {"status": "wrong_page"}
    anchors = (
        '<dl class="detail_con">',
        '<table class="wine-info-cs">',
        '<table class="wine-detail-cs">',
    )
    if any(page.count(a) != 1 for a in anchors):
        return {"status": "layout"}
    start, info, detail = (page.index(a) for a in anchors)
    end = page.find("</table>", info)
    if not start < info < end < detail:
        return {"status": "layout"}
    names = re.findall(
        r"<strong>(.*?)</strong>\s*<span>(.*?)</span>", page[start:info], re.DOTALL
    )
    if len(names) != 1 or not all(map(text, names[0])):
        return {"status": "heading"}
    ko, en = map(text, names[0])
    fields = {
        "지역": "region",
        "포도품종": "grapes",
        "알코올": "abv",
        "용량": "volume",
        "등급": "grade",
        "테이스팅 노트": "tasting",
    }
    scales = {"당도": ("sweetness", "DRY", "SWEET"), "바디": ("body", "LIGHT", "FULL")}
    values, seen, levels, issues = {}, set(), {}, []
    for heading, cell in re.findall(
        r"<th\b[^>]*>(.*?)</th>\s*<td\b[^>]*>(.*?)</td>", page[info:end], re.DOTALL
    ):
        label = text(heading)
        if label not in fields and label not in scales:
            continue
        if label in seen or re.search(
            r"<(?:table|script|th|tr|td)\b", cell, re.IGNORECASE
        ):
            return {"status": "invalid_field"}
        seen.add(label)
        if label in fields:
            values[fields[label]] = text(cell)
            continue
        axis, low, high = scales[label]
        ends = re.findall(r'<div class="(?:first|last)"[^>]*>([^<]*)</div>', cell)
        marks = re.findall(r'<span class="(on|)"[^>]*>\s*(\d+)\s*</span>', cell)
        count = sum(state == "on" for state, _ in marks)
        if (
            ends == [low, high]
            and count
            and len(marks) == cell.count("<span") == 5
            and marks == [("on" if j <= count else "", str(j)) for j in range(1, 6)]
        ):
            levels[axis] = count
        else:
            issues.append(axis)
    end = page.find("</table>", detail)
    if end == -1:
        return {"status": "layout"}
    section = page[detail:end]
    desc = re.findall(
        r"<p>제품설명</p>\s*</th>\s*</tr>\s*<tr>\s*<td\b[^>]*>(.*?)</td>",
        section,
        re.DOTALL,
    )
    if (
        len(desc) != 1
        or not values
        or re.search(r"<(?:table|script|th|tr|td)\b", desc[0], re.IGNORECASE)
    ):
        return {"status": "invalid_field"}
    return {
        "status": "read",
        "name": en,
        "ko": ko,
        **values,
        "description": text(desc[0]),
        "levels": levels,
        "level_review": issues,
    }


def importer_process(markup, item_number):
    """Return only the two production fields in this product's detail tab."""
    if not str(item_number).isdigit():
        raise ValueError("Invalid item number")
    codes = re.findall(r'<link rel="canonical" href="[^"]*/wine_view\.html\?Idx=(\d+)"', markup)
    if codes != [str(item_number)]:
        return {"process_status": "wrong_page"}
    begin, end = '<div id="detail">', '<div id="store">'
    if markup.count(begin) != 1 or markup.count(end) != 1 or markup.index(begin) >= markup.index(end):
        return {"process_status": "invalid_detail"}
    tab = markup.split(begin)[1].split(end)[0]
    labels = re.findall(r"<dt>\s*(양조|숙성|생산자|국가/생산지역)\s*</dt>", tab)
    if labels.count("생산자") != 1 or labels.count("국가/생산지역") != 1:
        return {"process_status": "invalid_detail"}
    facts = {}
    for label, field in (("양조", "making"), ("숙성", "ageing")):
        if label not in labels:
            continue
        matches = re.findall(rf"<dt>\s*{label}\s*</dt>\s*<dd[^>]*>(.*?)</dd>", tab, re.DOTALL)
        if len(matches) != 1 or labels.count(label) != 1 or re.search(r"<(?:dt|dd|script|table)\b", matches[0], re.IGNORECASE):
            return {"process_status": "invalid_field"}
        value = " ".join(html.unescape(re.sub("<[^>]*>", " ", matches[0])).split())
        if not value or len(value) > 220 or re.search(r"https?://|www\.|[\d,]+\s*원\b|₩", value, re.IGNORECASE):
            return {"process_status": "manual_review"}
        facts[field] = value
    return {"process_status": "read" if facts else "not_listed", **facts}


def importer_vintages(markup):
    """Return listed years only. Scores and vintage selectors are unrelated."""
    tables = re.findall(r'<table\s+class=["\x27]vintage-price-table["\x27][^>]*>(.*?)</table>',
                        markup, flags=re.DOTALL | re.IGNORECASE)
    if len(tables) != 1:
        return []
    years = set()
    for year, detail in re.findall(
            r'<tr[^>]*>\s*<th>\s*((?:19|20)\d{2})\s*</th>\s*<td[^>]*>(.*?)</td>\s*</tr>',
            tables[0], flags=re.DOTALL | re.IGNORECASE):
        text = html.unescape(re.sub(r"<[^>]*>", " ", detail))
        if re.search(r"(?<![\d,])[1-9]\d*(?:,\d{3})*\s*원", text) and not re.search(
                r"미정|문의|정보없|(?:19|20)\d{2}\s*년", text):
            years.add(int(year))
    return sorted(years)


def importer_note(markup, item_number, year):
    """Read the importer note only for the requested item and explicit vintage.

    Keep the text in memory for the caller to extract brief descriptions. Never
    return the title (which includes the price) or the consumer review section.
    """
    nv = year is None
    if not str(item_number).isdigit() or not nv and (type(year) is not int or not YEAR.fullmatch(str(year))):
        raise ValueError("Invalid wine or vintage")
    counts = re.findall(r"\bmakernote_count\s*=\s*'(\d+)'", markup)
    targets = re.findall(r"\bWineIdx:\s*'([^']*)',\s*Year:\s*'([^']*)'", markup)
    if len(counts) != 1 or set(targets) != {(str(item_number), "" if nv else str(year))}:
        return {"status": "unexpected"}
    count = int(counts[0])
    titles = re.findall(r"<p class='makers-item-tit'>(.*?)</p>", markup, re.DOTALL)
    notes = re.findall(r"<div class='makers-item-txt'>(.*?)</div>", markup, re.DOTALL)
    # An unfiltered page includes one or more years. Its first note isn't necessarily NV.
    if nv and (count > 1 or len(titles) > 1 or len(notes) > 1):
        return {"status": "multiple_notes", "expected": count}
    if count != len(titles) or len(titles) != len(notes):
        return {"status": "partial", "expected": count}
    if not count:
        return {"status": "empty"}
    heading = "NV" if nv else str(year)
    if any(not re.match(rf"^\s*{heading}\s*빈티지", title) for title in titles):
        return {"status": "other_vintage"}
    if count != 1 or not re.search(r"goStoreViewDirect\(\d+\)", markup):
        return {"status": "attribution_review", "count": count}
    text = html.unescape(re.sub(r"<[^>]*>", " ", notes[0])).strip()
    # A correctly labelled tab may contain a tasting note copied from a different year.
    # These are review cues. A date can also be the base wine, a harvest or an award.
    other_years = sorted({int(y) for y in YEAR.findall(text)} - {year})
    if other_years:
        return {"status": "read", "text": text, "other_years": other_years}
    return {"status": "read", "text": text} if text else {"status": "no_text"}


def note_routes(tasks, notes, previous):
    """Route repeated observations on one frozen wine inventory.

    Only the same importer tab and product can repeat. No route closes a field,
    decides a vintage, or removes other references for the same bottle.
    """
    old = {}
    for row in previous:
        if row["scope"] != "published":
            continue
        ref = row["ref"]
        if ref in old:
            raise ValueError("Duplicate previous note reference")
        old[ref] = row

    seen = set()
    for note in notes:
        ref, iid = note["ref"], note["id"]
        if not ref or ref in seen:
            raise ValueError("Missing or duplicate note reference")
        seen.add(ref)
        task = tasks.get(iid)
        if (
            not task
            or task["id"] != iid
            or task["scope"] != "published"
            or task["category"] != "wine"
            or task["parent"] is not None
            or task["year"] is not None
        ):
            continue
        fields = sorted(
            {"aroma_tags", "palate_tags", "finish_tags"} & set(task["fields"])
        )
        if not fields:
            continue
        prev = old.get(ref)
        years = note["years"]
        unchanged = bool(
            prev
            and prev["id"] == iid
            and prev["status"] == note["status"]
            and prev.get("listed", []) == years
        )
        route = "review"
        if (
            unchanged
            and note.get("scope", "published") == "published"
            and note.get("vintage_year") is None
            and note.get("identity_flags") == []
            and not prev.get("identity_flags")
            and not task.get("prior_conflicts")
        ):
            if note["status"] == "empty" and years == []:
                route = "empty"
            elif (
                note["status"] == "other_vintage"
                and isinstance(years, list)
                and years
                and all(type(y) is int and YEAR.fullmatch(str(y)) for y in years)
            ):
                route = "vintage_only"
        yield {
            "id": iid,
            "ref": ref,
            "scope": task["scope"],
            "fields": fields,
            "route": route,
            "years": years,
            "repeat": unchanged,
            "review_only": True,
        }


def title_keys(titles):
    for text in titles:
        words = fold(YEAR.sub(" ", VOLUME.sub(" ", text or ""))).split()
        if words:
            yield "".join(words)
            yield "".join(sorted(words))


class VintageIndex:
    def __init__(self, listings):
        self.years = defaultdict(lambda: defaultdict(set))
        self.short_titles = defaultdict(set)
        for year, ref, titles in listings:
            if year:
                for name in title_keys(titles):
                    if year > 0 and 2 <= len(name) < 6:
                        self.short_titles[year, name].add(ref)
                    if len(name) >= 4:
                        self.years[year][name].add(ref)
        self.choices = {year: sorted(names) for year, names in self.years.items()}

    def find(self, year, titles):
        try:
            from rapidfuzz import fuzz, process
        except ModuleNotFoundError as exc:
            raise RuntimeError("Wine scope requires RapidFuzz. Run with "
                               "uv run --no-project --with rapidfuzz python -m tools.catalog.domestic") from exc

        matches = set()
        for name in set(title_keys(titles)):
            if len(name) < 6:
                # A short name can select a same-year lead, never establish identity.
                matches.update(self.short_titles.get((year, name), ()))
                continue
            for hit, _, _ in process.extract_iter(
                    name, self.choices.get(year, ()), scorer=fuzz.ratio, score_cutoff=80):
                matches.update(self.years[year][hit])
        return matches
