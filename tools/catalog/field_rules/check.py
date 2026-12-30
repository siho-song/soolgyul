"""상품 필드 규칙 점검기.

로컬 작업본의 상품과 감각 정보를 점검한다. 이름 표기 후보는 수집 후 따로 확인한다.

    python -m tools.catalog.field_rules.check                 # 요약 표
    python -m tools.catalog.field_rules.check --rule I2       # 한 규칙의 행 목록
    python -m tools.catalog.field_rules.check --review        # 상품별 재검수 사유
    python -m tools.catalog.field_rules.check --formatting    # 이름 표기 정제 후보
    python -m tools.catalog.field_rules.check --write         # 보고서와 CSV 저장
    python -m tools.catalog.field_rules.check --candidates    # 통일표에 없는 표기 후보

동명 상품 및 빈티지·연산 불일치는 수집 단계에서도 확인한다. 이 도구는 상품을 수정하지 않는다.
"""
from __future__ import annotations

import argparse
import collections
import csv
import datetime
import itertools
import json
import re
import unicodedata
from dataclasses import dataclass
from dataclasses import field as dataclass_field
from pathlib import Path

from tools.catalog.dictionary import item_facts
from tools.catalog.dictionary import project as dictionary
from tools.catalog.enrichment.assignments import (
    AssignmentRegistry, FIELDS, KINDS, MAX_KEYS, assignment_registry,
)
from tools.catalog.local_rows import load_rows
from tools.catalog.field_rules.making_evidence import percent
from tools.catalog.normalization.sensory_service_vocabulary import project_service_terms
from tools.catalog.sensory.level_source_grades import DISPLAY, LEVELS, stored_grade, valid_level
from tools.catalog.normalization.abv import ABV_FIELDS, ABV_MAX, bounds
from tools.catalog.normalization.name_order import ordered_titles, whisky_age_marks
from tools.catalog.normalization.names import SPELLINGS, replacements

from tools.catalog.evidence_store import project_root

ROOT = Path(__file__).resolve().parents[3]
DEFAULT_DB = project_root() / "manual-import/fill-work/rows.sqlite3"
DEFAULT_OUT = ROOT / "manual-import/fill-work/field-rules"

TAG_FIELDS = ("aroma_tags", "palate_tags", "finish_tags")
SPARKLING_STYLES = {"sparkling_wine"}


@dataclass(frozen=True)
class Rule:
    id: str
    group: str
    kind: str  # 위반 | 보강 | 재검수 | 정제
    title: str
    fix: str


RULES = [
    # 상품 식별과 표시용 문구는 서로 다른 시점에 확인한다.
    Rule("I6", "식별·검색", "위반", "공개 상품의 이름은 비어 있지 않고 이름 필드는 문자열이다",
         "원문과 입력 형식을 확인한다. 영문 이름은 없어도 된다"),
    Rule("I8", "식별·검색", "재검수", "같은 주종과 연도에서 생산자와 한글 상품명이 겹치면 같은 술인지 확인한다",
         "도수 차이만으로 나누거나 이름만으로 합치지 않는다. 라벨과 출시 사양을 대조한다"),
    Rule("I9", "식별·검색", "재검수", "이름 속 빈티지·연산과 상품 정보가 일치한다",
         "상품과 출시분을 확인한다. 이름의 숫자로 빈티지나 연산을 채우지 않는다"),
    Rule("I1", "이름 표기", "정제", "한글 이름의 공백·한글·전각 문자", "상표의 원래 표기를 확인한다"),
    Rule("I2", "이름 표기", "정제", "한글 이름의 쉼표", "숫자나 고유명사의 일부인지 확인한다"),
    Rule("I3", "이름 표기", "정제", "이름 속 용량과 숫자 단위", "원문을 보존한다. %나 도를 실제 도수로 간주하지 않는다"),
    Rule("I4", "이름 표기", "정제", "외래어 표기 통일 후보", "원어가 같은지 확인하고 원래 검색어를 보존한다"),
    Rule("I5", "이름 표기", "정제", "영문 이름의 한글·공백", "라벨의 표기를 확인한다"),
    Rule("I10", "이름 표기", "정제", "머리글자 뒤 띄어쓰기", "상표의 원래 표기를 확인한다"),
    Rule("I11", "이름 표기", "정제", "같은 생산자 제품의 띄어쓰기 차이", "제품군과 상표 표기를 대조한다"),
    Rule("I12", "이름 표기", "정제", "한글·영문 이름의 에디션·향 표기 차이", "출시명과 구별되는 단어를 임의로 지우지 않는다"),
    Rule("I13", "이름 표기", "정제", "영문 이름의 구두점·대소문자", "숫자와 약자, 고유 상표를 보존한다"),
    Rule("I14", "이름 표기", "정제", "주종별 상품명 순서와 등급 표기",
         "기존 라인명과 독립 병입 여부를 확인한다. 원문과 출시 구분어를 보존한다"),
    # 분류
    Rule("C1", "분류", "위반", "style_key는 사전에 있고 주종과 맞는다", "사전의 키로 바꾼다"),
    Rule("C2", "분류", "위반", "원료·공정·분류 항목이 주종과 사전에 맞는다",
         "수집 원문을 보존하고 해당 주종의 사전 키와 적용 범위를 확인한다"),
    Rule("C3", "분류", "위반", "키 배열 안에 같은 키가 두 번 없다", "같은 표기의 중복인지 다른 표기가 같은 사전 항목으로 연결된 것인지 확인한다"),
    Rule("C4", "분류", "재검수", "와인 품종 목록과 배합 비율이 서로 맞는다",
         "같은 제품과 빈티지의 자료를 확인한다. 누락된 비율은 임의로 채우지 않는다"),
    Rule("C5", "분류", "재검수", "와인 빈티지는 연도가 없는 대표 와인에 연결하고 생산자와 스타일을 대조한다",
         "상품과 빈티지의 연결을 확인한다. 한쪽의 정보로 다른 쪽을 덮어쓰지 않는다"),
    Rule("C6", "분류", "재검수", "와인 품종은 사전의 품종이나 별칭으로 연결된다",
         "원문과 품종 사전을 대조한다. 사전에 없는 품종을 지우거나 다른 품종으로 추정하지 않는다"),
    Rule("C7", "분류", "재검수", "제조 공정별 비율과 기간이 해당 공정에 연결되고 범위가 유효하다",
         "원문에서 공정 이름과 단위를 확인한다. 순차 공정의 비율을 합치지 않는다"),
    # 숫자
    Rule("N1", "숫자", "위반", "도수는 0~80 안의 단일값 또는 하한이 상한보다 작은 범위다", "같은 출시분의 도수 표기를 확인한다"),
    Rule("N2", "숫자", "보강", "도수가 있으면 출처(abv_source)가 있다", "출처를 적는다"),
    Rule("N3", "숫자", "위반", "빈티지 1900~올해, 연산 1~100 정수", "값을 다시 본다"),
    Rule("N4", "숫자", "위반", "국가는 ISO 두 글자 대문자다", "국가를 채우거나 형식을 맞춘다"),
    Rule("N5", "식별·검색", "보강", "생산자 미확인", "생산자 확인 후 연결한다"),
    Rule("G1", "분류", "보강", "세부 분류 미확인", "종류를 확인할 때까지 비워 둔다"),
    Rule("G2", "분류", "보강", "국가 미확인", "원산지를 확인할 때까지 비워 둔다"),
    Rule("N6", "숫자", "재검수", "산지를 국가 표시 및 대표 와인의 산지와 대조한다",
         "산지와 국가가 가리키는 범위를 확인한다. 생산지와 제품의 원산지 표기가 다를 수 있다"),
    Rule("N7", "숫자", "재검수", "도수의 적용 범위가 확인되지 않았다", "제품과 출시분을 대조할 때까지 기존 값을 보존한다"),
    Rule("N8", "숫자", "위반", "가격과 기준 연도, 추정 여부가 맞는다", "가격과 연도를 함께 확인한다"),
    Rule("N9", "숫자", "위반", "음용 온도 하한과 상한이 유효하다", "단위와 양 끝을 확인한다"),
    Rule("N10", "숫자", "위반", "정미율은 0 초과 100 이하로 소수 첫째 자리까지 저장한다", "원문과 정밀도를 확인한다"),
    Rule("N11", "분류", "위반", "국내 판매 확인 표시는 참 또는 거짓이다", "판매를 확인한 경우에만 참으로 둔다"),
    # 감각
    Rule("S1", "감각", "재검수", "감각 수치는 1~5이고 수집과 추정 구분이 있다", "수집값을 보존하고 근거가 확인되면 구분을 적는다"),
    Rule("S2", "감각", "위반", "향·맛·끝맛 태그가 저장 사전과 사용 구간에 맞는다",
         "원문을 유지하고 사전 연결 및 향·맛·끝맛 구간을 확인한다"),
    Rule("S3", "감각", "재검수", "스파클링 이외 와인에 탄산이 기록되면 확인한다", "발포 여부와 분류를 대조하고 확인 전에는 값을 보존한다"),
]
RULE_BY_ID = {r.id: r for r in RULES}

