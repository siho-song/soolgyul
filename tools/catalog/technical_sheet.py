"""Read a single technical sheet into review candidates, never catalog updates.

Supply producer-scoped documents in memory. The caller still checks the
producer, cuvée, edition and page layout. No URLs or excerpts in the result.
"""

from __future__ import annotations

import re
import subprocess
from decimal import Decimal
from functools import cache
from html.parser import HTMLParser

from tools.catalog.dictionary import project
from tools.catalog.discovery import YEAR, key
from tools.catalog.inventory import MAX_BYTES
from tools.catalog.product_spec import LAYOUTS, extract_spec, us_bottling
from tools.catalog.research_batch import strength_mismatch
from tools.catalog.support import stable_database_uuid
from tools.label_bench.match.fold import fold


def pdf_text(blob):
    if not blob.startswith(b"%PDF-") or len(blob) > MAX_BYTES:
        raise ValueError("Expected a bounded PDF")
    try:
        result = subprocess.run(
            ["pdftotext", "-enc", "UTF-8", "-", "-"],
            input=blob,
            capture_output=True,
            check=True,
            timeout=12,
        )
        if len(result.stdout) > MAX_BYTES:
            raise ValueError("PDF text too large")
        return result.stdout.decode()
    except (OSError, subprocess.SubprocessError, UnicodeError) as error:
        raise ValueError("PDF needs visual review") from error


class Detail(HTMLParser):
    """Keep headings and field boundaries in the two supported detail layouts."""

    def __init__(self):
        super().__init__()
        self.blocks = []
        self.active = None
        self.skip = []
        self.brand = False

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag in {"br", "img", "input", "meta", "hr", "link", "source", "wbr"}:
            if tag == "br":
                self.handle_data("\n")
            return
        if (
            self.skip
            or tag
            in {"script", "style", "template", "noscript", "svg", "nav", "footer"}
            or "hidden" in a
            or a.get("aria-hidden") == "true"
            or "display:none" in (a.get("style") or "").replace(" ", "").lower()
        ):
            self.skip.append(tag)
        elif tag == "div" and "brand-info" in (a.get("class") or "").split():
            self.brand = True
        elif tag in {"title", "h1", "h2", "h3", "dt", "dd", "li", "p"}:
            if self.active == "dd" and tag == "li":
                self.handle_data("\n")
                return
            self.active = tag
            classes = (a.get("class") or "").split()
            if tag == "h3" and self.brand:
                classes.append("brand-title")
                self.brand = False
            self.blocks.append([tag, classes, ""])

    def handle_endtag(self, tag):
        if self.skip:
            if tag == self.skip[-1]:
                self.skip.pop()
        elif self.active == tag:
            self.active = None

    def handle_data(self, data):
        if self.active and not self.skip:
            self.blocks[-1][2] += data


def html_fields(markup, whisky, flags):
    doc = Detail()
    doc.feed(markup)
    doc.close()
    heading, cls = ("h3", "brand-title") if whisky else ("h1", "product-name")
    titles, names, fields, notes, making = [], [], [], [], []
    section = label = ""
    for tag, classes, raw in doc.blocks:
        text = " ".join(raw.split())
        if tag == "title":
            titles.append(text)
        if tag == heading and cls in classes:
            names.append(text)
        if tag in {"h1", "h2", "h3"}:
            section = text.lower()
        if tag == "dt":
            label = text.lower()
        if tag == "dd" and not whisky:
            if label in {"grapes", "alcohol by volume", "abv"}:
                if label == "grapes":
                    text = "; ".join(
                        " ".join(x.split()) for x in raw.splitlines() if x.strip()
                    )
                fields.append(label + ": " + text)
            label = ""
        if not whisky and tag == "p":
            if "intro" in classes or section == "tasting notes":
                notes.append(text)
            elif section == "winemaking":
                making.append(text)
        if (
            whisky
            and names
            and tag == "p"
            and section == names[-1].lower()
            and re.match(r"^(?:Proof|Bottling strength|ABV)\s*:", text, re.IGNORECASE)
        ):
            fields.extend(raw.strip().splitlines())
        if whisky and section == "tasting notes" and tag == "li":
            notes.append(text)
    if len(names) != 1 or not names[0]:
        flags.add("product_heading")
        return "", "", "", ""
    name = names[0]
    parts = [] if len(titles) != 1 else re.split(r"\s+[|–—]\s+", titles[0])
    if key(name) not in {key(x) for x in parts}:
        flags.add("page_title")
    # Some detail pages repeat the tasting note under Winemaking.
    if set(making).intersection(notes):
        making = [p for p in making if p not in notes]
        flags.add("repeated_note")
    return name, "\n".join(fields), " ".join(making), "\n".join(dict.fromkeys(notes))


