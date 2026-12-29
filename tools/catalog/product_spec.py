"""Read labelled cells on a single JP sake or Korean product detail for review."""

from __future__ import annotations

import re
import unicodedata
from collections import defaultdict
from decimal import Decimal
from html.parser import HTMLParser

from tools.catalog.discovery import key
from tools.catalog.inventory import MAX_BYTES
from tools.catalog.normalization.abv import AlcoholStrength
from tools.catalog.support import stable_database_uuid

LAYOUTS = {
    "jp_sake_detail": ("sake", "JP", "p-productDetail__text", "p-productDetail__name"),
    "kr_drink_detail": ("korean_traditional", "KR", "product-view", "subject"),
}
VOID = {
    "area",
    "base",
    "br",
    "col",
    "embed",
    "hr",
    "img",
    "input",
    "link",
    "meta",
    "param",
    "source",
    "track",
    "wbr",
}


def clean(value):
    value = unicodedata.normalize("NFKC", value).replace("\u200b", "")
    return " ".join(value.split())


def sake_strength(cell):
    """Read a single alcohol cell. The upper bound in 未満 is exclusive."""
    text = clean(cell).replace(" ", "")
    value = r"(\d{1,3}(?:\.\d+)?)"
    if (single := re.fullmatch(value + "[度%]", text)) and 0 < (
        abv := float(single[1])
    ) <= 100:
        return {"abv_percent": abv}
    if bounds := re.fullmatch(value + r"[度%]以上" + value + "[度%]未満", text):
        low, high = map(float, bounds.groups())
        if 0 < low < high <= 100:
            return {
                "abv_min_percent": low,
                "abv_max_percent": high,
                "upper_exclusive": True,
            }
    return {}


def sake_polishing(cell):
    """Preserve explicit rice roles even if both percentages are equal."""
    text = clean(cell).replace(" ", "").replace("麴", "麹").replace("こうじ米", "麹米")
    pct = r"(\d{1,3}(?:\.\d+)?)%"
    if single := re.fullmatch(pct, text):
        return float(single[1]) if 0 < float(single[1]) <= 100 else None
    role = r"(麹米|掛米):?((?:(?!麹米|掛米)[ぁ-んァ-ヺー一-鿿])*)" + pct
    pair = re.fullmatch(role + "[、,]?" + role, text)
    if not pair or pair[1] == pair[4]:
        return None
    values = {}
    for i in (1, 4):
        if not 0 < (rate := float(pair[i + 2])) <= 100:
            return None
        values["koji" if pair[i] == "麹米" else "kake"] = rate
    return values


def us_bottling(cell, *, heading=None):
    """Compare an isolated US bottling line to the same release's heading.

    A differing header remains a review request, even for apparent rounding.
    Never scan the whole description for proof or use a catalog fallback.
    """
    number = r"(\d{1,3}(?:\.\d+)?)"
    row = re.fullmatch(
        rf"(?:bottling strength\s*:?\s*)?{number}\s*proof"
        rf"(?:\s*\(\s*{number}\s*%\s*(?:abv|alcohol by volume)\s*\))?",
        clean(cell),
        re.IGNORECASE,
    )
    if not row:
        return {"flags": ["abv_review"]}
    proof = Decimal(row[1])
    abv = proof / 2
    result = {"proof": float(proof), "flags": []}
    if row[2]:
        result["bottling_abv"] = float(row[2])
    if heading is not None:
        label = re.fullmatch(
            rf"{number}\s*%\s*(?:alc\.?/vol|abv)?", clean(heading), re.IGNORECASE
        )
        if not label:
            return {**result, "flags": ["abv_review"]}
        result["heading_abv"] = float(label[1])
        if Decimal(label[1]) != abv:
            result["flags"].append("abv_conflict")
    if not 0 < abv <= 100 or row[2] and Decimal(row[2]) != abv:
        result["flags"].append("proof_review")
    if not result["flags"]:
        result["abv_percent"] = float(abv)
    return result