FIELD_RULES = ("I6", "C2", "C3", "N8", "N9", "N10", "N11", "S1", "S2", "S3")

# 위반이 아니라 수집으로 채울 빈칸. 4번(수집 우선순위)의 입력이다.
GAPS = [
    ("abv_percent", "도수"), ("country_code", "국가"),
    ("name_en", "영문 이름"), ("region_key", "산지"), ("grape_variety_keys", "포도 품종(와인)"),
    ("aroma_tags", "향 태그"),
]


def product_name(item: dict) -> str:
    """A usable lookup name without changing either stored spelling."""
    for key in ("name_ko", "name_en"):
        value = item.get(key)
        if isinstance(value, str) and value.strip():
            return value.strip()
    return ""


def norm(text: str | None) -> str:
    text = unicodedata.normalize("NFKC", text or "").lower()
    return re.sub(r"[^0-9a-z가-힣]+", "", text)


@dataclass
class Vocab:
    assignments: AssignmentRegistry
    grapes: set[str]
    ingredients: set[str]
    processes: set[str]
    descriptors: dict[str, frozenset[str]]
    source_terms: set[str]
    regions: set[str]
    region_countries: dict[str, str]
    region_paths: dict[str, tuple[str, ...]]
    region_drinks: dict[str, list[str]]
    spellings: dict[str, list[str]]
    ignored_tokens: set[str]

    @classmethod
    def load(cls) -> Vocab:
        registry = assignment_registry()
        tree = dictionary.load()
        region_countries, region_paths = {}, {}
        for node, parent in dictionary.places(tree):
            region_paths[node["key"]] = (*region_paths.get(parent, ()), node["key"])
            region_countries[node["key"]] = region_countries[parent] if parent else node["key"].upper()
        spellings = json.loads(SPELLINGS.read_text(encoding="utf-8"))
        return cls(
            assignments=registry,
            grapes={g["key"] for g in tree["drinks"]["wine"]["grapes"]} | set(item_facts.grape_groups()),
            ingredients={k for kind, k in registry.terms if kind in KINDS["ingredient_keys"]},
            processes={k for kind, k in registry.terms if kind in KINDS["production_process_keys"]},
            source_terms={w["key"] for w, *_ in dictionary.senses(tree)}
            | {f["key"] for f in tree["senses"]["families"]},
            descriptors={r["term_key"]: frozenset(r["applicable_sections"]) for r in project_service_terms(local=True)},
            regions=set(region_countries),
            region_countries=region_countries,
            region_paths=region_paths,
            region_drinks=dictionary.place_drinks(tree),
            spellings={k: v for k, v in spellings.items() if not k.startswith("_")},
            ignored_tokens=set(spellings.get("_ignore", [])),
        )


