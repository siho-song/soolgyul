import json

import pytest

from tools.catalog.discovery import Catalog, discover, read, run
from tools.catalog.inventory import Headings, Unavailable, identify, refresh


ROOT = "https://producer.example"
LIST = ROOT + "/list"
ITEM = ROOT + "/spirit/a"
SPIRIT = dict(url=LIST, category="whisky", country="GB", producer="Brand",
              item="/spirit/[^/]+", title=r"(?P<name>Brand .+) - Distiller")
WINE = dict(url=LIST, category="wine", country="NZ", producer="Estate",
            item="/wine/[^/]+", group_heading=True, regions=["Hill"],
            title=r"(?P<vintage>\d{4}|Non)(?: Vintage)? (?P<name>Estate [^,]+)(?:, New Zealand)?")
FIRST = '<a href="/spirit/a">12 Years Batch 13</a>'
DETAIL = "<title>Brand 12 Years Batch 13 - Distiller</title><h1>12 Years</h1><h2>Batch 13</h2>"


@pytest.fixture
def site(tmp_path, monkeypatch):
    monkeypatch.setattr("tools.catalog.inventory.time.sleep", lambda n: None)
    (tmp_path / "inputs.jsonl").write_text('{"ref":"old","category":"wine","name_en":"Old"}\n')
    calls = []
    pages = {ROOT + "/robots.txt": "User-agent: *\nAllow: /", LIST: FIRST, ITEM: DETAIL}

    def get(url):
        calls.append(url)
        response = pages[url]
        if isinstance(response, Unavailable):
            raise response
        return response
    return pages, calls, get


def test_scoped_list_cache_and_detail_change(tmp_path, site):
    pages, calls, get = site
    pages[LIST] += '''
        <a href="/spirit/a#top">12 Years Batch 13</a>
        <a href="https://other.example/spirit/b">Ad</a>
        <a href="/spirit/a?session=restricted">Tracking</a>
        <a href="/news">News</a>'''
    a, b, c, d = (tmp_path / name for name in "abcd")
    [event] = refresh(a, tmp_path, [SPIRIT], get=get, now=1)
    assert event["listed"] == event["requested"] == calls.count(ITEM) == 1
    assert not any("https://" in f.read_text() or "Ad" in f.read_text() for f in a.iterdir())
    [row, old] = read([a / "inputs.jsonl"])
    assert row["name_en"] == "Brand 12 Years Batch 13" and not row["issues"]
    assert old["ref"] == "old" and not row["fields"]
    refresh(b, a, [SPIRIT], get=get, now=2)
    assert calls.count(ITEM) == 1
    pages[LIST] = FIRST.replace("13", "14")
    pages[ITEM] = DETAIL.replace("13", "14")
    refresh(c, b, [SPIRIT], get=get, now=3)
    [new, _] = read([c / "inputs.jsonl"])
    assert new["ref"] == row["ref"] and new["name_en"].endswith("14")
    assert calls.count(ITEM) == 2
    refresh(d, c, [SPIRIT], get=get, now=3 + 7 * 86400)
    assert calls.count(ITEM) == 3


def test_no_deletion_on_partial_lists_and_failed_sections(tmp_path, site):
    pages, _, get = site
    a, b, c = (tmp_path / name for name in "abc")
    refresh(a, tmp_path, [SPIRIT], get=get)
    pages[LIST] = "<html></html>"
    [event] = refresh(b, a, [SPIRIT], get=get)
    assert event["failure"] == "no_items"
    assert (a / "inputs.jsonl").read_bytes() == (b / "inputs.jsonl").read_bytes()
    pages[LIST] = '<a href="/spirit/b">12 Years Batch 14</a>'
    pages[ROOT + "/spirit/b"] = DETAIL.replace("13", "14")
    [event] = refresh(c, b, [SPIRIT], get=get)
    assert event["not_listed"] == 1
    assert {r["status"] for r in read([c / "inventory.jsonl"])} == {"not_listed", "read"}
    assert len(list(read([c / "inputs.jsonl"]))) == 3


def test_access_limits_and_retry(tmp_path, site):
    pages, calls, get = site
    pages[LIST] += '<a href="/spirit/b">12 Years Batch 14</a>'
    pages[ITEM] = Unavailable("http_429")
    a, b, c = (tmp_path / name for name in "abc")
    first, second = refresh(a, tmp_path, [SPIRIT, dict(SPIRIT, url=LIST + "2")], get=get)
    assert first["counts"] == {"http_429": 1, "stopped": 1}
    assert second["failure"] == "stopped" and LIST + "2" not in calls
    pages[ITEM] = DETAIL
    [event] = refresh(b, a, [SPIRIT], limit=1, get=get)
    assert event["counts"] == {"read": 1, "limit": 1}
    pages[ROOT + "/spirit/b"] = DETAIL.replace("13", "14")
    [event] = refresh(c, b, [SPIRIT], limit=1, get=get)
    assert event["counts"] == {"reused": 1, "read": 1}


