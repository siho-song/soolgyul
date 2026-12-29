import pytest

from tools.catalog.discovery import Catalog, discover
from tools.catalog.technical_sheet import extract, extract_batch, review_route

JP = {
    "category": "sake",
    "country": "JP",
    "name_en": "Ginjo",
    "abv": 15.5,
    "id": "s",
    "producer_en": "Brewery",
}
KR = {
    "category": "korean_traditional",
    "country": "KR",
    "name_ko": "햇술",
    "producer_ko": "술도가",
    "id": "k",
    "abv": 12,
}


def japanese(*rows):
    cells = "".join(f"<tr><th>{k}</th><td>{v}</td></tr>" for k, v in rows)
    return f'<div class="p-productDetail__text"><h2 class="p-productDetail__name">純米<br>吟醸</h2><div class="p-productDetail__spec"><table>{cells}</table></div></div>'


def korean(abv="12%", ingredients="쌀, 누룩", extra=""):
    return f"""<div class="product-view"><dl><dt class="subject">햇술</dt><dd><ul class="info-list">
    <li><strong>알콜도수</strong><span>{abv}</span></li>
    <li><strong>원재료</strong><span>{ingredients}</span></li>
    <li><strong>종류</strong><span>탁주</span></li>{extra}</ul></dd>
    <dd class="place"><ul><li><strong>양조장명</strong><span>술도가</span></li>
    <li><strong>홈페이지</strong><span>https://example.com</span></li></ul></dd></dl></div>"""


def test_rice_roles_and_single_rate_stay_separate():
    doc = japanese(
        ("精米 歩合", "４５％"),
        ("麴米", "山田錦"),
        ("掛米", "五百万石、山田錦 他"),
        ("アルコール度", "15.5%"),
        ("日本酒度", "±0"),
        ("アミノ酸度", "2"),
        ("酸度", "1.3"),
    )
    result = extract(doc, "jp_sake_detail", JP)
    assert result["rice_polishing_percent"] == 45 and result["koji"] == ["山田錦"]
    assert result["kake"] == ["五百万石", "山田錦"]
    assert result["sake_meter_value"] == 0 and result["acidity"] == 1.3
    assert result["flags"] == ["identity_review", "partial_rice"]
    assert result["listed_name"] == "純米 吟醸"
    assert review_route(JP, result)["route"] == "reader"


def test_role_polishing_is_separate_from_a_strength_conflict():
    doc = japanese(
        ("精米歩合", "麹米40% 掛米55%"), ("アルコール度", "16%"), ("日本酒度", "−2.0")
    )
    r = extract(doc, "jp_sake_detail", JP)
    assert (
        r["rice_polishing_percent"] == {"koji": 40, "kake": 55}
        and r["sake_meter_value"] == -2
    )
    assert set(review_route(JP, r)["checks"]) == {"abv_conflict"}


def test_hidden_products_ignored_and_duplicate_products_not_merged():
    doc = japanese(("アルコール度", "15.5%"))
    assert extract(doc + doc, "jp_sake_detail", JP)["flags"] == ["product_heading"]
    page = "<nav><ul><li>menu</ul></nav><div hidden>" + doc + "</div>" + doc
    assert extract(page, "jp_sake_detail", JP)["abv_percent"] == 15.5
    r = extract(
        japanese(("精米歩合", "40%"), ("精米歩合", "45%"), ("アルコール度", "15%")),
        "jp_sake_detail",
        JP,
    )
    assert "layout" in r["flags"] and "rice_polishing_percent" not in r


def test_detail_only_and_ingredient_scope():
    r = extract(
        korean(
            ingredients="증류원액[쌀(국산), 입국, 효모], 쌀(현미 30%, 백미 70%), 누룩(밀) [밀함유], 효모 밀함유, 밀 함유, 물"
        )
        + "<li><strong>알콜도수</strong><span>99%</span></li>",
        "kr_drink_detail",
        KR,
    )
    assert r["ingredients"] == ["증류원액", "쌀", "누룩", "효모", "물"]
    assert r["flags"] == ["ingredient_shares"] and r["abv_percent"] == 12
    assert "https" not in str(r) and r["producer_ko"] == "술도가"
    assert r["review_only"] and "proportions" not in r