def top_ingredients(text):
    """Return only outer names. Ingredient components do not stand alone."""
    pairs = {"(": ")", "[": "]", "{": "}"}
    expected = []
    parts = []
    names = []
    for char in text + ",":
        if char in pairs:
            expected.append(pairs[char])
        elif char in pairs.values():
            if not expected or expected.pop() != char:
                return []
        elif not expected:
            if char in ",、":
                name = "".join(parts).strip()
                name = re.sub(r"\s*\d+(?:\.\d+)?\s*%$", "", name).strip()
                name = re.sub(r"(?:^|\s+)밀\s*함유$", "", name)
                if name and not name.endswith("함유"):
                    names.append(name)
                parts = []
            else:
                parts.append(char)
    return [] if expected else names


class ProductSpec(HTMLParser):
    """Keep each label paired with its own row and ignore neighbouring products."""

    def __init__(self, layout):
        super().__init__()
        self.category, self.country, self.root, self.heading = LAYOUTS[layout]
        self.stack = []
        self.count = 0
        self.columns = []
        self.cells = defaultdict(list)
        self.flags = set()

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        classes = (attrs.get("class") or "").split()
        if tag in VOID:
            if tag == "br":
                self.handle_data(" ")
            return
        context = self.stack[-1][1] if self.stack else ""
        if (
            context == "hidden"
            or tag
            in {"script", "style", "template", "noscript", "nav", "footer", "svg"}
            or "hidden" in attrs
            or attrs.get("aria-hidden") == "true"
            or re.search(r"display\s*:\s*none", attrs.get("style") or "", re.IGNORECASE)
        ):
            context = "hidden"
        elif tag == "div" and self.root in classes:
            self.count += 1
            context = "detail"
        elif context == "detail":
            if self.heading in classes and tag in {"dt", "h2"}:
                context = "heading"
            elif (
                self.category == "sake"
                and tag == "div"
                and "p-productDetail__spec" in classes
            ):
                context = "spec"
            elif self.category == "korean_traditional":
                if tag == "ul" and "info-list" in classes:
                    context = "info"
                if tag == "dd" and "place" in classes:
                    context = "place"
        elif (context == "spec" and tag == "tr") or (
            context in {"place", "info"} and tag == "li"
        ):
            context = "row"
        if len(self.stack) > 128:
            raise ValueError("Excessive HTML nesting")
        self.stack.append((tag, context, [] if context in {"heading", "row"} else None))

    def handle_data(self, data):
        if self.stack and self.stack[-1][1] != "hidden":
            for _, _, parts in reversed(self.stack):
                if parts is None:
                    break
                parts.append(data)

    def handle_endtag(self, tag):
        if not self.stack or tag in VOID:
            return
        if self.stack[-1][0] != tag:
            if self.stack[-1][1] not in ("", "hidden"):
                self.flags.add("layout")
            # Optional list end tags in navigation should not hide the product.
            for i in range(len(self.stack) - 2, -1, -1):
                if self.stack[i][0] == tag:
                    del self.stack[i:]
                    break
            return
        _, ctx, parts = self.stack.pop()
        parent = self.stack[-1][1] if self.stack else ""
        if ctx == "heading" and parent == "detail":
            self.cells["title"].append(clean("".join(parts)))
        if ctx == "row" and parent in {"spec", "place", "info"}:
            expected = ["th", "td"] if parent == "spec" else ["strong", "span"]
            if [tag for tag, _ in self.columns] == expected:
                label = self.columns[0][1].replace(" ", "").replace("麴", "麹")
                if parent != "place" or label == "양조장명":
                    self.cells[label].append(self.columns[1][1])
            elif parent != "place":
                self.flags.add("layout")
            self.columns = []
        elif ctx == "row" and tag in {"th", "td", "strong", "span"}:
            self.columns.append((tag, clean("".join(parts))))

    def one(self, label):
        cells = self.cells[label]
        if len(cells) > 1:
            self.flags.add("layout")
        return cells[0] if len(cells) == 1 else ""

    def percentage(self, label, flag):
        text = self.one(label)
        match = re.fullmatch(r"(\d{1,3}(?:\.\d+)?)\s*%", text)
        if match and 0 < float(match[1]) <= 100:
            return float(match[1])
        if text or len(self.cells[label]) > 1:
            self.flags.add(flag)
        return None

    def sake(self):
        values = {}
        label = "原料米(精米歩合)" if self.cells["原料米(精米歩合)"] else "精米歩合"
        if label != "精米歩合" and self.cells["精米歩合"]:
            self.flags.add("layout")
        raw = self.one(label)
        if pct := sake_polishing(raw):
            values["rice_polishing_percent"] = pct
        elif raw:
            self.flags.add("polishing_review")
        for label, role in (("麹米", "koji"), ("掛米", "kake")):
            text = self.one(label)
            if not text:
                continue
            varieties = []
            for part in re.split("[、,]", text):
                name = re.sub(r"(?:他|ほか|など)$", "", part).strip()
                if not name:
                    continue
                if not re.fullmatch(r"[ぁ-んァ-ヺー一-鿿]{2,20}", name):
                    self.flags.add("rice_review")
                    continue
                varieties.append(name)
            if varieties:
                values[role] = varieties
            if re.search(r"他|ほか|など", text):
                self.flags.add("partial_rice")
        for label, field in (("日本酒度", "sake_meter_value"), ("酸度", "acidity")):
            text = self.one(label).replace("−", "-")
            if re.fullmatch(r"[+-]?\d+(?:\.\d+)?", text) or text == "±0":
                values[field] = float(text.replace("±", ""))
            elif text:
                self.flags.add("metric_review")
        return values

    def traditional(self):
        values = {}
        for label, field in (("양조장명", "producer_ko"), ("종류", "drink_type")):
            if text := self.one(label):
                values[field] = text
        # Parentheses can describe the rice mix or an allergen. Never
        # assign these percentages to the whole drink.
        text = self.one("원재료")
        if text:
            if "%" in text:
                self.flags.add("ingredient_shares")
            names = top_ingredients(text)
            if names:
                values["ingredients"] = names
            else:
                self.flags.add("ingredient_review")
        return values