def test_blocked_section_never_requested(tmp_path, site):
    pages, calls, get = site
    pages[ROOT + "/robots.txt"] = "User-agent: *\nDisallow: /list"
    [event] = refresh(tmp_path / "run", tmp_path, [SPIRIT], get=get)
    assert event["failure"] == "disallowed" and LIST not in calls


def test_broken_link_retains_explicit_listing_and_rechecks_after_cooldown(tmp_path, site):
    pages, calls, get = site
    url = ROOT + "/wine/2023"
    pages[LIST] = '<h2>Estate Hill Red</h2><a href="/wine/2023">2023 Vintage</a>'
    pages[url] = Unavailable("http_404")
    a, b, c = (tmp_path / name for name in "abc")
    refresh(a, tmp_path, [WINE], get=get, now=1)
    [row, _] = read([a / "inputs.jsonl"])
    assert row["issues"] == ["detail_unavailable"] and row["vintage_year"] == 2023
    refresh(b, a, [WINE], get=get, now=10)
    assert calls.count(url) == 1
    pages[url] = "<title>2023 Estate Hill Red</title><h1>2023 Red</h1>"
    refresh(c, b, [WINE], get=get, now=1 + 86400 * 7)
    [new, _] = read([c / "inputs.jsonl"])
    assert new["ref"] == row["ref"] and new["name_en"] == "Estate Red" and not new["issues"]


@pytest.mark.parametrize("label, heading, group, issue", [
    ("2022 Vintage", "2023 Red", "Estate Hill Red", "vintage_scope"),
    ("2023 Vintage", "2022 Red", "Estate Hill Red", "vintage_scope"),
    ("2023 Vintage", "2023 Reserve Red", "Estate Hill Red", "detail_identity"),
    ("2023 Vintage", "2023 Red", "Estate Hill Reserve Red", "listing_identity"),
])
def test_release_scope_requires_agreement(label, heading, group, issue):
    doc = Headings()
    doc.feed(f"<title>2023 Vintage Estate Hill Red, New Zealand</title><h1>{heading}</h1>")
    assert issue in identify(WINE, [label], doc, [group])["issues"]


def test_edition_missing_from_title_does_not_match_generic_record():
    doc = Headings()
    doc.feed("<title>Brand 35 Years - Distiller</title><h1>35 Years</h1><h2>2024 Edition</h2>")
    row = identify(SPIRIT, ["35 Years 2024 Edition"], doc)
    assert row["name_en"].endswith("2024 Edition") and "release_scope" in row["issues"]
    assert row["vintage_year"] is None


def test_short_heading_cannot_drop_reserve_from_vintage():
    doc = Headings()
    doc.feed("<title>2023 Estate Reserve Red</title><h1>2023 Red</h1>")
    row = identify(WINE, ["2023 Vintage"], doc, ["Estate Reserve Red"])
    assert "detail_identity" in row["issues"]
    assert row["name_en"] == "Estate Reserve Red"


def test_inline_names_limit_scope_and_retain_weak_matches(tmp_path, site):
    pages, _, get = site
    spec = dict(url=LIST, producer="양조장", category="korean_traditional", country="KR",
                inline="h2", lang="ko", item="양조장 .+")
    pages[LIST] = "<h2>양조장 17, 양조장 XP, 광고</h2>"
    a = tmp_path / "a"
    [event] = refresh(a, tmp_path, [spec], get=get)
    assert event["listed"] == 2 and event["requested"] == 0
    catalog = Catalog([dict(id="p", producer_ko="양조장", name_ko="양조장 X.Premium",
                            country="KR", category="korean_traditional")])
    tasks = list(discover(catalog, (r for r in read([a / "inputs.jsonl"]) if r["ref"] != "old")))
    assert all(t["route"] == "review" for t in tasks)
    assert sum("possible_duplicate" in t["issues"] for t in tasks) == 1


def test_unavailable_section_blocks_reusing_addition_approval(tmp_path, site):
    pages, _, get = site
    a, b = tmp_path / "a", tmp_path / "b"
    (tmp_path / "snapshot_0.jsonl").write_text(json.dumps(
        ["id", "wine", "published", None, None, None, "Old", "NZ", 12, [], False, "Estate", None]))
    refresh(a, tmp_path, [SPIRIT], get=get)
    run(a, tmp_path)
    candidate = next(r for r in read([a / "discovery.jsonl"]) if r["category"] == "whisky")
    decision = dict(field="catalog_identity", result="confirmed", reason="test", action="new_product",
                    basis=candidate["basis"], candidate_id=candidate["candidate_id"],
                    domestic_evidence="record1", identity_evidence="record2")
    (a / "out_1.jsonl").write_text(json.dumps(decision))
    pages[LIST] = Unavailable("http_503")
    refresh(b, a, [SPIRIT], get=get)
    run(b, tmp_path, [a])
    task = next(r for r in read([b / "discovery.jsonl"]) if r["category"] == "whisky")
    assert task["unavailable_refs"] == candidate["refs"]
    assert task["previous_result"] == "confirmed" and not task["addition_review"]