def pdf_fields(text, flags):
    pages = [p for p in text.split("\f") if p.strip()]
    if len(pages) != 1:
        flags.add("page_review")
        return "", "", "", ""
    lines = [
        " ".join(s.split())
        for s in pages[0].splitlines()
        if s.strip() and s.strip() != "|"
    ]
    text = "\n".join(lines)
    # Restrict vintage evidence to a short heading, never harvest, award or footer dates.
    header = " ".join(lines[:2])
    vintage = re.findall(r"(?im)^vintage[ \n]+((?:19|20)\d\d)$", text)
    if len(re.findall(rf"(?im)^{ALCOHOL}\s*[:–-]", text)) > 1 or len(vintage) > 1:
        flags.add("multiple_sections")
    short_titles = [
        x
        for x in lines
        if re.fullmatch(
            r"(?:19|20)\d\d [A-Z][\w’' -]{2,50}|[A-Z][\w’' -]{2,50} (?:19|20)\d\d", x
        )
        and not re.search(
            r"(?i)^(?:vintage|harvest|release|awards?|copyright|bottled)\b", x
        )
    ]
    if len(set(short_titles)) > 1 or (
        vintage
        and YEAR.search(lines[0])
        and set(vintage) != set(YEAR.findall(lines[0]))
    ):
        flags.add("multiple_sections")
    if (
        len(lines) > 1
        and len(lines[0]) < 55
        and re.fullmatch(r"[A-Z][A-Z -]{2,45} (?:19|20)\d{2}", lines[1])
        and not YEAR.search(lines[0])
    ):
        header = " ".join(lines[:2])
    elif vintage:
        header = " ".join(vintage)
    elif len(lines) > 2 and YEAR.match(lines[1]) and "notes" in lines[0].lower():
        header = " ".join(lines[1:3])
    elif lines and YEAR.search(lines[0]):
        header = re.split(r",\s*bottled\b", lines[0], flags=re.IGNORECASE)[0]
    elif len(lines) < 2 or not re.fullmatch(
        r"(?:19|20)\d\d(?: [A-Z][^.!?]{1,62})?", lines[1]
    ):
        header = lines[0] if lines else ""
    harvest = re.findall(r"(?im)^harvest(?: year)?[: ]+((?:19|20)\d\d)\b", text)
    if set(harvest) - set(YEAR.findall(header)):
        flags.add("harvest_review")
    if re.search(r"(?im)^harvest$[\s\S]{0,400}^: (?:19|20)\d\d$", text):
        flags.add("harvest_review")
    if re.search(
        r"(?im)^vintage\s+\d[oO]\d\d|\d\s+to\s*\n[A-Za-z]|^\d+\nmonths?\b", text
    ):
        flags.add("layout")
    if len(lines) > 1 and re.match(r"^[12] [90] \d \d ", lines[1]):
        flags.add("layout")
    notes = re.findall(
        r"(?ims)^(?:(?:winemaker[’']?s? |family )?tasting notes?|winemaker[’']?s? notes?)\s*:?\s*(.+?)(?=\n(?:harvest|varietal|grape source|production|wine statistics|release date|composition|awards|technical|vineyards?|consultant|blend(?!\.)|skin contact|vinification|vintage|winemaking|maturation|ageing|aging|alcohol|barrel aging)\b|\Z)",
        text,
    )
    if not notes:
        # Some sheets label the three sensory sections directly.
        labelled = re.findall(
            r"(?im)^(?:properties )?(nose|aroma|palate|taste|finish)(?:: *| *\n)([^\n]+)",
            text,
        )
        if labelled:
            sections = {"taste": "palate", "aroma": "nose"}
            labels = [sections.get(k.lower(), k.lower()) for k, _ in labelled]
            if len(labels) != len(set(labels)):
                flags.add("note_review")
            else:
                notes = [
                    ". ".join(
                        f"{key}: {value}"
                        for key, (_, value) in zip(labels, labelled, strict=True)
                    )
                ]
                flags.add("note_review")
    if len(notes) > 1:
        flags.add("multiple_sections")
        return "", "", "", ""
    # Do not interpret production promises or recommendations in a tasting paragraph.
    technical = text
    for note in notes:
        technical = technical.replace(note, "")
    return header, text, technical, " ".join(notes)


NUMBER = r"\d{1,3}(?:[.,]\d{1,3})?"
PERCENT = rf"({NUMBER})\s*%[ \t]*(?:vol(?:ume)?\.?|by volume)?"
ALCOHOL = (
    r"(?:alcohol(?: by volume| content)?|teneur en alcool|abv|alc\.?(?:/vol)?)(?: *%)?"
)
LABELS = r"(?:rs|ta|ph|blend|appellation|harvest date|bottling date|barrel aging|alcohol|cases produced|awards)"


def strength_packet(case, sections):
    """Send numbered, release-specific passages without the catalog's answer."""
    if (
        type(case) is not int
        or case < 1
        or not isinstance(sections, list)
        or not sections
    ):
        raise ValueError("Expected a case and its source sections")
    if any(not isinstance(s, str) or not s.strip() for s in sections):
        raise ValueError("Empty source section")
    return {"case": case, "sections": dict(enumerate(sections, 1))}


def strength_positions(sections, value):
    """Locate an explicit ABV in scoped passages. A hit alone cannot verify a release."""
    if value is None:
        return []
    value = Decimal(str(value).replace(",", "."))
    if not value.is_finite() or not 0 < value <= 100:
        raise ValueError("Invalid ABV")
    positions = []
    for i, text in enumerate(sections, 1):
        line = " ".join(
            re.sub(r"</?t[rdh]\b[^>]*>", " ", text, flags=re.IGNORECASE).split()
        )
        # A printed temperature or a grape percentage is not the strength.
        matches = re.finditer(
            rf"(?i)\b(?:{ALCOHOL}\s*[:–-]?\s*({NUMBER})\s*%"
            rf"|título alcoométrico a 20[°º]C\s*:?\s*({NUMBER})(?![\d.,]))",
            line,
        )
        for m in matches:
            if re.search(
                r"(?i)\b(?:potential|target|estimated|minimum|maximum|approximate)\s*$",
                line[: m.start()],
            ):
                continue
            if re.match(r"\s*(?:[-–—~<>]|to\b)", line[m.end() :], re.IGNORECASE):
                continue
            if Decimal((m[1] or m[2]).replace(",", ".")) == value:
                positions.append(i)
                break
    return positions