@pytest.mark.parametrize(
    "text", ["쌀(국내산, 보리", "쌀[찹쌀), 물", "쌀], 물", "밀 함유"]
)
def test_broken_or_allergen_only_ingredients(text):
    r = extract(korean(ingredients=text), "kr_drink_detail", KR)
    assert "ingredients" not in r and "ingredient_review" in r["flags"]


@pytest.mark.parametrize("text", ["19% 38%", "19~38%", "42% / 45%", "", "0%", "102%"])
def test_multiple_or_missing_strength(text):
    r = extract(korean(abv=text), "kr_drink_detail", KR)
    assert "abv_percent" not in r and "abv_review" in r["flags"]
    assert review_route(KR, r)["route"] == "sol"


def test_duplicate_columns_and_hidden_cells():
    r = extract(
        korean(extra="<li hidden><strong>알콜도수</strong><span>15%</span></li>"),
        "kr_drink_detail",
        KR,
    )
    assert r["abv_percent"] == 12
    r = extract(
        korean(extra="<li><strong>알콜도수</strong><span>15%</span></li>"),
        "kr_drink_detail",
        KR,
    )
    assert "layout" in r["flags"] and "abv_percent" not in r


def test_recheck_per_target():
    pairs = [
        {
            "case": n,
            "target": dict(KR, id=str(n), abv=abv),
            "layout": "kr_drink_detail",
            "document": korean(),
        }
        for n, abv in enumerate((12, 15), 1)
    ]
    a, b = [r["extraction"] for r in extract_batch(pairs)]
    assert a["evidence_id"] == b["evidence_id"]
    assert not a["flags"] and b["flags"] == ["abv_conflict"]
    with pytest.raises(ValueError):
        extract(korean(), "jp_sake_detail", KR)
    with pytest.raises(ValueError):
        extract(b"", "jp_sake_detail", JP)


def test_native_name_candidates_are_never_automatically_matched_by_maker():
    products = [
        JP,
        dict(JP, id="s2", name_en="Reserve", abv=17),
        dict(JP, id="s3", producer_en="Elsewhere"),
    ]
    row = dict(JP, name_en="純米吟醸", ref="1")
    [r] = discover(Catalog(products), [row])
    assert (
        r["route"] == "review"
        and r["catalog_ids"] == ["s", "s2"]
        and not r["target_id"]
    )
    assert "native_name" in r["issues"]
    [r] = discover(Catalog([dict(JP, aliases=["純米吟醸"])]), [row])
    assert r["route"] == "existing" and r["target_id"] == "s"
    [r] = discover(Catalog(products), [dict(row, producer_en="Unknown")])
    assert r["route"] == "new_product"


def test_spirit_nose_and_palate_are_section_labels():
    r = extract(
        '<title>Rye</title><div class="brand-info"><h3>Rye</h3><p>Proof: 94 Proof</p><h2>Tasting Notes</h2><li>Nose: Honey</li><li>Palate: Vanilla</li></div>',
        "us_whisky_detail",
        {"country": "US", "category": "whisky", "name_en": "Rye"},
    )
    assert [x["section"] for x in r["observations"]] == ["aroma", "palate"]


@pytest.mark.parametrize(
    ("age", "bounds"),
    [
        ("8-12 Years Old", [8, 12]),
        ("7–8 years old", [7, 8]),
        ("7 Years Old<br>Age: 6-8 Years Old", None),
        ("12-8 years old", None),
        ("0-4 years old", None),
    ],
)
def test_age_range_never_collapses_to_a_statement(age, bounds):
    page = f'<div class="brand-info"><h3>Rye</h3><p>Proof: 94 Proof<br>Age: {age}</p></div>'
    r = extract(
        page,
        "us_whisky_detail",
        {"country": "US", "category": "whisky", "name_en": "Rye"},
    )
    assert "age_years" not in r and "age_review" in r["flags"]
    assert r.get("age_range_years") == bounds