@dataclass
class Report:
    rows: int = 0
    vintage_rows: int = 0
    has_abv_source_column: bool = True
    hits: dict[str, list[tuple[str, str, str]]] = dataclass_field(default_factory=lambda: collections.defaultdict(list))
    field_hits: dict = dataclass_field(default_factory=dict)
    gaps: collections.Counter = dataclass_field(default_factory=collections.Counter)
    gap_base: collections.Counter = dataclass_field(default_factory=collections.Counter)
    spelling: collections.Counter = dataclass_field(default_factory=collections.Counter)

    def hit(self, rule: str, item: dict, detail: str = "", *, field: str | None = None) -> None:
        if field:
            self.field_hits.setdefault(item["id"], {}).setdefault(rule, {}).setdefault(field, []).append(detail)
        if item.get("publish_status") == "vintage":
            detail = f"빈티지 {item.get('vintage_year')} (연결 상품 {item.get('wine_item_id')}) {detail}"
        name = item.get("name_ko")
        self.hits[rule].append((item["id"], name if isinstance(name, str) else "", detail))

    def count(self, rule: str) -> int:
        return len({i for i, _, _ in self.hits.get(rule, [])})

    def review_items(self, *, include_gaps=False) -> dict[str, list[str]]:
        return self._items(("재검수", "위반", "보강") if include_gaps else ("재검수", "위반"))

    def formatting_items(self) -> dict[str, list[str]]:
        return self._items(("정제",))

    def _items(self, kinds: tuple[str, ...]) -> dict[str, list[str]]:
        items: dict[str, list[str]] = {}
        for rule in sorted(RULES, key=lambda r: r.kind != "재검수"):
            if rule.kind not in kinds:
                continue
            for id_, name, detail in self.hits.get(rule.id, []):
                items.setdefault(id_, []).append(f"{rule.id} {name} {detail or rule.title}")
        return items


# 전통주는 도수가 이름의 일부다 (화요 41, 밀담 24도). 무알코올 '0%'도 이름이다. (2026-10-26)
ABV_IN_NAME_KINDS = {"korean_traditional"}
ABV_IN_NAME_COUNTRIES = {"KR", "CN", "TW"}  # 한국·중국 술은 분류와 관계없이 도수가 이름의 일부다
FLAVOR_WORDS = {"사과": "apple", "청사과": "(green )?apple", "배": "pear", "페어": "pear", "매실": "plum", "피치": "peach", "복숭아": "peach", "애플": "apple",
                "라즈베리": "raspberr", "망고": "mango", "시트론": "citron", "라무네": "ramune", "상그리아": "sangria", "멜론": "melon", "블루베리": "blueberr", "레몬": "lemon",
                "자몽": "grapefruit", "포도": "grape", "딸기": "strawberr", "라임": "lime", "오렌지": "orange", "체리": "cherr", "바닐라": "vanilla", "유자": "yuja|yuzu|citron"}
ABV_SUFFIX = re.compile(r"\s*(?<![\d.])\d{1,2}(\.\d)?\s*(%|도)(?=\s|$)")


def abv_siblings(rows) -> collections.Counter:
    """(생산자, 도수를 뗀 이름)별 상품 수. 2 이상이면 '홍성 이과두주 56도/42도'처럼 도수가 이름의 구분자다."""
    c: collections.Counter = collections.Counter()
    for row in rows:
        it = row["item"]
        if it.get("publish_status") != "published" or not isinstance(it.get("name_ko"), str):
            continue
        c[(it.get("producer_key"), norm(ABV_SUFFIX.sub("", it.get("name_ko") or "")))] += 1
    return c


