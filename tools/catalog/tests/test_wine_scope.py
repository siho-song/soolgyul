import pytest

from tools.catalog.wine_scope import note_routes

TASK = {
    "id": "a",
    "category": "wine",
    "scope": "published",
    "parent": None,
    "year": None,
    "fields": ["no_process_keys", "aroma_tags", "korea_sale_seen"],
}
OLD = {
    "id": "a",
    "ref": "tab",
    "scope": "published",
    "status": "other_vintage",
    "listed": [2018],
}
NEW = {
    "id": "a",
    "ref": "tab",
    "status": "other_vintage",
    "years": [2018],
    "identity_flags": [],
}


def test_suppress_only_same_note_tab_for_pending_parent_sensory_fields():
    first, second = list(
        note_routes({"a": TASK}, [NEW, dict(NEW, ref="another")], [OLD])
    )
    assert first["route"] == "vintage_only" and first["fields"] == ["aroma_tags"]
    assert second["route"] == "review" and not second["repeat"]
    empty = dict(NEW, status="empty", years=[])
    old = dict(OLD, status="empty", listed=[])
    assert next(iter(note_routes({"a": TASK}, [empty], [old])))["route"] == "empty"
    for task in [
        dict(TASK, fields=["korea_sale_seen"]),
        dict(TASK, scope="vintage", year=2018),
        dict(TASK, category="sake"),
    ]:
        assert not list(note_routes({"a": task}, [NEW], [OLD]))


def test_changed_or_ambiguous_notes_keep_the_source_available():
    for old, new in [
        (dict(OLD, id="b"), NEW),
        (dict(OLD, scope="vintage"), NEW),
        (OLD, dict(NEW, years=[2017])),
        (OLD, dict(NEW, scope="vintage", vintage_year=2018)),
        (OLD, dict(NEW, identity_flags=["producer"])),
        (dict(OLD, listed=[]), dict(NEW, years=[])),
        (dict(OLD, listed=[1]), dict(NEW, years=[1])),
        (dict(OLD, status="multiple_notes"), dict(NEW, status="multiple_notes")),
        (dict(OLD, status="read"), dict(NEW, status="read")),
    ]:
        assert next(iter(note_routes({"a": TASK}, [new], [old])))["route"] == "review"
    flagged = dict(TASK, prior_conflicts=["source_conflict"])
    assert next(iter(note_routes({"a": flagged}, [NEW], [OLD])))["route"] == "review"
    with pytest.raises(ValueError, match="duplicate"):
        list(note_routes({"a": TASK}, [NEW, NEW], [OLD]))
    with pytest.raises(ValueError, match="Duplicate"):
        list(note_routes({"a": TASK}, [NEW], [OLD, OLD]))


def bilingual_sheet():
    scales = ""
    for heading, left, right, score in (
        ("당도", "DRY", "SWEET", 3),
        ("바디", "LIGHT", "FULL", 5),
    ):
        marks = "".join(
            f'<span class="{"on" if j <= score else ""}">{j}</span>'
            for j in range(1, 6)
        )
        scales += f'<tr><th>{heading}</th><td><div class="first">{left}</div><div class="last">{right}</div>{marks}</td></tr>'
    return f"""
        <meta property="og:url" content="https://example.test/wine?ps_goid=123" />
        <dl class="detail_con"><dt><strong>레드</strong><span>Red</span></dt>
        <table class="wine-info-cs">
        <tr><th>지역</th><td>칠레 &gt; 센트럴 밸리</td></tr>
        <tr><th>알코올</th><td>12.5%</td></tr>
        <tr><th>테이스팅 노트</th><td>긴 여운<br>오크 숙성</td></tr>
        {scales}</table></dl>
        <table class="wine-detail-cs">
        <tr><th><p>제품설명</p></th></tr><tr><td>체리 향</td></tr>
        <tr><th>와이너리</th></tr><tr><td>다른 설명</td></tr></table>
        <a href="?ps_goid=456">관련 와인</a>"""


def test_sheet_respects_product_and_cell_boundaries():
    from tools.catalog.wine_scope import importer_sheet

    page = bilingual_sheet()
    assert importer_sheet(page, 123) == {
        "status": "read",
        "name": "Red",
        "ko": "레드",
        "abv": "12.5%",
        "region": "칠레 > 센트럴 밸리",
        "description": "체리 향",
        "tasting": "긴 여운 오크 숙성",
        "levels": {"sweetness": 3, "body": 5},
        "level_review": [],
    }
    assert importer_sheet(page, 456)["status"] == "wrong_page"
    assert importer_sheet(page + page, 123)["status"] == "wrong_page"
    for malformed in (
        page.replace("지역", "알코올"),
        page.replace("제품설명", "뉴스"),
        page.replace("오크 숙성", "<script>1</script>"),
        page.replace("</table>", "", 1),
        page.replace("<strong>레드", "<strong></strong><span>Red</span><strong>레드"),
    ):
        assert importer_sheet(malformed, 123)["status"] != "read"


def test_missing_or_ambiguous_scale_never_implies_a_score():
    from tools.catalog.wine_scope import importer_sheet

    for page in (
        bilingual_sheet().replace('class="on">2', 'class="">2', 1),
        bilingual_sheet().replace('class="on"', 'class=""', 3),
        bilingual_sheet().replace("DRY", "SWEET", 1),
        bilingual_sheet().replace(">5</span>", ">4</span>", 1),
        bilingual_sheet().replace('class="">4', 'class="off">4', 1),
    ):
        result = importer_sheet(page, 123)
        assert result["levels"] == {"body": 5}
        assert result["level_review"] == ["sweetness"]
