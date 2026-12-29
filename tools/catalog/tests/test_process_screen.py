import pytest

from tools.catalog.discovery import Catalog, discover
from tools.catalog.inventory import Unavailable
from tools.catalog.process_screen import (
    candidate_links,
    catalog_candidates,
    parse_page,
    producer_pages,
    screen,
)
from tools.catalog.producer_index import listing

TASK = {
    "id": "a",
    "category": "wine",
    "country": "IT",
    "producer": "Estate",
    "name": "Estate Ridge Red",
    "scope": "published",
    "abv": 14,
    "year": None,
    "parent": None,
    "fields": ["no_process_keys"],
}
TITLE = "<title>Red DOC Ridge | Estate</title><h1>Red Ridge</h1>"
STEP = "<p>Fermented in stainless steel tanks.</p>"


def decision(markup, **changes):
    [(iid, route, _refs)] = screen(
        [dict(TASK, **changes)], {"page": parse_page(markup)}
    )
    assert iid == "a"
    return route


def test_sitemap_is_only_a_hint(monkeypatch):
    root = "https://estate.example"
    wine = root + "/en/red-doc-ridge/"
    bad = root + "/en/red-ridge-old"
    blocked = root + "/en/ridge-red-cellar"
    links = [
        wine,
        wine + "#label",
        bad,
        blocked,
        root + "/en/home",
        "https://elsewhere.example/red-ridge",
    ]
    pages = {
        root + "/robots.txt": "User-agent: *\nDisallow: /en/ridge-red-cellar",
        wine: "<title>Estate</title><h1>Home</h1>" + STEP,
    }
    calls = []

    def fetch(url):
        calls.append(url)
        if url == bad:
            raise Unavailable("http_404")
        return pages[url]

    monkeypatch.setattr("tools.catalog.inventory.time.sleep", lambda _: None)
    assert candidate_links(TASK, [wine, root + "/news"]) == [wine]
    found, errors = producer_pages([TASK], root, links, get=fetch)
    assert calls == [root + "/robots.txt", wine, bad]
    assert errors == {bad: "http_404", blocked: "disallowed"}
    assert list(screen([TASK], found)) == [("a", "identity", [])]
    with pytest.raises(ValueError):
        producer_pages([TASK], "http://estate.example", links, get=fetch)


def test_whole_section_includes_other_labels(monkeypatch):
    root = "https://estate.example"
    pages = {
        root + "/robots.txt": "",
        root + "/red-ridge": TITLE + STEP,
        root + "/white": "<title>White</title><h1>White</h1>" + STEP,
    }
    monkeypatch.setattr("tools.catalog.inventory.time.sleep", lambda _: None)
    found, errors = producer_pages(
        [TASK], root, list(pages)[1:], get=pages.__getitem__, whole_section=True
    )
    assert not errors
    assert list(screen([TASK], found)) == [("a", "shared", [root + "/red-ridge"])]


@pytest.mark.parametrize(
    "body",
    [
        "<script>Fermentation in tanks</script><nav>" + STEP + "</nav>",
        "<footer>" + STEP + "</footer><div hidden>" + STEP + "</div>",
        "<p>Cellaring potential: 10-20 years in bottle.</p>",
        "<p>Ideal for aging in bottle for 5 years.</p>",
        "<p>Can be aged for ten years after purchase.</p>",
        "<p>Vinification: will be fermented in oak.</p>",
        "<p>Not aged in oak barrels.</p>",
        "<p>Notes: the palate suggests aged oak.</p>",
        "<p>Oak, vanilla, and a long finish.</p>",
    ],
)
def test_do_not_dispatch_non_claims(body):
    assert decision(TITLE + body) == "no_process"


def test_only_distinct_process_paragraphs_with_boundaries():
    paragraph = "Ageing: at least a year in oak and no less than 6 months in bottle."
    doc = parse_page(
        TITLE + STEP * 2 + "<p>" + paragraph + "</p><p>Goes well with aged cheeses.</p>"
    )
    assert doc.passages == ("Fermented in stainless steel tanks.", paragraph)
    assert (
        decision(TITLE + "<p>Fermented in steel. Can be cellared for years.</p>")
        == "ready"
    )


@pytest.mark.parametrize(
    "tag",
    [
        "<title>Red Ridge Riserva</title><h1>Red Ridge</h1>",
        "<title>Red Ridge</title><h1>Red Ridge</h1><h1>White</h1>",
        "<title>Red Ridge | Other</title><h1>Red Ridge</h1>",
        "<title>Red DOCG Ridge</title><h1>Red DOC Ridge</h1>",
        "<title>Red Ridge</title><h1>Red Ridge 18 months</h1>",
        "<title>Red Ridge</title>",
    ],
)
def test_heading_and_title_are_both_required(tag):
    assert decision(tag + STEP) == "identity"