def test_competing_brewery_is_routed_to_review():
    r = extract(korean(), "kr_drink_detail", dict(KR, producer_ko="다른 양조장"))
    assert review_route(KR, r) == {"route": "sol", "checks": ["producer_review"]}


@pytest.mark.parametrize(
    ("value", "conflict"), [(14, False), (14.7, False), (15, True), (13.9, True)]
)
def test_range_is_not_a_catalog_value(value, conflict):
    r = extract(
        japanese(("アルコール分", "１４度以上１５度未満")),
        "jp_sake_detail",
        dict(JP, abv=value),
    )
    assert "abv_percent" not in r and r["upper_exclusive"]
    assert (r["abv_min_percent"], r["abv_max_percent"]) == (14, 15)
    assert ("abv_conflict" in r["flags"]) == conflict
    assert review_route(dict(JP, abv=value), r)["route"] == (
        "sol" if conflict else "reader"
    )


@pytest.mark.parametrize(
    "value", ["15度未満", "0度", "15度以上15度未満", "17%以上15%未満", "16度/17度"]
)
def test_incomplete_strength_is_not_a_range(value):
    r = extract(japanese(("アルコール度", value)), "jp_sake_detail", JP)
    assert (
        "abv_review" in r["flags"]
        and "abv_min_percent" not in r
        and "abv_percent" not in r
    )


def test_ambiguous_merged_labels_do_not_supply_facts():
    r = extract(
        japanese(("アルコール分", "15度"), ("アルコール度", "15度")),
        "jp_sake_detail",
        JP,
    )
    assert "layout" in r["flags"] and "abv_percent" not in r


@pytest.mark.parametrize(
    ("cell", "expected"),
    [
        ("こうじ米65%、掛米75%", {"koji": 65, "kake": 75}),
        ("麹米：五百万石 50％ 掛米：新潟県産米 33％", {"koji": 50, "kake": 33}),
        ("掛米:五百万石 40% 麴米:五百万石 40%", {"koji": 40, "kake": 40}),
        ("麹米50%、麹米50%", None),
        ("掛米50% 精米歩合65%", None),
        ("麹米55% 掛米110%", None),
        ("麹米40% 掛米35% 麹米40%", None),
    ],
)
def test_role_percentages_in_one_cell(cell, expected):
    r = extract(japanese(("原料米（精米歩合）", cell)), "jp_sake_detail", JP)
    assert r.get("rice_polishing_percent") == expected
    assert ("polishing_review" in r["flags"]) == (expected is None)
    assert "kake" not in r


def test_proof_and_bottling_must_agree():
    from tools.catalog.product_spec import us_bottling

    assert us_bottling("117.3 proof (58.65% Alcohol by Volume)")["abv_percent"] == 58.65
    r = us_bottling("117.3 proof (58.65% Alcohol by Volume)", heading="58.7% ALC./VOL")
    assert "abv_percent" not in r and r["flags"] == ["abv_conflict"]
    assert r["heading_abv"] == 58.7 and r["bottling_abv"] == 58.65
    for cell in [
        "Barreling Strength 103 proof",
        "average 109.1 proof",
        "90 proof (45.2% ABV)",
        "107 proof to 110 proof",
        "201 proof",
    ]:
        assert "abv_percent" not in us_bottling(cell)
    r = extract(
        '<title>Rye</title><div class="brand-info"><h3>Rye</h3><p>Bottling Strength: 117.3 proof (58.65% ABV)</p><p>ABV: 58.7%</p></div>',
        "us_whisky_detail",
        {"category": "whisky", "country": "US", "name_en": "Rye"},
    )
    assert "abv_percent" not in r and "abv_review" in r["flags"]