def strength(text, us_proof, flags):
    values = set()
    for line in text.splitlines():
        line = line.strip().lower()
        if line.startswith(("proof:", "bottling strength:")):
            result = us_bottling(line.partition(":")[2].strip().replace(",", "."))
            if us_proof and "abv_percent" in result:
                values.add(Decimal(str(result["abv_percent"])))
            else:
                flags.add("proof_review")
        if (
            re.match(rf"^{ALCOHOL}\b", line)
            and re.search(r"\d", line)
            and not re.fullmatch(rf"{ALCOHOL}\s*[:–-]?\s*{PERCENT}(?:\s*\|.*)?", line)
        ):
            flags.add("abv_review")
    patterns = [
        rf"^{ALCOHOL}\s*[:–-]?\s*{PERCENT}(?=\s*(?:\||$))",
        rf"^(?:wine analysis:\s*)?{PERCENT}\s*alcohol(?: by volume)?(?=\s*(?:•|$))",
        rf"^alcohol\nph\ntotal acidity\nresidual sugar\n: *{PERCENT}$",
        rf"^alcohol:\n(?:{LABELS}:\n){{1,5}}{PERCENT}$",
    ]
    for pattern in patterns:
        values.update(
            Decimal(x.replace(",", "."))
            for x in re.findall(pattern, text, re.IGNORECASE | re.MULTILINE)
        )
    # Only support the column layout when all labels and value types align.
    multi = re.search(
        r"(?im)^varietal\nappellation\nharvest date\nbottling date\nbarrel aging\nalcohol\ncases produced\nawards\n([^\n]+)\n[^\n]+\n[\d/ -]+\n[\d/ -]+\n([^\n]*months[^\n]*)\n"
        + PERCENT
        + r"\n[\d,]+$",
        text,
    )
    if multi:
        values.add(Decimal(multi[3].replace(",", ".")))
        flags.add("columns")
    if not values and re.search(rf"(?im)^(?:{ALCOHOL}|proof)\b", text):
        flags.add("abv_review")
    if len(values) > 1 or any(not 0 < v <= 100 for v in values):
        flags.add("abv_review")
    if values and not flags.intersection({"abv_review", "proof_review"}):
        return float(values.pop())


@cache
def vocabulary():
    tree = project.load()
    grapes = {}
    for r in tree["drinks"]["wine"]["grapes"]:
        for name in r["label"].split("·"):
            grapes[name.strip().lower()] = r["key"]
    senses = {
        r["en"].lower(): r["ko"]
        for r, k, *_ in project.senses(tree)
        if k == "aroma" and r.get("en") and not r["key"].endswith("_character")
    }
    return grapes, senses


@cache
def grape_names():
    """Only add unambiguous accent variants, retaining word boundaries."""
    names, _ = vocabulary()
    normalized = {}
    for name, tag in names.items():
        token = fold(name)
        if normalized.setdefault(token, tag) != tag:
            normalized[token] = None
    return {**{k: v for k, v in normalized.items() if v and k}, **names}


def composition(text, flags):
    grapes = grape_names()
    lines = text.lower().splitlines()
    pieces = []
    # Read only an explicit composition block, never a percentage from
    # vineyard descriptions, fermentation, new wood or analytical data.
    for i, line in enumerate(lines):
        # Flattened single-row tables put all percentages on the same side
        # of their varieties. Keep the whole cell for the checks below.
        mix = re.fullmatch(r"varietal mix(?:\s*:\s*|\s+)(.+)", line)
        if mix:
            cell = " ".join(mix[1].split())
            if re.match(rf"{NUMBER}\s*%", cell):
                cell = re.sub(rf" (?={NUMBER}\s*%)", "; ", cell)
            else:
                cell = cell.replace("% ", "%; ")
            pieces.append(cell)
            continue
        title = re.fullmatch(
            r"(?:(?:wine )?blend(?:ing)?|varietals?|grapes|grape source|composition(?: \(blend\))?)(?:\s*:\s*(.*))?",
            line,
        )
        if not title:
            continue
        if title[1]:
            pieces.append(title[1])
            continue
        if i + 1 < len(lines) and re.fullmatch(r"[0-9.,]+%vol", lines[i + 1]):
            continue
        start = i + 1
        # The first column of a flattened table can precede the entire
        # composition column. Skip only known labels, never values or prose.
        while start < min(len(lines), i + 10) and (
            lines[start]
            in {
                "planting density",
                "harvest",
                "vinification",
                "average age of the vine",
                "% of first label",
                "barrel ageing",
                "barrel aging",
                "tasting window",
            }
            or lines[start].replace(" ", "") == "winemakinginformation"
        ):
            start += 1
        block = []
        for following in lines[start : start + 15]:
            if re.match(r"^\d+(?:[.,]\d+)?% (?:fermented|aged|new oak)\b", following):
                break
            if "%" not in following or not re.match(
                r"(?:\d|[a-z]+(?: [a-z]+){0,2} \d)", following
            ):
                break
            block.append(following)
        if block:
            pieces.append("; ".join(block))
            if start != i + 1:
                flags.add("blend_columns")
    # A vertical table with a single list of labels and a parallel values column.
    m = re.search(
        r"(?im)^varietal\nappellation\nharvest date\nbottling date\nbarrel aging\nalcohol\ncases produced\nawards\n([^\n]+)",
        text,
    )
    if m and "columns" in flags:
        pieces.append(m[1])
    table = re.search(
        r"(?im)^alcohol:\n(?:rs:|ta:|ph:)\n(?:rs:|ta:|ph:)\n(?:rs:|ta:|ph:)\nblend:\n[^\n]+%vol\n[^\n]+\n[^\n]+\n[0-9.,]+\n([^\n]+)$",
        text,
    )
    if table:
        pieces.append(table[1])
        flags.add("columns")
    for m in re.finditer(
        r"(?i)(?:(?:the |final )?blend is|blend consists of|a blend of)\s+([^.!?]{1,230})",
        text.replace("\n", " "),
    ):
        if "%" in m[1]:
            pieces.append(re.split(r" for (?:added|robust) ", m[1])[0])
    for line in lines:
        if (
            line.endswith(" 100%")
            and line[:-5] in grapes
            and re.search(r"(?i)\b100% " + re.escape(line[:-5]) + r"\b", text)
        ):
            pieces.append(line)
    blends = []
    for piece in pieces:
        shares = {}
        for pair in re.split(r"\s*(?:[,;] +(?:and )?| and | with )\s*", piece.lower()):
            m = re.fullmatch(rf"({NUMBER})\s*% (.+)", pair)
            if m:
                n, name = m.groups()
            else:
                m = re.fullmatch(rf"(.+?) \(?({NUMBER})\s*%\)?", pair)
                if not m:
                    break
                name, n = m.groups()
            if name not in grapes or grapes[name] in shares:
                break
            shares[grapes[name]] = Decimal(n.replace(",", "."))
        else:
            if shares and sum(shares.values()) == 100 and min(shares.values()) > 0:
                blends.append(shares)
                continue
        flags.add("blend_review")
    if blends and any(b != blends[0] for b in blends):
        flags.add("blend_review")
    if not blends or "blend_review" in flags:
        return {}
    return {k: float(v) for k, v in blends[0].items()}