def extract_spec(document, layout, target):
    if not isinstance(document, str) or len(document) > MAX_BYTES:
        raise ValueError("Expected bounded decoded HTML")
    doc = ProductSpec(layout)
    if (target["category"], target.get("country")) != (doc.category, doc.country):
        raise ValueError("Unexpected category or country")
    doc.feed(document)
    doc.close()
    result = {
        "review_only": True,
        "evidence_id": stable_database_uuid("sheet", layout + "\n" + document),
    }
    if doc.count != 1 or not (title := doc.one("title")):
        return {**result, "flags": ["product_heading"]}
    if "layout" in doc.flags or any(
        ctx not in {"", "hidden"} for _, ctx, _ in doc.stack
    ):
        return {**result, "flags": ["layout"]}
    result["listed_name"] = title
    if not key(title) or key(title) not in {
        key(target.get(k)) for k in ("name_ko", "name_en", "listed_name")
    }:
        doc.flags.add("identity_review")
    sake = doc.category == "sake"
    result.update(doc.sake() if sake else doc.traditional())
    if not sake and (
        not result.get("producer_ko")
        or target.get("producer_ko")
        and key(target["producer_ko"]) != key(result["producer_ko"])
    ):
        doc.flags.add("producer_review")
    if sake:
        if doc.cells["アルコール度"] and doc.cells["アルコール分"]:
            doc.flags.add("layout")
        label = "アルコール度" if doc.cells["アルコール度"] else "アルコール分"
        result.update(sake_strength(doc.one(label)))
    elif abv := doc.percentage("알콜도수", "abv_review"):
        result["abv_percent"] = abv
    if abv := result.get("abv_percent"):
        if target.get("abv") is not None and target["abv"] != abv:
            doc.flags.add("abv_conflict")
    elif result.get("upper_exclusive"):
        doc.flags.add("strength_range")
        strength = AlcoholStrength.from_fields(result)
        if target.get("abv") is not None and not strength.contains(target["abv"]):
            doc.flags.add("abv_conflict")
    else:
        doc.flags.add("abv_review")
    if "layout" in doc.flags:
        return {
            "review_only": True,
            "evidence_id": result["evidence_id"],
            "flags": sorted(doc.flags),
        }
    result["flags"] = sorted(doc.flags)
    return result