def check_facts(row: dict, vocab: Vocab, this_year: int, rep: Report) -> None:
    """검색 화면에 따로 나오지 않는 빈티지도 판정에 쓰는 값은 함께 검사한다."""
    it = row["item"]
    ck = (it.get("category") or {}).get("category_key")
    sk = it.get("style_key")
    published = it["publish_status"] == "published"
    wine = ck == "wine" or it["publish_status"] == "vintage"
    if sk is None and published:
        rep.hit("G1", it)
    terms = {k: it[k] for k in FIELDS if it.get(k) is not None}
    if ck or sk or terms or published:
        for issue in vocab.assignments.validate(dict(terms, category_key=ck, style_key=sk)).issues:
            if issue.field in ("category_key", "style_key"):
                rep.hit("C1", it, f"{issue.field}: {issue.key or ck} ({issue.code})")
            elif issue.code == "duplicate_term":
                rep.hit("C3", it, f"{issue.field} 중복 또는 별칭 겹침", field=issue.field)
            else:
                rep.hit("C2", it, f"{issue.field}: {issue.key} ({issue.code})", field=issue.field)
    field = "grape_variety_keys"
    for code, detail in item_facts.grape_list_issues(it.get(field), vocab.grapes if wine else None):
        if code == "unknown_grape":
            rep.hit("C6", it, detail)
        else:
            rep.hit("C3" if code in {"duplicate_grape", "overlapping_grape"} else "C2", it, detail, field=field)
    if wine:
        for problem in item_facts.grape_problems(it, review=True):
            rep.hit("C4", it, problem.removeprefix(f"{it['id']}: "))
    elif ck:
        for field in ("grape_variety_keys", "grape_shares"):
            if it.get(field):
                rep.hit("C2", it, "와인 이외의 상품에 와인용 품종 정보 기재", field=field)
    if ck and ck != "sake" and it.get("rice_polishing_percent") is not None:
        rep.hit("C2", it, "사케 이외의 상품에 사케용 정미율 기재", field="rice_polishing_percent")
    if ck == "sake" and it.get("rice_polishing_percent") is not None and not percent(it["rice_polishing_percent"]):
        rep.hit("N10", it, "정미율 단위·정밀도 확인", field="rice_polishing_percent")
    if "korea_sale_seen" in it and type(it["korea_sale_seen"]) is not bool:
        rep.hit("N11", it, "국내 판매 표시 형식 오류", field="korea_sale_seen")
    if problem := item_facts.price_problem(it):
        rep.hit("N8", it, problem, field="suggested_price_won")
    if problem := item_facts.temperature_problem(it):
        rep.hit("N9", it, problem, field="serving_temp_low_c")
    for problem in item_facts.making_problems(it):
        rep.hit("C7", it, problem)

    abv = {k: it[k] for k in ABV_FIELDS if it.get(k) is not None}
    if abv:
        limits = bounds(it)
        if limits is None or limits[1] > ABV_MAX:
            rep.hit("N1", it, f"{ck} {abv}")
        if rep.has_abv_source_column and not it.get("abv_source"):
            rep.hit("N2", it, str(abv))
    if it.get("abv_needs_review", False) is not False:
        rep.hit("N7", it, str(abv))
    vintage = it.get("vintage_year")
    if vintage is not None and (type(vintage) is not int or not 1900 <= vintage <= this_year):
        rep.hit("N3", it, f"빈티지 {vintage}")
    elif wine and published and vintage is not None:
        rep.hit("C5", it, f"공개 와인에 연도 {vintage} 기재, 대표 상품과 빈티지 분리 여부 확인")
    years = it.get("age_statement_years")
    if years is not None and (type(years) not in (int, float) or not 0 < years <= 100 or years != int(years)):
        rep.hit("N3", it, f"연산 {years}")
    cc = it.get("country_code")
    if cc is None and published:
        rep.hit("G2", it)
    elif cc is not None and (not isinstance(cc, str) or not re.fullmatch(r"[A-Z]{2}", cc)):
        rep.hit("N4", it, str(cc))
    if published and not it.get("producer_key") and not it.get("producer_id"):
        rep.hit("N5", it)
    if it.get("region"):
        rep.hit("N6", it, f"문자열 {it['region']}")
    elif it.get("region_key") and str(it["region_key"]) not in vocab.regions:
        rep.hit("N6", it, str(it["region_key"]))
    elif it.get("region_key") and ck in vocab.assignments.categories and ck not in vocab.region_drinks[str(it["region_key"])]:
        rep.hit("C2", it, f"{it['region_key']}는 {ck} 상품의 산지가 아님", field="region_key")
    elif isinstance(cc, str) and re.fullmatch(r"[A-Z]{2}", cc):
        root = vocab.region_countries.get(str(it.get("region_key")))
        if root and cc != root:
            rep.hit("N6", it, f"국가 {cc}와 산지 {it['region_key']}의 국가 {root} 불일치")

    check_sensory(row, vocab, rep, wine)


def check_sensory(row: dict, vocab: Vocab, rep: Report, wine: bool) -> None:
    it = row["item"]
    sources = row.get("level_sources")
    if sources is None:
        sources = {}
    elif not isinstance(sources, dict):
        rep.hit("S1", it, "감각 출처 형식 오류", field="level_sources")
        sources = {}
    for key in sources.keys() - set(LEVELS):
        rep.hit("S1", it, f"알 수 없는 감각 항목 {key}", field="level_sources")
    display = row.get(DISPLAY, {})
    if not isinstance(display, dict):
        rep.hit("S1", it, "표시용 감각 수치 형식 오류", field=DISPLAY)
    else:
        for axis, score in display.items():
            if axis not in LEVELS or not valid_level(score) or row.get(axis) is not None or axis in sources:
                rep.hit("S1", it, f"{axis} 표시용 감각 수치 충돌 또는 형식 오류", field=DISPLAY)
    for d in LEVELS:
        v = row.get(d)
        if v is not None and not valid_level(v):
            rep.hit("S1", it, f"{d} 범위 또는 형식 확인 필요 ({v!r})", field=d)
        if v is not None and d not in sources:
            rep.hit("S1", it, f"{d} 구분 없음", field=d)
        elif v is not None and stored_grade(sources[d]) is None:
            rep.hit("S1", it, f"{d} 구분 확인 필요", field=d)
        if v is None and d in sources:
            rep.hit("S1", it, f"{d} 숫자 없음", field=d)
    for field in TAG_FIELDS:
        tags = row.get(field)
        if tags is None:
            continue
        if not isinstance(tags, list) or len(tags) > MAX_KEYS:
            rep.hit("S2", it, f"{field} 목록 형식 오류", field=field)
            continue
        seen = set()
        for k in tags:
            if not isinstance(k, str) or not k.strip() or len(k.strip()) > 120:
                rep.hit("S2", it, f"{field}: {k!r}", field=field)
            elif k in seen:
                rep.hit("S2", it, f"{field} 중복", field=field)
            else:
                seen.add(k)
                if k not in vocab.descriptors:
                    # A well-formed unknown term is reviewed once by the shared dictionary queue.
                    rep.hit("S2", it, f"{field}: {k!r}", field=field if k in vocab.source_terms else None)
                elif field.removesuffix("_tags") not in vocab.descriptors[k]:
                    rep.hit("S2", it, f"{field}: {k!r} 사용 구간 불일치", field=field)
    sk = it.get("style_key")
    if row.get("carbonation") is not None and wine and isinstance(sk, str) and sk not in SPARKLING_STYLES:
        rep.hit("S3", it, f"{sk} carbonation={row['carbonation']}", field="carbonation")


WINE_IDENTITY = ("id", "producer_id", "style_key", "vintage_year", "name_ko", "name_en")


def wine_identity(vintage, parent):
    return [[row[k] for k in WINE_IDENTITY] for row in (vintage, parent)]


def verified_link(vintage, parent):
    proof = vintage.get("wine_vintage_links")
    return (isinstance(proof, dict) and vintage.get("wine_item_id") == parent.get("id")
            and all(row.get("id") and row.get("producer_id") and row.get("style_key")
                    and row.get("name_ko") and set(WINE_IDENTITY) <= row.keys() for row in (vintage, parent))
            and proof.get("identity_pair") == wine_identity(vintage, parent))


