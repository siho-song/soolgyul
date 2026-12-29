from copy import deepcopy

from tools.catalog.normalization.names import canonical_name, display_names, prepare_names, replacements


def product(cid, *, parent=None, year=None):
    return dict(candidate_id=cid, action="addition_review", basis="current", category="wine",
                route="new_vintage" if parent else "new_product", parent_id=parent,
                vintage_year=year, refs=[cid], evidence=["label"])


def test_display_name_uses_only_known_spelling_variants_and_preserves_raw_input():
    rules = replacements()
    source = dict(name_ko="  샘플   카베르네 소비뇽  40도 ", name_en="  Édition  J² 5º  ",
                  aliases=["샘플"], other_names=["샘플 원어", "샘플 원어", ""])
    before = deepcopy(source)
    names = display_names(source, rules)
    assert names == dict(name_ko="샘플 까베르네 소비뇽 40도", name_en="Édition J² 5º",
                         other_names=["샘플 원어", "샘플 카베르네 소비뇽 40도"])
    assert display_names(names, rules) == names
    assert source == before
    approved = dict(result="confirmed", name_ko="샘플 카베르네 소비뇽 40도", name_en=None)
    checked = display_names(source, rules, approved)
    assert checked["name_ko"] == approved["name_ko"] and checked["name_en"] is None


def test_preferred_spellings_are_stable_in_one_pass():
    rules = replacements()
    for preferred in set(rules[1].values()):
        assert canonical_name(preferred, rules) == preferred
    assert canonical_name("샤토 네프 드 파프", rules) == "샤또네프 드 빠쁘"
    assert canonical_name("뉘생조르쥬", rules) == "뉘 생 조르쥬"


def test_spelling_review_and_correction_use_the_same_longest_match():
    from tools.catalog.field_rules import check

    vocab = check.Vocab.load()
    vocab.spellings = {"샤또": ["샤토"], "샤또네프 드 빠쁘": ["샤토 네프 드 파프"]}
    name = "샤토 네프 드 파프"
    row = dict(id="one", publish_status="published", name_ko=name, name_en="Estate", category={"category_key": "wine"})
    report = check.check([{"item": row}], vocab, this_year=2026)
    assert report.spelling == {("샤또네프 드 빠쁘", name): 1}
    assert canonical_name(name, replacements(vocab.spellings)) == "샤또네프 드 빠쁘"


def test_both_batch_candidates_and_existing_alias_are_checked_across_drink_types():
    sources = {"a": dict(name_ko="샘플 카베르네"), "b": dict(name_ko="샘플 까베르네"),
               "c": dict(name_ko="샘플 까베르네 12년")}
    old = ["existing", "whisky", "staging", None, None, "별도 이름", None, "GB", 40, ["샘플 카베르네"]]
    for ids in ("abc", "cba"):
        queue = [product(cid) for cid in ids]
        holds = prepare_names(queue, sources, {}, {}, [old], {})
        assert holds == {"a": "name_conflict", "b": "name_conflict"}
        for row in queue:
            cid = row["candidate_id"]
            if cid == "c":
                assert row["action"] == "addition_review"
                continue
            assert row["action"] == "identity_review" and row["evidence"] == ["label"]
            assert row["name_conflicts"] == {"catalog_ids": ["existing"], "candidate_ids": ["b" if cid == "a" else "a"]}


def test_different_vintages_and_strengths_stay_separate():
    queue = [product("a", parent="p", year=2020), product("b", parent="p", year=2021),
             product("c"), product("d")]
    sources = {"c": {"name_ko": "화요 25"}, "d": {"name_ko": "화요 41"}}
    titles = {"p": ["샘플 와인", "Estate Red", "샘플 레드"]}
    catalog = [["prior", "wine", "vintage", "p", 2019, "샘플 와인 2019", "Estate Red 2019", "FR", 13, []]]
    assert not prepare_names(queue, sources, {}, titles, catalog, {})
    assert queue[0]["vintage_names"]["name_ko"] == "샘플 와인 2020"
    assert "product_names" not in queue[0]
    assert queue[1]["vintage_names"]["name_en"] == "Estate Red 2021"
    assert queue[2]["product_names"]["name_ko"] == "화요 25"
    assert queue[3]["product_names"]["name_ko"] == "화요 41"


