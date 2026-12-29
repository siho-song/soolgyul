"""등록 검수에서 쓰는 상품명 순서. 원문에 있는 구분어만 옮긴다.

일반 위스키는 브랜드 → 연산 → 라인 → 캐스크·피니시·에디션·배치 → 증류 연도.
독립 병입은 증류소 → 증류 연도 → 연산 → 병입자 → 시리즈. 병입자·코드는 라벨로 확인한다.
와인은 생산자 또는 브랜드 → 큐베 → 산지·품종 → 등급·구분색. 빈티지는 연도별 이름에만 붙인다.
사케는 브랜드 → 라인 → 등급 → 특수 표기 → 쌀·정미보합. 닷사이 23 같은 상품명 숫자는 그대로 둔다.
전통주는 상품명 → 라인·맛 → 제품을 가르는 도수. 실제 라인 이름의 숫자와 위치가 우선한다.
"""
from __future__ import annotations

import json
from pathlib import Path
import re

from tools.catalog.discovery import PACK, VOLUME, YEAR

# Reuse the wfmt name review's bilingual brand boundaries, cross-checked against
# published Korean/English titles at two or more ages. A legal producer may differ.
_BRANDS = json.loads(Path(__file__).with_name("whisky_brand_names.json").read_text(encoding="utf-8"))
_BRAND = re.compile(r"^(?:" + "|".join(map(re.escape, _BRANDS)) + r")(?= |\d)")
_AGE_KO = re.compile(r"(?<![\d.#/-])([1-9]\d?)\s*년(?:산)?(?= |$)")
_AGE_EN = re.compile(r"(?<!\S)(?:aged +)?([1-9]\d?)\s*(?:years?(?: old)?|yo|yrs? old)(?= |$)", re.I)
_SPECIAL = re.compile(
    r"\b(?:SMWS|IB|Gordon & MacPhail|Signatory|Wilson & Morgan|Cadenhead'?s?|bottled by|"
    r"independent bottling|anniversary|finished for|aged for)\b|독립\s*병입|시그나토리|"
    r"고든 앤 맥페일|윌슨 앤 모건|주년|추가 숙성|개월|\d+\s*[-/~–]\s*\d+", re.I
)
_CS = re.compile(r"(?<!\S)CS(?!\S)")


def without_volume(text):
    """Strip one separate trailing bottle size. Preserve packs, codes, strength and numeric names."""
    matches = list(VOLUME.finditer(text))
    if len(matches) != 1 or PACK.search(text):
        return text
    before, after = text[:matches[0].start()], text[matches[0].end():]
    if before.endswith("(") and after == ")":
        before = before[:-1]
    elif after or not before.endswith(" "):
        return text
    base = before.rstrip().removesuffix("/").removesuffix(",").rstrip()
    if not base or re.search(r"(?:\d\s*[×xX*]|[-+/#])$", base):
        return text
    return base


def whisky_age_marks(ko, en):
    """Find one explicit age per supplied title. Do not infer facts from bare numbers."""
    if _SPECIAL.search(ko + " " + en):
        return None, None
    matches = list(_AGE_KO.finditer(ko))
    if len(matches) != 1:
        return None, None
    if not en:
        return matches[0], None
    english = list(_AGE_EN.finditer(en))
    if len(english) != 1 or english[0][1] != matches[0][1]:
        return None, None
    return matches[0], english[0]


def _whisky_age(ko, en, age):
    brand = _BRAND.match(ko)
    if not brand or YEAR.search(ko + " " + en):
        return ko, en
    kr, eng = whisky_age_marks(ko, en)
    if not kr or (not en and not age and kr[0].endswith("산")):
        return ko, en
    number = kr[1]
    if age is not None and (type(age) is not int or age != int(number)):
        return ko, en
    if re.search(r"\d|#|[(/-]$", ko[brand.end():kr.start()].rstrip()):
        return ko, en
    if eng:
        prefix = re.match(r"(?:The )?" + re.escape(_BRANDS[brand[0]]) + r" ", en.replace("’", "'"), re.I)
        if not prefix:
            return ko, en
        if re.search(r"\d|#|[(/-]$", en[prefix.end():eng.start()].rstrip()):
            return ko, en
        en = " ".join((en[:prefix.end()] + number + " Year Old " +
                       en[prefix.end():eng.start()] + en[eng.end():]).split())
    ko = " ".join((brand[0] + " " + number + "년 " + ko[brand.end():kr.start()] + ko[kr.end():]).split())
    return ko, en


# Only swap adjacent known process and grade phrases, never a brand or line.
_SAKE_KO = re.compile(
    r" ((?:(?:무로카|나마겐슈|나마자케|나마|겐슈|[기키]모토|야마하이|니고리|히야오로시|아라바시리|오리가라미) )+)"
    r"((?:토쿠베츠 )?(?:준마이(?: (?:다이)?긴죠)?|(?:다이)?긴죠|혼죠조))(?= |$)"
)
_SAKE_EN = re.compile(
    r" ((?:(?:Muroka|Nama|Namazake|Genshu|Kimoto|Yamahai|Nigori|Hiyaoroshi|Arabashiri|Origarami) )+)"
    r"((?:Tokubetsu )?(?:Junmai(?: (?:Dai)?Ginjo)?|(?:Dai)?Ginjo|Honjozo))(?= |$)", re.I
)
_GRADE_SPELLINGS = {
    "jyunmai": "Junmai", "junmaishu": "Junmai", "ginjyo": "Ginjo", "ginjou": "Ginjo",
    "daiginjyo": "Daiginjo", "honjyozo": "Honjozo", "junmaidaiginjo": "Junmai Daiginjo",
}
_GRADE_WORD = re.compile(r"\b(?:" + "|".join(_GRADE_SPELLINGS) + r")\b", re.I)


def ordered_titles(category, ko, en, age=None):
    """Format already identified words. Leave ambiguous identities to registration review."""
    if category == "whisky":
        # Expand the whisky abbreviation only when the other title corroborates it.
        if _CS.search(ko) and (_CS.search(en) or re.search(r"\bcask strength\b", en, re.I)):
            ko = _CS.sub("캐스크 스트렝스", ko)
        if "캐스크 스트렝스" in ko:
            en = _CS.sub("Cask Strength", en)
        return _whisky_age(ko, en, age)
    if category == "sake":
        en = _GRADE_WORD.sub(lambda m: _GRADE_SPELLINGS[m[0].lower()], en)

        def swap(m):
            return f" {m[2]} {m[1].rstrip()}"

        return _SAKE_KO.sub(swap, ko), _SAKE_EN.sub(swap, en)
    if category == "wine":
        # Do not expand a bare number or infer a colour, region or classification.
        ko = re.sub(r"(?<!\S)1er (?:Cru|크뤼)(?!\S)", "프리미에 크뤼", ko, flags=re.I)
        en = re.sub(r"(?<!\S)1er\. Cru(?!\S)", "1er Cru", en, flags=re.I)
    return ko, en