def vintage_link_problems(it: dict, parent: dict | None) -> list[str]:
    def category(row):
        value = row.get("category")
        return value.get("category_key") if isinstance(value, dict) else value

    problems = []
    if category(it) not in (None, "wine"):
        problems.append("빈티지 상품의 주종이 와인이 아님")
    if it.get("vintage_year") is None:
        problems.append("빈티지 연도 없음")
    if not parent or category(parent) != "wine" or parent.get("wine_item_id"):
        return [*problems, "검사 목록에서 연결된 와인 상품을 찾을 수 없음"]
    if parent.get("vintage_year") is not None:
        problems.append("빈티지를 묶는 대표 상품에 연도가 기재됨")
    producer = "producer_id" if it.get("producer_id") and parent.get("producer_id") else "producer_key"
    for key, label in ((producer, "생산자"), ("style_key", "스타일")):
        value, expected = it.get(key), parent.get(key)
        if key == "producer_id" and value != expected and verified_link(it, parent):
            continue
        if (value or expected) and value != expected:
            problems.append(f"{label} {value} ≠ 연결 상품 {expected}")
    return problems


def check_vintage_link(it: dict, parent: dict | None, rep: Report, vocab: Vocab) -> None:
    problems = vintage_link_problems(it, parent)
    for problem in problems:
        rep.hit("C5", it, problem)
    if problems or not parent:
        return
    common, annual = str(parent.get("region_key")), str(it.get("region_key"))
    paths = vocab.region_paths
    if (common in paths and annual in paths and common not in paths[annual] and annual not in paths[common]):
        rep.hit("N6", it, f"대표 와인 {common}과 빈티지 {annual} 산지의 포함 관계 미확인")


def review_shared_names(group: list[dict], rep: Report) -> None:
    """동명 상품의 차이는 검수 단서로만 쓰고, 같은 병인지 자동으로 정하지 않는다."""
    strengths = sorted({value for it in group if (value := bounds(it)) is not None})
    clues = []
    if len(strengths) > 1:
        values = [f"{lo:g}%" if lo == hi else f"{lo:g}~{hi:g}%" for lo, hi in strengths]
        clues.append("도수 " + ", ".join(values))
    for field, label in (("age_statement_years", "숙성 연수"), ("style_key", "종류")):
        values = sorted({str(it[field]) for it in group if it.get(field) is not None})
        if len(values) > 1:
            clues.append(label + " " + ", ".join(values))
    ids = ", ".join(sorted(it["id"] for it in group))
    detail = " · ".join([f"동일 상품 여부 확인 {len(group)}건", *clues, ids])
    for it in group:
        rep.hit("I8", it, detail)


def check(rows, vocab: Vocab, this_year: int | None = None, *,
          has_abv_source_column: bool | None = None, include_formatting: bool = True) -> Report:
    if this_year is None:
        this_year = datetime.date.today().year  # N3: 빈티지는 올해를 넘지 못한다
    rows = list(rows)  # load_rows는 제너레이터라 두 번 돌려면 담아 둬야 한다
    parents = {r["item"]["id"]: r["item"] for r in rows
               if r["item"].get("publish_status") in ("published", "staging") and not r["item"].get("wine_item_id")}
    if has_abv_source_column is None:
        has_abv_source_column = any("abv_source" in row["item"] for row in rows)
    rep = Report(has_abv_source_column=has_abv_source_column)
    shared_names: dict[tuple, list[dict]] = collections.defaultdict(list)
    vintage_pairs: dict[tuple, list[dict]] = collections.defaultdict(list)
    for row in rows:
        it = row["item"]
        if it.get("publish_status") == "vintage":
            rep.vintage_rows += 1
            check_vintage_link(it, parents.get(it.get("wine_item_id")), rep, vocab)
            if it.get("wine_item_id") and type(it.get("vintage_year")) is int:
                vintage_pairs[(it["wine_item_id"], it["vintage_year"])].append(it)
            check_facts(row, vocab, this_year, rep)
            continue  # 빈티지는 별도 검색 상품이 아니므로 이름, 중복, 빈칸 통계에서는 뺀다
        if it.get("publish_status") == "staging":
            # Check facts on drafts without reporting public search/name requirements.
            check_facts(row, vocab, this_year, rep)
            continue
        if it.get("publish_status") != "published":
            continue
        rep.rows += 1
        ck = (it.get("category") or {}).get("category_key")
        name = it.get("name_ko") or ""
        if not isinstance(name, str) or not name.strip():
            rep.hit("I6", it, "한글 이름이 비어 있거나 문자열이 아님", field="name_ko")
            name = ""
        if it.get("name_en") is not None and not isinstance(it["name_en"], str):
            rep.hit("I6", it, "영문 이름이 문자열이 아님", field="name_en")
        name = name.strip()
        n_name = norm(name)
        # Missing makers have their own N5 review. Two unknowns are not a matched producer.
        producer = it.get("producer_key") or it.get("producer_id")
        if ck and producer and n_name:
            shared_names[(ck, producer, n_name, it.get("vintage_year"))].append(it)
        # 1950~2029만 빈티지로 본다. '구이디 1929' 같은 창립 연도는 걸러진다.
        year = re.search(r"(?<!\d)(19[5-9]\d|20[0-2]\d)(?!\d)", name)
        vintage = it.get("vintage_year")
        if ck != "wine":  # 위스키·사케의 네 자리 수는 출시·증류 연도이지 빈티지가 아니다
            year = None
        if year and vintage is None and int(year.group(0)) < 1990:  # 상점 목록에 1990년 전 빈티지는 드물다. '신스 1974', '산 파트리냐뇨 1978'은 상표다
            year = None
        if year and not name.endswith(year.group(0)):  # '맥기건 빈 2000 쉬라즈', '구이디 1929 …'처럼 이름 가운데 수는 상표다
            year = None
        if year and vintage is None:
            rep.hit("I9", it, f"이름 빈티지 {year.group(0)}, 필드 없음")
        elif year and vintage is not None and int(year.group(0)) != vintage:
            rep.hit("I9", it, f"이름 {year.group(0)} ≠ 필드 {vintage}")
        age = re.search(r"(?<!\d)(\d{1,2})\s*년(?![산\d])", name)
        if age and not re.fullmatch(r".*\d{1,2}\s*년\s*(올드)?", name):  # '70년 올드 바인'처럼 가운데 수는 연산이 아니다
            age = None
        if ck == "whisky" and not age and isinstance(it.get("name_en"), str) and it["name_en"].strip():
            # 브랜드 바로 뒤로 옮긴 연산도 두 언어에 명시돼 있으면 계속 대조한다.
            age, _ = whisky_age_marks(name, it["name_en"].strip())
        years = it.get("age_statement_years")
        if age and years is None:
            rep.hit("I9", it, f"이름 연산 {age.group(1)}년, 필드 없음")
        elif age and years is not None and int(age.group(1)) != years:
            rep.hit("I9", it, f"이름 {age.group(1)}년 ≠ 필드 {years}")
        check_facts(row, vocab, this_year, rep)
        # --- 빈칸
        for f_, _ in GAPS:
            if f_ == "grape_variety_keys" and ck != "wine":
                continue
            rep.gap_base[f_] += 1
            if f_ == "abv_percent" and bounds(it) is not None:
                continue
            v = row.get(f_) if f_ == "aroma_tags" else it.get(f_)
            if v in (None, "", [], {}):
                rep.gaps[f_] += 1
    for group in vintage_pairs.values():
        if len(group) > 1:
            ids = ", ".join(it["id"] for it in group)
            for it in group:
                rep.hit("C5", it, f"같은 상품과 연도의 빈티지 중복 {ids}")
    for group in shared_names.values():
        if len(group) > 1:
            review_shared_names(group, rep)
    if include_formatting:
        check_formatting(rows, vocab, rep)
    return rep