def test_cleared_identity_applies_only_to_the_checked_id_and_review_basis():
    old = ["old", "wine", "published", None, None, "확정명", None, "FR", 14, []]
    other = ["other", *old[1:]]
    sources = {"a": {"name_ko": "상품 원문"}}
    approved = dict(result="confirmed", name_ko="확정명")
    row = product("a")
    assert not prepare_names([row], sources, {("a", "stale"): approved}, {}, [old], {})
    assert row["product_names"]["name_ko"] == "상품 원문"
    checked = product("a")
    prepare_names([checked], sources, {("a", "current"): approved}, {}, [old, other], {"a": {"old"}})
    assert checked["name_conflicts"]["catalog_ids"] == ["other"]
    assert checked["product_names"]["other_names"] == []


def test_year_specific_titles_do_not_leak_across_bottles():
    titles = {"p": ["레드", "Wine", "Wine 2018", "Rouge"]}
    row = product("a", parent="p", year=2022)
    assert not prepare_names([row], {}, {}, titles, [], {})
    assert row["vintage_names"]["other_names"] == ["Rouge 2022"]
    titles["p"][1] = "Wine 2020"
    conflict = product("b", parent="p", year=2022)
    assert prepare_names([conflict], {}, {}, titles, [], {}) == {"b": "check_vintage_name"}
    assert "vintage_names" not in conflict and conflict["action"] == "identity_review"


def test_new_wine_and_first_vintage_get_independent_name_checks():
    row = product("new", year=2021)
    old = ["prior", "wine", "vintage", "p", 2021, "다른 병", "Other Wine", "FR", None, ["House Red 2021"]]
    source = {"new": {"name_ko": "하우스 레드", "name_en": "House Red"}}
    assert prepare_names([row], source, {}, {}, [old], {}) == {"new": "name_conflict"}
    assert row["product_names"]["name_en"] == "House Red"
    assert row["vintage_names"]["name_en"] == "House Red 2021"


def test_whisky_brand_age_then_line_preserves_batch_and_previous_titles():
    rules = replacements()
    source = dict(category="whisky", age_statement_years=16, producer_ko="글렌버기",
                  name_ko="발렌타인 싱글몰트 글렌버기 16년 스몰 배치 2 (700ml)",
                  name_en="Ballantine's Single Malt Glenburgie 16 Year Old Small Batch 2 70cl")
    before = deepcopy(source)
    names = display_names(source, rules)
    assert names == dict(
        name_ko="발렌타인 16년 싱글 몰트 글렌버기 스몰 배치 2",
        name_en="Ballantine's 16 Year Old Single Malt Glenburgie Small Batch 2",
        other_names=["발렌타인 싱글몰트 글렌버기 16년 스몰 배치 2",
                     "Ballantine's Single Malt Glenburgie 16 Year Old Small Batch 2"])
    assert source == before
    assert display_names(dict(names, category="whisky"), rules) == names
    johnnie = display_names(dict(category="whisky", name_ko="조니워커 블랙 라벨 12년",
                                 name_en="Johnnie Walker Black Label 12YO"), rules)
    assert johnnie["name_ko"] == "조니워커 12년 블랙 라벨"
    assert johnnie["name_en"] == "Johnnie Walker 12 Year Old Black Label"


def test_whisky_does_not_guess_brand_age_code_or_independent_bottling():
    rules = replacements()
    for ko, en, age in [
        ("쿨리 2001 24년 아쿠아 비태", "Cooley 2001 24 Year Old Aqua Vitae", 24),
        ("스프링뱅크 1989/2024 35년 #14/03/1", "Springbank 1989/2024 35 Year Old #14/03/1", 35),
        ("맥캘란 시그나토리 12년", "Macallan Signatory 12 Year Old", 12),
        ("발렌타인 배치 12", "Ballantine's Batch 12", 12),
        ("발렌타인 라인 12년", "Ballantine's Line 15 Year Old", 12),
        ("발렌타인 라인 12년", "Ballantine's Line 12 Year Old", 15),
        ("발렌타인 라인 12년 6개월", None, None),
        ("발렌타인 라인 12~15년", None, None),
        ("발렌타인 라인 12년 15년", None, None),
        ("글렌파클라스 105 CS", "Glenfarclas 105", None),
        ("다른 브랜드 오리지널 12년", None, 12),
    ]:
        names = display_names(dict(category="whisky", name_ko=ko, name_en=en, age_statement_years=age), rules)
        assert names == dict(name_ko=ko, name_en=en, other_names=[])