def extra_grapes(text, shares):
    """Check statements about this blend, excluding harvest or fermentation lists."""
    names = grape_names()
    extra = set()
    for sentence in re.split(r"[.!?;\n]", text.lower()):
        if not re.search(
            r"\b(?:(?:this|the|a) blend of|(?:added|went|goes) (?:to|into) the (?:final )?blend|(?:final )?blend (?:is|includes|consists of|contains|comprises))\b",
            sentence,
        ):
            continue
        # Anchor at the claim, not at an earlier vineyard or process description.
        clause = re.search(
            r"\b(?:this|the|a) blend of\b|\b(?:final )?blend (?:is|includes|consists of|contains|comprises)\b",
            sentence,
        )
        if clause:
            sentence = re.split(
                r"\b(?:has|shows|displays|offers|was|were|is|are|from|grown|fermented|harvested|unlike|without|not)\b",
                sentence[clause.end() :],
            )[0]
        else:
            sentence = re.split(r"\b(?:added|went|goes)\b", sentence)[0]
            sentence = re.split(
                r"\b(?:percentages of|but|only|after which)\b", sentence
            )[-1]
        # Longest exact name wins so Cabernet Sauvignon is not split into two names.
        words = fold(sentence).split()
        pos = 0
        while pos < len(words):
            size = next(
                (
                    i
                    for i in range(min(6, len(words) - pos), 0, -1)
                    if " ".join(words[pos : pos + i]) in names
                ),
                0,
            )
            if size:
                tag = names[" ".join(words[pos : pos + size])]
                if tag not in shares:
                    extra.add(tag)
            pos += size or 1
    return sorted(extra)


MONTH_NUMBERS = {
    word: str(n)
    for n, word in enumerate(
        [
            "one",
            "two",
            "three",
            "four",
            "five",
            "six",
            "seven",
            "eight",
            "nine",
            "ten",
            "eleven",
            "twelve",
            "thirteen",
            "fourteen",
            "fifteen",
            "sixteen",
            "seventeen",
            "eighteen",
            "nineteen",
            "twenty",
        ],
        1,
    )
}