def check_formatting(rows, vocab: Vocab, rep: Report) -> None:
    """표시용 이름 후보를 찾는다. 원본과 수집·검수 경로는 그대로 둔다."""
    siblings = abv_siblings(rows)
    line_names = collections.defaultdict(list)
    spellings = replacements(vocab.spellings)
    for row in rows:
        it = row["item"]
        name = it.get("name_ko")
        if it.get("publish_status") != "published" or not isinstance(name, str) or not name.strip():
            continue
        ck = (it.get("category") or {}).get("category_key")
        if name != name.strip() or "  " in name:
            rep.hit("I1", it, "공백")
        if not re.search(r"[가-힣]", name) and not all(
            re.fullmatch(r"[A-Z0-9][A-Z0-9&!.+/-]{0,5}|\d+|[+&]", tok) for tok in name.split()
        ):  # 'DVO', 'DDD 19' 같은 머리글자 상표는 라틴 문자로 둔다 (2026-10-26 표기 정책)
            rep.hit("I1", it, "한글 없음")
        if any(unicodedata.east_asian_width(ch) == "F" for ch in name):
            rep.hit("I1", it, "전각 문자")
        if re.search(r"(?<!\d),|,(?!\d)", name):  # 숫자 사이 쉼표(듀벨 6,66)는 이름의 일부
            rep.hit("I2", it, name)
        if re.search(r"\d+(\.\d+)?\s*(ml|mL|ML|L)\b", name):
            rep.hit("I3", it, "용량")
        if (ABV_SUFFIX.search(name) and not re.search(r"%\s*오프", name)
                and ck not in ABV_IN_NAME_KINDS and not (it.get("country_code") in ABV_IN_NAME_COUNTRIES and ck != "wine")
                and not re.search(r"(?<![\d.])0\s*%", name)
                and siblings[(it.get("producer_key"), norm(ABV_SUFFIX.sub("", name)))] < 2):
            rep.hit("I3", it, "숫자·단위 표기")
        for variant in spellings.variants(name):
            canon = spellings.names[variant]
            rep.hit("I4", it, f"{variant} → {canon}")
            rep.spelling[(canon, variant)] += 1
        en = it.get("name_en")
        english = en.strip() if isinstance(en, str) else ""
        before = name.strip(), english
        after = ordered_titles(ck, *before, it.get("age_statement_years"))
        if before != after:
            rep.hit("I14", it, " / ".join(new for old, new in zip(before, after) if old != new))
        if isinstance(en, str) and en:
            if re.search(r"[가-힣]", en):
                rep.hit("I5", it, f"한글: {en}")
            if en != en.strip() or "  " in en:
                rep.hit("I5", it, "공백")
            en_letters = re.sub(r"[^A-Za-z]", "", en)
            all_short = all(len(re.sub(r"[^A-Za-z]", "", tok)) <= 4 for tok in en.split())  # 'B3 GSM', 'BLK + BLU' 같은 약자 상표
            one_word = len(en.split()) == 1  # '4elementa' 같은 한 낱말 상표
            if re.search(r"(?<!\d),|,(?!\d)", en) or (len(en_letters) >= 4 and not all_short and not one_word and (en_letters.isupper() or en_letters.islower())):
                rep.hit("I13", it, en)
            if "에디션" in name and not re.search(r"[eé]di|addition|release|limit|ed\.", en, re.IGNORECASE):
                rep.hit("I12", it, "에디션")
            m_fl = re.search(r"(?<![가-힣])([가-힣]+)향(?![가-힣])", name)
            if m_fl and m_fl.group(1) in FLAVOR_WORDS and re.search(FLAVOR_WORDS[m_fl.group(1)], en, re.IGNORECASE) and not re.search(r"flavou?r|aroma|scent", en, re.IGNORECASE):
                rep.hit("I12", it, f"{m_fl.group(0)}")
        if re.search(r"\b[A-Z]\.[가-힣]", name):
            rep.hit("I10", it, name)
        line_names[it.get("producer_key")].append((it, name))
    for producer, members in line_names.items():
        if not producer or len(members) < 2:
            continue
        bare = {m[1]: re.sub(r"\s+", "", m[1]) for m in members}
        for i in range(len(members)):
            for j in range(i + 1, len(members)):
                a, b = members[i][1], members[j][1]
                if a == b:
                    continue
                ba, bb = bare[a], bare[b]
                k = 0
                while k < min(len(ba), len(bb)) and ba[k] == bb[k]:
                    k += 1
                if k < 5 or not re.search(r"[가-힣]", ba[:k]):
                    continue
                # 공백 뺀 앞부분 k글자까지의 '띄어쓰기 포함 꼴'이 서로 다르면 위반 (낱말 경계에서 끝나는 경우만)
                def spaced(nm, length):
                    acc = ""
                    for pos, ch in enumerate(nm):
                        if not ch.isspace():
                            acc += ch
                        if len(acc) == length:
                            return nm[:pos + 1] if pos + 1 == len(nm) or nm[pos + 1].isspace() else None
                    return None
                fa, fb = spaced(a, k), spaced(b, k)
                if fa and fb and fa != fb:
                    rep.hit("I11", members[i][0], f"{fa!r} vs {fb!r}")
                    break