def test_whisky_confirms_cs_with_full_title_and_keeps_product_codes():
    names = display_names(dict(category="whisky", name_ko="라프로익 10년 CS 배치 4 #CS22",
                               name_en="Laphroaig Aged 10 Years Cask Strength Batch 4 #CS22"), replacements())
    assert names["name_ko"] == "라프로익 10년 캐스크 스트렝스 배치 4 #CS22"
    assert names["name_en"] == "Laphroaig 10 Year Old Cask Strength Batch 4 #CS22"


def test_grade_order_keeps_sake_line_rice_and_polish_and_wine_grade_distinctions():
    rules = replacements()
    for ko, en, expected_ko, expected_en in [
        ("아후리 키모토 준마이", "Afuri Kimoto Junmai", "아후리 준마이 키모토", "Afuri Junmai Kimoto"),
        ("본 무로카 준마이 다이긴죠 오마치 50", "Born Muroka Junmaidaiginjo Omachi 50",
         "본 준마이 다이긴죠 무로카 오마치 50", "Born Junmai Daiginjo Muroka Omachi 50"),
        ("닷사이 23 준마이 다이긴죠", "Dassai 23 Junmai Daiginjo", "닷사이 23 준마이 다이긴죠",
         "Dassai 23 Junmai Daiginjo"),
        ("닷사이 45", "Dassai 45", "닷사이 45", "Dassai 45"),
    ]:
        result = display_names(dict(category="sake", name_ko=ko, name_en=en), rules)
        assert (result["name_ko"], result["name_en"]) == (expected_ko, expected_en)
        assert display_names(dict(result, category="sake"), rules) == result
    for title in ("리오하 레세르바", "키안티 리제르바"):
        assert display_names(dict(category="wine", name_ko=title), rules)["name_ko"] == title
    wine = display_names(dict(category="wine", name_ko="볼네 1er 크뤼 상트노", name_en="Volnay 1er Cru Santenots"), rules)
    assert wine["name_ko"] == "볼네 프리미에 크뤼 상트노"


def test_volume_cleanup_keeps_numbers_and_does_not_turn_packs_into_single_bottles():
    rules = replacements()
    for title, expected in [
        ("화요 41 750ml", "화요 41"), ("미르 라이트 25도 (375ml)", "미르 라이트 25도"),
        ("운암 32 오크 500ml", "운암 32 오크"), ("약주 20% 1.8L", "약주 20%"),
        ("막걸리 750ml + 300ml", "막걸리 750ml + 300ml"), ("막걸리 2 x 750ml", "막걸리 2 x 750ml"),
        ("막걸리 세트 750ml", "막걸리 세트 750ml"), ("막걸리", "막걸리"),
    ]:
        result = display_names(dict(category="korean_traditional", name_ko=title, abv=17), rules)
        assert result == dict(name_ko=expected, name_en=None, other_names=[])


def test_old_and_new_word_order_collide_in_both_directions_without_overwriting_review():
    source = dict(name_ko="발렌타인 골드 12년", name_en="Ballantine's Gold 12 Year Old")
    new = dict(name_ko="발렌타인 12년 골드", name_en="Ballantine's 12 Year Old Gold")
    confirmed = {("a", "current"): dict(source, result="confirmed")}
    for old, listing, reviews in [(source, new, {}), (new, source, confirmed)]:
        row = dict(product("a"), category="whisky")
        catalog = [["existing", "whisky", "published", None, None, old["name_ko"], old["name_en"], "GB", 40, []]]
        assert prepare_names([row], {"a": listing}, reviews, {}, catalog, {}) == {"a": "name_conflict"}
        assert row["product_names"]["name_ko"] == listing["name_ko"]
        assert row["name_conflicts"]["catalog_ids"] == ["existing"]
        if reviews:
            assert row["name_formatting"] == new
    queue = [dict(product(cid), category="whisky") for cid in ("a", "b")]
    assert prepare_names(queue, {"a": source, "b": new}, {}, {}, [], {}) == {
        "a": "name_conflict", "b": "name_conflict"}