def maturation(text, flags):
    # Anchor at the aging action. Never carry oak from fermentation or
    # interpret a tasting note about oak as a vessel.
    if re.search(
        r"(?i)\bused (?:[a-z]+ ){0,2}(?:barrels|barriques|casks),? \d+% (?:of them )?new\b",
        text,
    ):
        flags.add("vessel_conflict")
        return None
    text = re.sub(
        r"(?i)(\boak barrels?,? )(\d{1,3})% of which (?:were|was) new(?=\.|$)",
        r"\1\2% new",
        text,
    )
    if re.search(
        r"(?i)\b(?:of which|of these|including|out of (?:a total of )?|the remaining|the remainder|a further|an additional|total of|respectively)\b[^.]{0,60}\b(?:months?|oak|barrels?|casks?)\b|months?[^.]{0,70}\b(?:of which|of these|including|remaining|respectively)\b",
        text,
    ):
        flags.add("aging_review")
        return None
    if re.search(
        r"(?i)\b(?:age?ing potential|cellaring|drinking window|will age)\b[^.\n]{0,75}\bmonths?\b",
        text,
    ):
        flags.add("aging_review")
        return None
    if "columns" in flags or "layout" in flags:
        if re.search(r"(?i)\bmonths?\b", text):
            flags.add("aging_review")
        return None
    # A second stage can have the same duration as the first. Never
    # coalesce it into a single duration or sum the two automatically.
    if re.search(
        r"(?i)\b(?:further|additionally)\s+(?:aged|matured)\b|\b(?:another|additional|extra)\s+\w+ months?\b",
        text,
    ):
        flags.add("aging_review")
        if len(re.findall(r"(?i)\bmonths?\b", text)) > 1:
            flags.add("aging_stages")
        return None
    text = re.sub(
        r"(?i)\b([a-z]+|\d+)[ -](?=months?\b)",
        lambda m: MONTH_NUMBERS.get(m[1].lower(), m[1]) + " ",
        text,
    )
    durations = []
    # A statement about moving the lots into barrels gives a duration
    # even when the sheet doesn't repeat the verb "age".
    text = re.sub(
        r"(?i)\b(?:are|were) moved into ((?:old |new |used )?(?:barriques|barrels)(?: and barrels)?) for (?=\d+ (?:months|years))",
        r"aged in \1 for ",
        text,
    )
    text = re.sub(
        r"(?i)(\baged in [a-z ]{1,42} for )(\d{1,2}) years\b",
        lambda m: m[1] + str(int(m[2]) * 12) + " months",
        text,
    )
    text = re.sub(r"(?im)^bottle age?ing:.*$", "", text)

    for line in re.split(
        r"(?<=[.!?])\s+|\n(?=[A-Z][A-Za-z ]+:|BARREL AGING|Maturation |ALCOHOL|AWARDS|The (?:wine|final blend) (?:was racked|transferred|was drained|spent)|After fermentation,)",
        text,
    ):
        line = " ".join(line.lower().split())
        held = re.fullmatch(
            r"(?:after fermentation, )?the wine (?:was (?:drained and then )?kept for|spent) (\d{1,2}) months in ((?:(?:french|american) )?oak (?:barrels|barriques|casks))( on (?:the )?lees)?(?:, (\d{1,3})% (?:of them )?new)?(?: to add [a-z ]+)?\.?",
            line,
        )
        if held:
            months, vessel, lees, share = held.groups()
            if share and int(share) > 100:
                flags.add("aging_review")
                continue
            line = (
                f"aged {months} months in {vessel}"
                + (" on lees" if lees else "")
                + (f" ({share}% new)" if share else "")
            )
        reversed_label = re.fullmatch(
            r"(?:traditional red wine vinification followed by )?(\d{1,2}) months (barrel aged|age?ing) in ((?:(?:french|american) )?oak(?: barrels?)?)(?:[ ,(]+(\d{1,3})% new\)?)?\.?",
            line,
        )
        if reversed_label:
            months, action, vessel, share = reversed_label.groups()
            if share and int(share) > 100:
                flags.add("aging_review")
                continue
            action = "barrel aging" if action == "barrel aged" else "aging"
            line = f"{action} in {vessel} for {months} months" + (
                f" ({share}% new)" if share else ""
            )
        racked = re.fullmatch(
            r"(?:the wine|the final blend) was racked to ((?:french |american )?oak barrels) \((\d{1,3})% new\)(?: and aged|, where it underwent malolactic fermentation and was kept) for (\d{1,2}) months(?:, during which time [a-z ]+)?\.?",
            line,
        )
        if racked and int(racked[2]) <= 100:
            line = f"aged in {racked[1]} for {racked[3]} months ({racked[2]}% new)"
        # Keep vessel and duration together when the verb follows the time.
        reverse = re.fullmatch(
            r"(?:following primary, )?(?:the wine|it) (?:was )?transferred to [^.;]{0,140}\bbarrels for (\d{1,2}) months (?:of )?malolactic and age?ing\.?",
            line,
        )
        if (
            reverse
            and not re.search(
                r"\b(?:not|part|portion|some|half|another|months?|only)\b",
                line.split("barrels for")[0],
            )
            and not re.search(r"%(?! new\b)", line)
        ):
            line = f"aged in barrels for {reverse[1]} months"
        for m in re.finditer(
            r"\b(?:barrel age?ing|cask age?ing|age?ing|aged|maturation|matures|matured|maturing)\b([^.;]{0,160}?)\b(\d{1,2})(?:\s*(?:[-–]|to)\s*(\d{1,2}))? months?\b([^.;]{0,70})",
            line,
        ):
            before, start, stop, after = m.groups()
            if re.search(
                r"\b(?:tanks?|vats?|(?:concrete|ceramic) eggs?|amphorae?)\b|% in foudres?\b",
                m[0],
            ) and re.search(r"\b(?:oak|barrels?|barriques?)\b", m[0]):
                flags.add("aging_review")
                continue
            if re.search(
                r"\b(?:not|never|no|without|wasn't|isn't|only part|portion|half)\b|\d+%",
                line[: m.start()],
            ):
                flags.add("aging_review")
                continue
            if re.search(
                r"\d\s*$|\b(?:not|no|never|without|up to|minimum|maximum|at least|less than|about|around|over|nearly|approximately|between|another|additional|half|twenty|thirty)\b|[%]|\b(?:ferment\w*|harvest|vintage|alcohol|months?|years?)\b",
                before,
            ):
                flags.add("aging_review")
                continue
            low, high = int(start), int(stop or start)
            if not 0 < low <= high:
                flags.add("aging_review")
                continue
            row = {"months_min": low, "months_max": high}
            if re.search(r"usually|typically|normally", m[0]):
                row["usual"] = True
            detail = (
                before
                + " "
                + re.split(
                    r"\b(?:before|after|and then|followed by|then|bottl\w*|ferment\w*|tasting|aromas?|flavou?rs?|nose|palate|finish|varietals?|alcohol|awards)\b",
                    after,
                )[0]
            )
            if re.search(r"\boak\b", detail):
                row["oak"] = True
            if re.search(r"\b(?:barrels?|casks?|barriques?)\b", detail) or m[
                0
            ].startswith(("barrel ", "cask ")):
                row["barrel"] = True
            if re.search(r"\b(?:on (?:fine )?lees|sur lie)\b", detail):
                row["lees"] = True
            share = re.search(r"\b(\d{1,3})% new\b", detail)
            if share and int(share[1]) <= 100 and (row.get("barrel") or row.get("oak")):
                row["new_percent"] = int(share[1])
            durations.append(row)
    if re.search(
        r"(?i)months?[^.\n]{0,80}\b(?:then|another|further|additional|and|plus)\b[^.\n]{0,40}months?",
        text,
    ):
        flags.add("aging_review")
    if (
        len(
            {
                (row.get("oak"), row.get("barrel"), row.get("lees"), row.get("usual"))
                for row in durations
            }
        )
        > 1
    ):
        flags.add("aging_review")
    result = {}
    for row in durations:
        for name, value in row.items():
            if name in result and result[name] != value:
                flags.add("aging_review")
            result[name] = value
    if result and "aging_review" not in flags:
        return result