# --- 표기 후보 찾기: 된소리·예사소리, ㅐ/ㅔ, ㅛ/ㅗ 같은 모음 짝, '르'·'이' 삽입, 받침 차이를 접어 같은 낱말끼리 모은다.
_CHO = "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"
_JUNG = "ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ"
_JONG = " ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ"
_PLAIN = {"ㄲ": "ㄱ", "ㄸ": "ㄷ", "ㅃ": "ㅂ", "ㅆ": "ㅅ", "ㅉ": "ㅈ", "ㅋ": "ㄱ", "ㅌ": "ㄷ", "ㅍ": "ㅂ", "ㅊ": "ㅈ"}
_VOWEL = {
    "ㅐ": "ㅔ", "ㅒ": "ㅔ", "ㅖ": "ㅔ", "ㅙ": "ㅔ", "ㅚ": "ㅔ", "ㅞ": "ㅔ",
    "ㅝ": "ㅓ", "ㅕ": "ㅓ", "ㅢ": "ㅣ", "ㅟ": "ㅣ", "ㅛ": "ㅗ", "ㅠ": "ㅜ",
}


def sound_key(token: str) -> str:
    out: list[str] = []
    for ch in token:
        o = ord(ch) - 0xAC00
        if not 0 <= o < 11172:
            out.append(ch)
            continue
        a, b, d = _CHO[o // 588], _JUNG[(o % 588) // 28], _JONG[o % 28].strip()
        a, b = _PLAIN.get(a, a), _VOWEL.get(b, b)
        if a == "ㄹ" and b == "ㅡ" and not d:
            continue  # 까베르네/까베네
        if a == "ㅇ" and b == "ㅣ" and not d and out:
            continue  # 도멘/도메인
        d = "" if d in ("ㅅ", "ㅆ", "ㅌ", "ㅍ", "ㅋ") else d
        out.append(a + b + d)
    return "".join(out)


def search_fold(text: str) -> str:
    """검색용 접기: 공백·문장부호를 빼고 소문자로 만든 뒤 소리 키를 만든다.

    DB의 soolgyul_fold_korean_sound와 글자 하나까지 같아야 한다
    (supabase/functions/_tests/fixtures/korean_sound_fold.json으로 맞춘다).
    """
    base = unicodedata.normalize("NFC", text or "").lower().translate(_LATIN_ACCENTS)
    # 일본어 가나·한자(와 々 〆 ー)는 라벨의 원어 브랜드명 검색을 위해 그대로 남긴다.
    base = re.sub(r"[^0-9a-z가-힣぀-ゟァ-ヺー一-鿿々〆]+", "", base)
    return sound_key(base)


# 라틴 악센트 접기 (DB 함수의 translate 표와 같은 순서·내용).
_LATIN_ACCENTS = str.maketrans(
    "àáâäãåçèéêëìíîïñòóôöõøùúûüýÿ",
    "aaaaaaceeeeiiiinoooooouuuuyy",
)


def spelling_candidates(rows, vocab: Vocab, min_total: int = 15, min_minor: int = 3) -> list[str]:
    """Token clusters that look like one word spelled differently and are not in spellings.json yet."""
    known = set(vocab.spellings) | {v for vs in vocab.spellings.values() for v in vs} | vocab.ignored_tokens
    words = [w for w in known if len(w) >= 3 and " " not in w]

    def covered(token: str) -> bool:
        # '까베르네쇼비뇽'처럼 표에 있는 낱말을 품은 토큰은 그 낱말의 규칙이 이미 잡는다.
        return token in known or any(w in token for w in words)
    counts: collections.Counter = collections.Counter()
    pairs: collections.Counter = collections.Counter()
    for row in rows:
        name = row["item"].get("name_ko")
        if not isinstance(name, str):
            continue
        tokens = [t for t in re.split(r"[\s,()\[\]/·\-]+", name) if re.fullmatch(r"[가-힣]{2,}", t)]
        for t in set(tokens):
            counts[t] += 1
        for a, b in set(itertools.pairwise(tokens)):
            pairs[(a, b)] += 1
    groups: dict[str, dict[str, int]] = collections.defaultdict(dict)
    for t, n in counts.items():
        if n >= min_minor and not covered(t):
            groups[sound_key(t)][t] = n
    lines = ["== 같은 낱말로 보이는 표기 (표에 없는 것; 같은 낱말이 맞는지 보고 spellings.json에 넣는다)"]
    found = []
    for members in groups.values():
        if len(members) < 2:
            continue
        total, top = sum(members.values()), max(members.values())
        if total >= min_total and total - top >= min_minor:
            found.append((total, members))
    for total, members in sorted(found, key=lambda x: -x[0]):
        lines.append(f"{total:6d}  " + "  ".join(f"{t}({n})" for t, n in sorted(members.items(), key=lambda x: -x[1])))
    lines.append("== 띄어쓰기가 갈리는 두 낱말 (표에 없는 것)")
    for (a, b), n in sorted(pairs.items(), key=lambda x: -x[1]):
        joined = a + b
        m = counts.get(joined, 0)
        if m >= min_minor and n >= min_minor and n + m >= min_total and not covered(joined) and f"{a} {b}" not in known:
            lines.append(f"{n + m:6d}  '{a} {b}'({n})  vs  '{joined}'({m})")
    return lines


def summary_lines(rep: Report) -> list[str]:
    review, formatting = rep.review_items(), rep.formatting_items()
    lines = [f"상품 재검수 {len(review):,}개 · 표기 정제 {len(formatting):,}개 "
             f"· 두 목록에 모두 해당 {len(review.keys() & formatting.keys()):,}개", "",
             "| 번호 | 묶음 | 성격 | 확인할 내용 | 해당 상품 | 처리 방법 |", "|---|---|---|---|---:|---|"]
    for r in RULES:
        lines.append(f"| {r.id} | {r.group} | {r.kind} | {r.title} | {rep.count(r.id):,} | {r.fix} |")
    lines += ["", "수집할 빈칸", "", "| 필드 | 빈 상품 | 비율 |", "|---|---:|---:|"]
    for f_, label in GAPS:
        base = rep.gap_base[f_] or 1
        lines.append(f"| {label} | {rep.gaps[f_]:,} | {rep.gaps[f_] * 100 // base}% |")
    if rep.spelling:
        lines += ["", "표기 정제 후보", "", "| 정본 | 지금 표기 | 상품 |", "|---|---|---:|"]
        for (canon, variant), n in sorted(rep.spelling.items(), key=lambda x: -x[1]):
            lines.append(f"| {canon} | {variant} | {n:,} |")
    return lines


def write_sheet(rep: Report, path: Path) -> None:
    path.write_text(
        "# 상품 필드 규칙과 점검\n\n"
        "상품 식별과 사실 확인은 `--review`에서 확인한다. "
        "표기 차이는 정제할 때 `--formatting`에서 원문과 대조한다. "
        "두 목록에 같은 상품이 있어도 각각 해당 사유만 처리한다.\n\n"
        + "\n".join(summary_lines(rep)) + "\n", encoding="utf-8",
    )


def write_csv(rep: Report, path: Path, *, formatting: bool) -> None:
    with path.open("w", newline="", encoding="utf-8") as fh:
        writer = csv.writer(fh)
        writer.writerow(["rule", "group", "kind", "id", "name_ko", "detail"])
        for rule in RULES:
            if (rule.kind == "정제") != formatting:
                continue
            for uid, name, detail in rep.hits.get(rule.id, []):
                writer.writerow([rule.id, rule.group, rule.kind, uid, name, detail])


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--db", type=Path, default=DEFAULT_DB)
    view = p.add_mutually_exclusive_group()
    view.add_argument("--rule", help="한 규칙의 행 목록만 본다 (예: I2)")
    view.add_argument("--review", action="store_true", help="상품별 재검수 사유를 함께 본다")
    view.add_argument("--formatting", action="store_true", help="정제할 이름 표기만 본다")
    p.add_argument("--limit", type=int, default=30)
    p.add_argument("--write", action="store_true", help="report.md와 violations.csv, name_formatting.csv를 저장한다")
    p.add_argument("--out", type=Path, default=DEFAULT_OUT)
    p.add_argument("--sheet", type=Path, help="규칙 한 장(설명+현황)을 이 경로에 쓴다")
    view.add_argument("--candidates", action="store_true", help="통일표에 아직 없는 표기 후보 묶음을 보여 준다")
    a = p.parse_args(argv)
    if not a.db.is_file() or not a.db.stat().st_size:
        p.error(f"점검할 상품 DB가 없거나 비어 있습니다. --db 경로를 확인해 주세요 ({a.db})")
    vocab = Vocab.load()
    if a.candidates:
        print("\n".join(spelling_candidates(load_rows(a.db), vocab)))
        return 0
    rep = check(load_rows(a.db), vocab, include_formatting=bool(not a.review or a.write or a.sheet))
    if a.rule:
        r = RULE_BY_ID[a.rule.upper()]
        print(f"{r.id} {r.title} — {rep.count(r.id):,}개")
        for id_, name, detail in rep.hits.get(r.id, [])[: a.limit]:
            print(f"  {id_}  {name}  {detail}")
        return 0
    scope = f"공개 상품 {rep.rows:,}개, 빈티지 {rep.vintage_rows:,}개"
    print(f"{scope} 점검")
    if a.review or a.formatting:
        items = rep.formatting_items() if a.formatting else rep.review_items()
        label = "이름 표기 정제 후보" if a.formatting else "재검수 대상"
        print(f"{label} {len(items):,}개")
        for id_, details in list(items.items())[:a.limit]:
            print(f"  {id_}  " + " / ".join(details))
    else:
        print("\n".join(summary_lines(rep)))
    if a.write:
        a.out.mkdir(parents=True, exist_ok=True)
        (a.out / "report.md").write_text(
            f"# 상품 필드 규칙 점검 결과\n\n{scope}, 로컬 작업본 기준.\n\n" + "\n".join(summary_lines(rep)) + "\n",
            encoding="utf-8",
        )
        write_csv(rep, a.out / "violations.csv", formatting=False)
        write_csv(rep, a.out / "name_formatting.csv", formatting=True)
        print(f"\n{a.out}에 report.md, violations.csv, name_formatting.csv 저장")
    if a.sheet:
        write_sheet(rep, a.sheet)
        print(f"규칙 한 장: {a.sheet}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