def test_split_heading_and_competing_matches():
    html = "<title>Red Ridge DOC • Estate</title><h2>Red DOC</h2><h2>Ridge</h2>" + STEP
    page = parse_page(html)
    assert decision(html) == "ready"
    assert decision(html, prior_conflicts=["identity_mismatch"]) == "prior_conflict"
    assert list(screen([TASK], {1: page, 2: page})) == [("a", "ambiguous", [1, 2])]
    assert {r for _, r, _ in screen([TASK, dict(TASK, id="b")], {1: page})} == {
        "ambiguous"
    }
    assert list(screen([TASK], {})) == [("a", "unavailable", [])]


@pytest.mark.parametrize(
    "bad",
    [
        {"year": 2023},
        {"parent": "x"},
        {"scope": "vintage"},
        {"fields": []},
        {"category": "whisky"},
    ],
)
def test_undated_wine_tasks_only(bad):
    with pytest.raises(ValueError):
        list(screen([dict(TASK, **bad)], {}))
    with pytest.raises(ValueError):
        list(screen([TASK, dict(TASK, id="b", producer="Other")], {}))


def test_release_metadata_and_context_separated():
    menu = '<select data-prefix="Vintage"><option>2022</option><option>2018</option></select>'
    doc = parse_page(TITLE + menu + STEP)
    assert doc.years == (2018, 2022)
    assert decision(TITLE + menu + STEP) == "release"
    for body in (
        "<span>Vintage <b>2024</b></span>",
        "<p>Fermented in tanks in 2020.</p>",
        "<select><option>2019</option></select>",
    ):
        assert decision(TITLE + body + STEP) == "release"
        assert not parse_page(TITLE + body + STEP).years
    assert (
        decision(TITLE + STEP + "<h4>Awards 2020</h4><footer>© 2025</footer>")
        == "ready"
    )


@pytest.mark.parametrize("unit", ["lt", "litres", "liters", "L", "litri"])
def test_volume_is_not_a_vintage(unit):
    oak = f"<p>Aged in 2000 {unit} oak barrels.</p>"
    assert decision(TITLE + oak) == "ready"
    dated = TITLE.replace("Ridge |", "Ridge 2000 |") + oak
    page = parse_page(dated)
    assert page.years == (2000,) and not page.context_years
    assert decision(dated) == "release"


def test_bottling_strength_is_not_a_blend_or_range_endpoint():
    assert decision(TITLE + "<p>ABV: 14%</p>" + STEP) == "ready"
    assert decision(TITLE + "<p>14,5% vol</p>" + STEP) == "strength"
    assert decision(TITLE + "<h4>Gradation</h4><p>13.0%</p>" + STEP) == "strength"
    assert decision(TITLE + "<p>85% Cabernet and 15% Merlot</p>" + STEP) == "ready"
    assert decision(TITLE + STEP) == "ready"
    assert parse_page(TITLE + STEP).strengths == ()
    for value in ("12,0 - 13,0 %", "12%–14% vol"):
        html = TITLE + "<h4>Gradation</h4><p>" + value + "</p>" + STEP
        assert decision(html) == "range"
        assert not parse_page(html).strengths


def test_catalog_recall_on_reordered_alias_never_approves_a_merge():
    item = {
        "id": "i",
        "country": "IT",
        "category": "wine",
        "producer_en": "Estate",
        "name_en": "Estate Vigna",
        "aliases": ["Estate Ridge Red"],
    }
    catalog = Catalog(
        [
            item,
            dict(item, id="foreign", country="US"),
            dict(item, id="other", producer_en="Other"),
        ]
    )
    row = listing(
        {
            "label": "Red Ridge DOC",
            "ref": "p",
            "country": "IT",
            "category": "wine",
            "producer": "Estate",
        }
    )
    [result] = catalog_candidates(catalog, [row])
    assert result["prior_ids"] == ["i"] and "prior_ids" not in row
    [candidate] = discover(catalog, [result])
    assert candidate["route"] == "review" and "i" in candidate["catalog_ids"]
    [other] = catalog_candidates(
        catalog, [dict(row, name_en="Estate Red Ridge Riserva")]
    )
    assert other["prior_ids"] == ["i"]
    assert next(discover(catalog, [other]))["route"] == "review"
    [different] = catalog_candidates(catalog, [dict(row, name_en="Estate Red Valley")])
    assert "prior_ids" not in different


@pytest.mark.parametrize("symbol", ["+-", "±", "+/-", "+ / −"])
def test_strength_tolerance_is_a_review_signal_not_another_bottling(symbol):
    html = TITLE + f"<p>14% vol. May vary by {symbol} 0,5% vol.</p>" + STEP
    assert parse_page(html).strengths == (14.0,)
    assert decision(html) == "range"


def test_potential_and_actual_alcohol_have_different_meanings():
    for label in (
        "Gradation 13% vol potential, 7% vol effective",
        "Gradazione 14% vol, di cui 7% vol già svolto",
        "14% vol potential 7% vol effective",
    ):
        html = TITLE + f"<p>{label}</p>" + STEP
        assert parse_page(html).strengths == (7.0,)
        assert decision(html, abv=14) == "strength"
    assert parse_page("<p>Gradation 14% vol potential</p>").strengths == ()
    assert parse_page("<p>14% vol, 7% vol</p>").strengths == (7.0, 14.0)