# Preserve qualifiers when the detailed dictionary has no single equivalent.
DETAILS = {
    "tea leaves": "찻잎",
    "tea leaf": "찻잎",
    "cherry pie": "체리 파이",
    "roasted almond": "구운 아몬드",
    "lily of the valley": "은방울꽃",
    "apple pie": "애플파이",
    "morello cherry": "모렐로 체리",
    "lemon meringue": "레몬 머랭",
    "crème brûlée": "크렘 브륄레",
    "white nectarine": "흰 천도복숭아",
    "tobacco leaf": "담뱃잎",
    "red raspberry": "붉은 라즈베리",
    "red plum": "붉은 자두",
    "bitter chocolate": "비터초콜릿",
    "dark cherry": "다크 체리",
    "marzipan": "마지팬",
    "truffles": "트러플",
    "dill": "딜",
    "lemongrass": "레몬그라스",
    "white flowers": "흰 꽃",
    "minerality": "미네랄",
    "dark fruit": "검은 과일",
    "baking spice": "베이킹 향신료",
    "wild herbs": "야생 허브",
    "exotic spice": "이국적 향신료",
    "forest underbrush": "숲속 덤불",
    "framboise": "라즈베리",
    "lemon zest": "레몬 제스트",
    "lemon blossom": "레몬 꽃",
    "gunflint": "부싯돌",
    "currant": "커런트",
    "currants": "커런트",
    "wild red fruits": "야생 붉은 과일",
    "white peaches": "흰 복숭아",
    "tropical fruits": "열대과일",
    "ripe pear": "익은 배",
    "fresh fruit": "신선한 과일",
    "fresh herbs": "신선한 허브",
    "sour cherries": "사워 체리",
    "dried herbs": "말린 허브",
    "prune": "말린 자두",
    "smoked meat": "훈연한 고기",
    "bitter cocoa": "쌉쌀한 코코아",
    "sweet tobacco": "달콤한 담배",
    "herbs": "허브",
    "sweet spices": "달콤한 향신료",
    "honeyed": "꿀",
    "roasted coffee": "구운 커피",
    "ripe berries": "익은 베리",
    "stone fruits": "핵과류",
    "black cherries": "블랙체리",
    "red and black fruit": "붉은 과일과 검은 과일",
    "stone-fruit": "핵과류",
    "boysenberry": "보이즌베리",
    "smoky": "스모키",
    "menthol": "멘톨",
    "dried cranberry": "말린 크랜베리",
    "red berries": "붉은 베리",
    "game meat": "사냥고기",
    "cherry compote": "체리 콩포트",
    "red currant": "레드커런트",
    "red currants": "레드커런트",
    "black currants": "블랙커런트",
    "cassis": "카시스",
    "baking spices": "베이킹 향신료",
    "toasted oak": "토스트한 오크",
    "aged oak": "숙성된 오크",
    "sweet oak": "달콤한 오크",
    "sweet corn": "단옥수수",
    "sautéed butter": "볶은 버터",
    "toasted wood": "구운 나무",
    "maple-like spiciness": "메이플을 닮은 매운 향신료",
    "sweet peppers": "단고추",
    "spiced vanilla": "향신료가 섞인 바닐라",
    "berry jam": "베리잼",
    "oaky": "오크",
    "blackberry compote": "블랙베리 콩포트",
    "rose petal": "장미 꽃잎",
}


@cache
def expressions():
    _, senses = vocabulary()
    terms = {**senses, **DETAILS}
    for name in ("fruit", "sour", "rye", "malt", "fresh", "dry", "wine", "spirit"):
        terms.pop(name, None)
    for name in (
        "violet",
        "red fruit",
        "black fruit",
        "dried fruit",
        "clove",
        "spice",
        "plum",
        "mushroom",
        "blackcurrant",
        "truffle",
    ):
        if name in terms:
            terms[name + "s"] = terms[name]
    for name in ("cherry", "blackberry", "raspberry", "blueberry", "strawberry"):
        if name in terms:
            terms[name[:-1] + "ies"] = terms[name]
    pattern = "|".join(map(re.escape, sorted(terms, key=len, reverse=True)))
    return terms, re.compile(rf"\b(?:{pattern})\b")


def observations(text, whisky, flags):
    terms, pattern = expressions()
    result = []

    def add(section, phrase):
        if re.search(r"\b(?:no|without|never|not|unlike)\b", phrase):
            flags.add("note_review")
            return
        for match in pattern.finditer(phrase):
            row = {"section": section, "expression": terms[match[0]], "tag": None}
            if "maturity" in phrase:
                row["condition"] = "숙성 후"
            if row not in result:
                result.append(row)

    if whisky:
        seen = {}
        for line in text.lower().splitlines():
            label, _, phrase = line.partition(":")
            section = {
                "aroma": "aroma",
                "nose": "aroma",
                "taste": "palate",
                "palate": "palate",
                "finish": "finish",
            }.get(label.strip())
            if not section:
                continue
            if section in seen and seen[section] != phrase:
                flags.add("note_review")
                return []
            seen[section] = phrase
            add(section, phrase)
    else:
        cues = r"(?P<aroma>\b(?:nose|aromas?|bouquet|scents?)\b)|(?P<palate>\b(?:palate|mouth)\b)|(?P<finish>\bfinish\b)"
        for sentence in re.split(r"[.!?]", " ".join(text.lower().split())):
            sentence = re.sub(
                r"\bpalate (?:features|has|shows|reveals|offers) aromas? of\b",
                "palate with",
                sentence,
            )
            matches = list(re.finditer(cues, sentence))
            # A trailing section label can refer to a preceding expression.
            # Never carry it across a second cue or infer a section from flavour alone.
            if not re.search(r"\b(?:no|not|without|never|unlike)\b", sentence):
                if re.search(r"\btropical fruit aromas?\b", sentence):
                    add("aroma", "tropical fruit")
                trailing = re.search(r"\b(black|red) fruits? on the palate\b", sentence)
                if trailing:
                    add("palate", trailing[1] + " fruit")
            for i, m in enumerate(matches):
                end = matches[i + 1].start() if i + 1 < len(matches) else len(sentence)
                phrase = sentence[m.end() : end]
                if m.lastgroup == "palate" and re.search(
                    r"\b(?:perfume|bouquet)\b", phrase
                ):
                    flags.add("note_review")
                    continue
                if m.lastgroup == "aroma" and re.search(r"\bflavou?rs?\b", phrase):
                    flags.add("note_review")
                    continue
                if re.search(
                    r"\b(?:notes?|aromas?) and flavou?rs?", sentence
                ) or re.search(r"\b(?:no|not|without|never)\b", sentence[: m.start()]):
                    flags.add("note_review")
                    continue
                if m.lastgroup == "aroma" and re.search(
                    r"\boffering [\w ,]+ aromas?\b", sentence[: m.end()]
                ):
                    phrase = sentence.split("offering ")[-1].split(" aroma")[0]
                if m.lastgroup == "finish" and not re.match(
                    r"^\s*(?::|(?:of|with|is|shows|has|reveals|, with)\b)", phrase
                ):
                    flags.add("note_review")
                    continue
                if re.search(
                    r"\b(?:and|or)\s+(?:the )?$", phrase
                ) and not pattern.search(phrase):
                    flags.add("note_review")
                    continue
                add(m.lastgroup, phrase)
    return result


def extract(document, layout, target):
    """Extract facts for review. PDF input can also be pdftotext output with page breaks."""
    if layout in LAYOUTS:
        return extract_spec(document, layout, target)
    if layout not in {"wine_pdf", "wine_detail", "us_whisky_detail"}:
        raise ValueError("Unsupported layout")
    whisky = layout == "us_whisky_detail"
    if whisky and target.get("country") != "US":
        raise ValueError("US proof requires a US product")
    if target["category"] != ("whisky" if whisky else "wine"):
        raise ValueError("Unexpected category")
    if not isinstance(document, (str, bytes)) or len(document) > MAX_BYTES:
        raise ValueError("Expected a bounded sheet")
    if isinstance(document, bytes):
        if layout != "wine_pdf":
            raise ValueError("Expected decoded HTML")
        document = pdf_text(document)
    flags = set()
    if layout == "wine_pdf":
        header, fields, making, notes = pdf_fields(document, flags)
    else:
        header, fields, making, notes = html_fields(document, whisky, flags)
    result = {
        "review_only": True,
        "evidence_id": stable_database_uuid("sheet", layout + "\n" + document),
    }
    if not header or "multiple_sections" in flags:
        return {**result, "flags": sorted(flags or {"unreadable"})}
    expected = target.get("name_en")
    if not expected or not key(header) or key(header) != key(expected):
        flags.add("identity_review")
    if expected and layout == "wine_detail":
        qualifiers = r"\b(?:organic|riserva|reserva|reserve|grand cru|premier cru|1er cru|single vineyard|gran reserva)\b"
        if set(re.findall(qualifiers, fold(expected))) != set(
            re.findall(qualifiers, fold(header))
        ):
            flags.add("edition_review")
    if (
        layout == "wine_pdf"
        and YEAR.search(header)
        and re.search(
            r"(?i)\b(?:harvest|award|scores?|copyright|medal|release|bottled|competition)\b|©",
            header,
        )
    ):
        header = ""
        flags.add("vintage_review")
    if "harvest_review" in flags:
        header = ""
    if whisky:
        ages = re.findall(r"(?im)^[ \t]*age:[ \t]*(.*)$", fields)
        if ages:
            age = re.fullmatch(
                r"(\d{1,2})(?:\s*[-–]\s*(\d{1,2}))? years? old",
                ages[0].strip(),
                re.IGNORECASE,
            )
            if len(ages) == 1 and age and int(age[1]) > 0 and age[2] is None:
                result["age_years"] = int(age[1])
            else:
                if len(ages) == 1 and age and age[2] and 0 < int(age[1]) < int(age[2]):
                    result["age_range_years"] = [int(age[1]), int(age[2])]
                flags.add("age_review")
    else:
        years = YEAR.findall(header)
        if len(years) != 1 or int(years[0]) != target.get("vintage_year"):
            flags.add("vintage_review")
        if len(years) == 1:
            result["vintage_year"] = int(years[0])
    value = strength(fields, whisky, flags)
    if value is not None:
        result["abv_percent"] = value
        if target.get("abv") is not None and value != target["abv"]:
            flags.add("abv_conflict")
    if not whisky:
        if blend := composition(fields, flags):
            extra = extra_grapes(making + "\n" + notes, blend)
            if extra:
                flags.add("blend_conflict")
                result["blend_discrepancy"] = {
                    "listed": blend,
                    "additional_mentions": extra,
                }
            else:
                result["grape_shares"] = blend
        elif layout == "wine_detail":
            # Preserve incomplete declarations without completing the blend.
            for line in fields.splitlines():
                if not line.startswith("grapes:"):
                    continue
                amounts = re.findall(
                    rf"(?:^|;\s*)({NUMBER})\s*% [^;]+", line.partition(":")[2].strip()
                )
                if not amounts:
                    flags.add("blend_review")
                    continue
                total = sum(Decimal(a.replace(",", ".")) for a in amounts)
                if total > 100 or (
                    total == 100 and len(amounts) != line.count(";") + 1
                ):
                    flags.add("blend_conflict")
                elif total < 100:
                    flags.add("incomplete_blend")
        if aging := maturation(making, flags):
            result["maturation"] = aging
    if senses := observations(notes, whisky, flags):
        result["observations"] = senses
    if (
        layout == "wine_pdf"
        and not result.get("observations")
        and re.search(r"(?i)\b(?:aroma|tasting|nose|palate|finish)\b", document)
    ):
        flags.add("note_review")
    result["flags"] = sorted(flags)
    return result


def review_route(target, extraction, *, discovery=None, conflicts=()):
    """Prioritize source review only. No route authorizes accepting a value.

    Pass any conflicting facts from the independent reading in conflicts.
    A new vintage never inherits its parent's ABV. A multi-page or split
    sheet still needs the original even when the text yields no numbers.
    """
    if not extraction.get("review_only") or not extraction.get("evidence_id"):
        raise ValueError("Expected a review-only technical sheet")
    flags = set(extraction["flags"])
    risks = flags.intersection(
        {
            "edition_review",
            "page_title",
            "product_heading",
            "page_review",
            "multiple_sections",
            "harvest_review",
            "layout",
            "columns",
            "blend_columns",
            "abv_review",
            "abv_conflict",
            "proof_review",
            "polishing_review",
            "producer_review",
            "blend_conflict",
            "aging_stages",
            "vessel_conflict",
        }
    )
    if discovery is not None:
        if (
            target.get("candidate_id")
            and target["candidate_id"] != discovery["candidate_id"]
        ):
            raise ValueError("Different discovery candidate")
        parent = target.get("parent_id") or target.get("id")
        if set(discovery["catalog_ids"]) != ({parent} if parent else set()):
            risks.add("competing_identity")
        if discovery.get("target_id") and discovery["target_id"] != target.get("id"):
            risks.add("competing_identity")
        if target.get("vintage_year") != discovery.get("vintage_year"):
            risks.add("vintage_conflict")
        if "producer" in discovery["issues"] and target.get("id"):
            risks.add("producer")
    if strength_mismatch(target, {"evidence": [extraction]}):
        risks.add("abv_conflict")
    risks.update(conflicts)
    year = extraction.get("vintage_year")
    if target["category"] == "wine":
        if year != target.get("vintage_year") and not risks - {"abv_conflict"}:
            # Different or absent vintage: the two ABVs are not comparable.
            # Verify on the label before interpreting the apparent difference.
            return {"route": "visual", "checks": ["vintage_review"]}
        if year and year != target.get("vintage_year"):
            risks.add("vintage_conflict")
        if (
            year
            and "identity_review" in flags
            and extraction.get("abv_percent") is None
            and extraction.get("label_abv_percent") is None
            and target.get("abv") is not None
        ):
            risks.add("identity_and_strength")
    if risks:
        return {"route": "sol", "checks": sorted(risks)}
    if target["category"] == "wine" and (not year or "vintage_review" in flags):
        return {"route": "visual", "checks": ["vintage_review"]}
    return {"route": "reader", "checks": sorted(flags)}


def extract_batch(pairs):
    """Convert adjacent repeats of a PDF once. Check each target independently."""
    seen = set()
    previous_pdf = previous_text = None
    for pair in pairs:
        case = pair["case"]
        if type(case) is not int or case <= 0 or case in seen:
            raise ValueError("Duplicate or invalid sheet case")
        seen.add(case)
        target = pair["target"]
        item = target.get("id") or target.get("candidate_id")
        if not item or bool(target.get("id")) == bool(target.get("candidate_id")):
            raise ValueError("Expected exactly one target")
        doc = pair["document"]
        layout = pair["layout"]
        if isinstance(doc, bytes) and layout == "wine_pdf":
            if doc != previous_pdf:
                previous_pdf, previous_text = doc, pdf_text(doc)
            doc = previous_text
        yield {
            "case": case,
            "layout": layout,
            "target_id": item,
            "extraction": extract(doc, layout, target),
        }


@cache
def sense_aliases():
    """Only distinctive aliases can identify another sheet for re-reading."""
    aliases = {}
    for row, kind, *_ in project.senses(project.load()):
        if kind != "aroma":
            continue
        for term in (row["ko"], *row.get("aliases", [])):
            name = key(term)
            if len(name) >= 3 and aliases.setdefault(name, row["ko"]) != row["ko"]:
                aliases[name] = None
    return {name: term for name, term in aliases.items() if term}


def cross_sheet_checks(sheets, proposed, notes):
    """Flag an expression seen only on other sheets in the proposed section.

    All mappings are keyed by case. Compare reader proposals against
    independent extractions. Use the original tasting section in memory
    to rule out local mentions. Missing matches never authorize deletion.
    """
    if sheets.keys() != proposed.keys() or sheets.keys() != notes.keys():
        raise ValueError("Mismatched batch of sheets and readings")
    aliases = sense_aliases()
    terms, pattern = expressions()
    owners = {}
    for case, sheet in sheets.items():
        for obs in sheet.get("observations", ()):
            label = key(obs["expression"])
            label = aliases.get(label, obs["expression"])
            owners.setdefault((obs["section"], label), set()).add(case)
    checks = []
    for case, items in proposed.items():
        local = {key(terms[m[0]]) for m in pattern.finditer(notes[case].lower())}
        local.update(key(aliases[k]) for k in list(local) if k in aliases)
        for row in items:
            section = row["section"]
            if not section:
                continue
            phrase = key(row["expression"])
            # Prefer a longer equivalent, e.g. a specific type of berry.
            if any(
                term in phrase or phrase in term for term in local if len(term) >= 3
            ):
                continue
            candidates = [alias for alias in aliases if alias in phrase]
            if not candidates:
                continue
            label = aliases[max(candidates, key=len)]
            if key(label) in local:
                continue
            peers = owners.get((section, label), set())
            if not peers or case in peers:
                continue
            other = sorted(
                n
                for n in peers
                if sheets[n]["evidence_id"] != sheets[case]["evidence_id"]
            )
            if other:
                checks.append(
                    {
                        "case": case,
                        "section": section,
                        "expression": row["expression"],
                        "compare": other,
                    }
                )
    return checks
