import io
import json
import sqlite3

import pytest

from tools.catalog.evidence import backup, counts, main
from tools.catalog.evidence_import import import_jobs, import_links
from tools.catalog.evidence_replay import replay
from tools.catalog.evidence_store import (
    ROOT,
    archive,
    capture,
    lookup,
    public_url,
    record,
)
from tools.catalog.inventory import refresh, save
from tools.catalog.research_batch import plan, stage
from tools.catalog.tests.test_inventory import DETAIL, FIRST, ITEM, LIST, SPIRIT
from tools.catalog.tests.test_inventory import ROOT as SITE
from tools.catalog.tests.test_research_batch import (
    claim,
    scoped_reading,
    write_checkpoint,
)

BASE = {
    "id": "a",
    "scope": "published",
    "job": "2026-12-28_test",
    "origin": "entry/1",
    "field": "aroma_tags",
    "collected_at": "2026-12-28",
    "url": "https://producer.test/product?id=3&utm_source=x",
    "expression": "레몬",
    "section": "aroma",
}


def test_technical_sheet_url_keeps_numeric_selectors_only():
    url = "https://producer.test/pdf/?lang=fr&post=1391&type=3&preview=1"
    assert public_url(url + "&utm_campaign=x#page=1") == url + "#page=1"
    assert public_url(url) != public_url(url.replace("1391", "1392"))
    assert (
        public_url("https://producer.test/pdf/?post=unlisted&type=private&preview=abc")
        == "https://producer.test/pdf/"
    )


def test_sources_dedup_and_field_isolation(tmp_path):
    path = tmp_path / "archive.sqlite3"
    with archive(path) as db:
        first = capture(db, BASE)
        assert capture(db, BASE) == first
        assert capture(db, dict(BASE, expression="배")) == first
        assert len(lookup(db, BASE, "aroma_tags")) == 2
        assert not lookup(db, BASE, "finish_tags")
        assert not lookup(db, dict(BASE, ml=750), "aroma_tags")
        ed = dict(
            BASE,
            scope="vintage",
            year=2020,
            parent="wine",
            ml=750,
            market="KR",
            release="blue",
        )
        capture(db, ed)
        for change in (
            {"year": 2021},
            {"parent": "other"},
            {"ml": 700},
            {"market": "JP"},
            {"release": "red"},
        ):
            assert not lookup(db, dict(ed, **change), "aroma_tags")
        assert len(lookup(db, ed, "aroma_tags")) == 1
        assert counts(db)["bodies"] == {}
        assert public_url(BASE["url"]) == "https://producer.test/product?id=3"
        assert public_url("https://producer.test?wid=10") != public_url(
            "https://producer.test?wid=11"
        )
    assert path.stat().st_mode & 0o077 == 0


@pytest.mark.parametrize(
    "change",
    [
        {"url": "https://user:secret@host.test"},
        {"url": "https://host.test/?token=test"},
        {"url": "https://host.test/?X-Amz-Signature=test"},
        {"value": {"token": "sensitive"}},
        {"excerpt": "unapproved"},
        {"excerpt": "not a boolean", "raw_preservation_allowed": "true"},
        {"year": 2021},
        {"scope": "vintage", "year": 2021},
        {"year": 2021, "vintage_year": None},
        {"scope": "release"},
        {"origin": "cookie=unsafe"},
    ],
)
def test_invalid_input_rolls_back_whole_batch(tmp_path, monkeypatch, change):
    path = tmp_path / "test.db"
    monkeypatch.setattr(
        "sys.stdin",
        io.StringIO(json.dumps(BASE) + "\n" + json.dumps(dict(BASE, **change))),
    )
    with pytest.raises(ValueError):
        main(["--db", str(path), "capture"])
    with archive(path) as db:
        assert not counts(db)["records"] and not counts(db)["documents"]


def test_cli_retains_versions_privately_and_exports_only_by_request(
    tmp_path, monkeypatch, capsys
):
    path = tmp_path / "archive.sqlite3"
    pdf = tmp_path / "sheet.pdf"
    pdf.write_bytes(b"%PDF-1.4\nsynthetic")
    rows = [
        dict(BASE, raw_preservation_allowed=True, excerpt=t)
        for t in ("excerpt one", "excerpt two")
    ]
    rows.append(dict(BASE, raw_preservation_allowed=True, pdf=str(pdf)))
    monkeypatch.setenv("SOOL_EVIDENCE_DB", str(path))
    for i in range(2):
        monkeypatch.setattr(
            "sys.stdin", io.StringIO("\n".join(json.dumps(r) for r in rows))
        )
        main(["capture"])
        res = json.loads(capsys.readouterr().out)
        assert res["documents"] == [1, 2, 3] and (res["changes"] == 0) == bool(i)
    main(["lookup", "--id", "a", "--scope", "published", "--field", "aroma_tags"])
    entries = [json.loads(s) for s in capsys.readouterr().out.splitlines()]
    assert len(entries) == 3 and all(
        "excerpt" not in s and s["processed"]["review_only"] for s in entries
    )
    main(["lookup", "--record", "1", "--body"])
    assert json.loads(capsys.readouterr().out)["excerpt"] == "excerpt one"
    dest = tmp_path / "export.pdf"
    main(["export", "3", str(dest)])
    assert dest.read_bytes() == pdf.read_bytes() and not dest.stat().st_mode & 0o077
    with pytest.raises(FileExistsError):
        main(["export", "3", str(dest)])
    with archive(path) as db:
        copy = tmp_path / "backup.db"
        assert backup(db, copy) == counts(db)
        with pytest.raises(FileExistsError):
            backup(db, copy)
    with archive(copy) as db:
        assert counts(db)["bodies"] == {"pdf": 1, "text": 2}


def test_catalog_db_is_never_an_archive(tmp_path):
    foreign = tmp_path / "other.db"
    db = sqlite3.connect(foreign)
    db.execute("CREATE TABLE catalog(id INTEGER)")
    db.close()
    original = foreign.read_bytes()
    link = tmp_path / "link"
    link.symlink_to(foreign)
    for path in (tmp_path / "rows.sqlite3", foreign, link):
        with pytest.raises(ValueError), archive(path):
            pass
    assert original == foreign.read_bytes() and not (tmp_path / "rows.sqlite3").exists()


def test_grape_dictionary_revision_is_review_only_and_preserves_original(tmp_path):
    (tmp_path / "senses.json").write_bytes(
        (ROOT / "catalog/dictionary/senses.json").read_bytes()
    )
    wine = tmp_path / "wine.json"
    wine.write_text('{"grapes":[]}')
    with archive(tmp_path / "db") as db:
        grape = dict(
            BASE,
            field="grape_shares",
            grape_variety_keys=["x"],
            grape_shares={"x": 100},
        )
        capture(db, grape)
        capture(db, dict(grape, grape_shares={"x": 99}))
        assert replay(db, tmp_path) == {"missing_keys": 2}
        wine.write_text('{"grapes":[{"key":"x"}]}')
        assert replay(db, tmp_path) == {"review": 1, "check_composition": 1}
        assert not replay(db, tmp_path)
        assert counts(db)["processed_versions"] == 4
        assert len(lookup(db, grape, "grape_shares")) == 2
        assert all(
            json.loads(r[0])["review_only"]
            for r in db.execute("select output from processing")
        )


def test_links_are_not_confirmed_and_changed_history_survives(tmp_path):
    job = tmp_path / "2026-12-28_source_search"
    job.mkdir()
    item = {"id": "a", "scope": "published", "seq": 1, "field": "aroma_tags"}
    for name in ("queue", "search"):
        save(job / (name + ".jsonl"), [item])
    urls = [BASE["url"], public_url(BASE["url"]), "https://bad.test?token=fake"]
    links = tmp_path / "links"
    save(links, [dict(item, urls=urls, query="Producer A")])
    with archive(tmp_path / "db") as db:
        stat = import_links(db, job, links)
        assert stat == {"queries": 1, "links": 1, "discarded": 1}
        assert counts(db)["records"] == {"lead": 1, "query": 1}
        file = job / "out_1.jsonl"
        for result in ("confirmed", "deferred"):
            save(file, [dict(item, result=result)])
            assert import_jobs(db, [job]) == {"history": 1}
        assert import_jobs(db, [job]) == {"unchanged_files": 1}
        assert counts(db)["records"]["history"] == 2


def test_plan_separates_unscoped_context_and_refreshes_without_changing_assignments(
    tmp_path,
):
    write_checkpoint(tmp_path)
    path = tmp_path / "private"
    job = tmp_path / "job"
    with archive(path) as db:
        record(db, "prev", "1", {"id": "a"}, "aroma_tags", "candidate", {})
        capture(db, dict(BASE, id="c"))
    result = plan(tmp_path, [], job, 2, 2, evidence_db=path)
    assert result["local_first"] == 2 and result["selected_fields"] == 8
    rows = [
        json.loads(s) for s in (job / "local_evidence.jsonl").read_text().splitlines()
    ]
    assert (
        rows[0]["records"] == [2]
        and rows[1]["context_records"] == [1]
        and not rows[1]["records"]
    )
    old = (job / "inputs.jsonl").read_bytes()
    with archive(path) as db:
        capture(db, BASE)
    plan(tmp_path, [], job, 2, 2, evidence_db=path)
    assert old == (job / "inputs.jsonl").read_bytes()
    assert not any("https://" in f.read_text() for f in job.iterdir())


def test_stage_archives_before_temp_cleanup_without_leaking_sources(tmp_path):
    path = tmp_path / "private"
    job = tmp_path / "2026-12-28_run"
    job.mkdir()
    temp, src = tmp_path / "temp", tmp_path / "raw"
    task, row = scoped_reading(1)
    save(job / "inputs.jsonl", [task])
    save(src, [row])
    assert stage(job, temp, [src], "terra", evidence_db=path)["products"] == 1
    with archive(path) as db:
        assert counts(db)["records"] == {"passage": 1, "reading": 1}
        assert counts(db)["bodies"] == {}
    save(
        temp / "terra/output",
        [{"id": task["id"], "case": 1, "answers": {"finish_tags": claim()}}],
    )
    stage(job, temp, [src], "sol", evidence_db=path)
    stage(job, temp, [src], "finish", evidence_db=path)
    assert not any(
        "https://" in f.read_text() for f in [*job.iterdir(), temp / "terra/input"]
    )
    with archive(path) as db:
        assert counts(db)["records"] == {"passage": 1, "reading": 1, "decision": 1}
        assert (
            db.execute(
                "SELECT count(*) FROM document WHERE body IS NOT NULL"
            ).fetchone()[0]
            == 0
        )


def test_inventory_lists_are_not_bottle_claims(tmp_path, monkeypatch):
    path = tmp_path / "private"
    job = tmp_path / "job"
    monkeypatch.setattr("tools.catalog.inventory.time.sleep", lambda _: None)
    pages = {SITE + "/robots.txt": "User-agent: *\nAllow: /", LIST: FIRST, ITEM: DETAIL}
    save(tmp_path / "inputs.jsonl", [])
    refresh(job, tmp_path, [SPIRIT], now=1, get=pages.__getitem__, evidence_db=path)
    with archive(path) as db:
        assert counts(db)["records"] == {"listing": 2}
        assert counts(db)["bodies"] == {}
        assert all(r[0] == "listing" for r in db.execute("select scope from record"))
    assert not any("https://" in f.read_text() for f in job.iterdir())


def test_vintage_context_excludes_other_years_and_parents(tmp_path):
    from tools.catalog.evidence_replay import prior

    task = {
        "case": 1,
        "scope": "vintage",
        "id": "wine-20",
        "parent": "wine",
        "year": 2020,
        "fields": ["aroma_tags"],
    }
    with archive(tmp_path / "db") as db:
        for row in (
            task,
            dict(task, scope=None),
            dict(task, scope=None, year=2021),
            dict(task, scope=None, parent="wrong"),
            dict(task, id="wine", parent=None),
        ):
            record(db, "old", "line", row, "aroma_tags", "observation", {})
        [match] = prior(db, [task], "new")
        assert match["records"] == [1]
        assert match["context_records"] == [5, 2]


@pytest.mark.parametrize("scope", ["vintage", "missing_vintage"])
def test_parent_year_exports_are_context_only(tmp_path, scope):
    from tools.catalog.evidence_replay import prior

    task = {
        "case": 1,
        "scope": scope,
        "id": "bottle" if scope == "vintage" else "wine",
        "parent_id": "wine",
        "vintage_year": 2021,
        "fields": ["abv_percent"],
    }
    src = {"id": "wine", "scope": "vintage", "year": 2021, "market": "GB", "ml": 750}
    with archive(tmp_path / "db") as db:
        for row in (
            src,
            dict(src, scope=None),
            dict(src, year=2020),
            dict(src, parent="other"),
            dict(src, id="different"),
            dict(src, year=None),
            dict(src, release="second", market="KR"),
        ):
            record(db, "old", "line", row, "abv_percent", "observation", {})
        record(db, "new", "line", src, "abv_percent", "observation", {})
        record(db, "old", "line", src, "abv_percent", "lead", {})
        record(db, "old", "line", src, "grape_shares", "observation", {})
        [match] = prior(db, [task], "new")
        assert match["parent_id"] == "wine" and match["vintage_year"] == 2021
        assert match["records"] == [] and match["passages"] == 0
        assert match["context_records"] == [7, 2, 1]
        assert not list(prior(db, [dict(task, vintage_year=2022)], "new"))
        assert not list(
            prior(
                db,
                [
                    dict(
                        task,
                        scope="published",
                        id="wine",
                        parent_id=None,
                        vintage_year=None,
                    )
                ],
                "new",
            )
        )


def test_individual_and_note_files_preserve_expressions_without_raw_context(tmp_path):
    job = tmp_path / "2026-12-20_search"
    job.mkdir()
    save(
        job / "wine_individual_1.jsonl",
        [
            {
                "id": "wine",
                "field": "aroma_tags",
                "result": "deferred",
                "reason": "insufficient",
            }
        ],
    )
    save(
        job / "notes.jsonl",
        [
            {
                "id": "wine",
                "observations": [
                    {
                        "section": "aroma",
                        "expression": "plum",
                        "context": "sensitive prose",
                    }
                ],
            }
        ],
    )
    with archive(tmp_path / "db") as db:
        assert import_jobs(db, [job]) == {"individual": 1, "observation": 1}
        assert not db.execute(
            "SELECT 1 FROM record WHERE payload LIKE '%sensitive%'"
        ).fetchone()


@pytest.mark.parametrize(("address", "param", "value"), [
    ("https://www.zennihon.co.kr/sake_brands/", "bmode", "view"),
    ("https://www.meimonshu.jp/xp_sake/", "lid", "2530"),
    ("https://www.mitobesake.com/wp/", "page_id", "137"),
    ("https://matsuishuzo.com/", "pid", "171646103"),
    ("https://matsuishuzo.com/", "mode", "f13"),
    ("https://moritasake.com/products", "cat_id", "84"),
    ("https://ginban.co.jp/products", "cat_id", "57"),
    ("https://ginban.co.jp/products", "kura_id", "4"),
    ("https://www.jozen.co.jp/top/items/item.asp", "o", "12345"),
    ("https://www.takarashuzo.co.jp/tkr-shohin/cmn_p_detail.php", "p_prodid", "1234"),
    ("https://www.meimonshu.jp/modules/sakemap3/index.php", "lid", "2530"),
    ("https://kizakura.co.jp/ja/product_introduction/info.php", "type", "items3"),
    ("https://www.shigemasu.jp/view/item/000000000035", "category_page_id", "all_items"),
    ("https://www.niigata-meijo.com/item_info.asp", "itd", "25"),
    ("https://www.chiyomusubi.co.jp/products/list", "category_id", "34"),
    ("https://www.ayakiku.com/", "pid", "123456789"),
    ("https://shop.sake-japan.jp/", "pid", "123456789"),
    ("https://kikunotsukasa.shop-pro.jp/", "pid", "234567891"),
    ("https://www.umikiwhisky.com/", "language", "en"),
    ("https://shop.tamada-sake.com/en/products/sake", "variant", "12345678901234"),
    ("https://www.diwinetaste.com/english/WineForm.php", "wd", "123"),
    ("https://wine.co.za/wine/wine-pdf.aspx", "WINEID", "12345"),
    ("https://thesool.com/front/find/M000000082/view.do", "productId", "AB12345678"),
    ("https://thesool.com/front/publication/M000000066/view.do", "publicationId", "A123456789"),
    ("https://www.farrvintners.com/wine.php", "wine", "4321"),
    ("https://www.internationalwinechallenge.com/canopy/beverage_details", "sid", "6689"),
    ("https://www.jeanclaudeboisset.com/en/our-wines.r-594/nuits-saint-georges.v-18542.html",
     "id_millesime", "43"),
    ("https://www.gordonandmacphail.com/our-whiskies/test", "hsLang", "en-gb"),
])
def test_public_identifiers_have_endpoint_and_value_limits(address, param, value):
    url = f"{address}?{param}={value}"
    assert public_url(url + "&utm_campaign=ignore") == url
    assert public_url(url + "bad") == address
    assert public_url(f"https://other.test/?{param}={value}") == "https://other.test/"
    if param != "hsLang":
        outside = address + ("/extra" if param == "variant" else "extra")
        assert public_url(f"{outside}?{param}={value}") == outside


def test_html_sheet_selectors_remain_distinct_in_document_store(tmp_path):
    base = "https://ft.boisset.fr/pdf/pdf_fiche_jcb.php"
    first = base + "?id_lang=2&amp;id_millesime=43&amp;id_vin=18542&amp;view=#page=1"
    assert public_url(first) == base + "?id_lang=2&id_millesime=43&id_vin=18542#page=1"
    with archive(tmp_path / "archive.db") as db:
        a = capture(db, dict(BASE, url=first))
        assert a == capture(db, dict(BASE, url=public_url(first)))
        assert a != capture(db, dict(BASE, url=first.replace("43", "44")))
        assert a != capture(db, dict(BASE, url=first.replace("18542", "18543")))


def test_only_the_public_same_site_wine_pdf_link_survives():
    from urllib.parse import urlencode

    base = "https://www.alliancewine.com/umbraco/Surface/Pdf/DownloadPdf"
    target = "https://www.alliancewine.com/estate/saumur-blanc-2020-6418?altTemplate=winePdf"
    params = dict(culture="en-GB", pageName="saumur-blanc_2020_6418", url=target)
    u = base + "?" + urlencode(params)
    assert public_url(public_url(u)) == u
    for unsafe in (target.replace("www.", "other."), target + "&x=1", target.replace("estate", "..")):
        assert public_url(base + "?" + urlencode(dict(url=unsafe))) == base
    with pytest.raises(ValueError):
        public_url(u + "&amp;token=private")


def test_unknown_selectors_are_not_silently_lost_or_printed_at_capture(tmp_path):
    with archive(tmp_path / "archive.db") as db:
        with pytest.warns(UserWarning, match="출처 주소") as caught:
            key = capture(db, dict(BASE, url="https://other.test/product?sid=opaque-value&id=31"))
        assert "opaque-value" not in str(caught[0].message)
        payload = db.execute("select payload from record where doc=?", (key,)).fetchone()[0]
        assert json.loads(payload)["check_source_locator"] and "opaque-value" not in payload
        assert db.execute("select url from document where id=?", (key,)).fetchone()[0] == "https://other.test/product?id=31"


def test_replay_preserves_notes_and_respects_sections(tmp_path):
    with archive(tmp_path / "db") as db:
        for n, (field, note) in enumerate([
            ("aroma_tags", dict(section="aroma_tags", expression="우아함")),
            ("finish_tags", dict(section="finish_tags", expression="clean FINISH")),
            ("aroma_tags", dict(section="finish", expression="레몬")),
            ("aroma_tags", dict(section="aroma", expression="레몬", withdrawn=True)),
            ("aroma_tags", dict(section="aroma", expression="레몬", item_id="other")),
        ]):
            record(db, "capture", str(n), BASE, field, "archived_expression", note)
        assert replay(db) == {"review": 1, "unmapped": 1, "no_input": 3}
        assert not replay(db)
        first, second, *_ = [json.loads(row[0]) for row in db.execute(
            "select output from processing order by record")]
        assert first["expressions"][0]["role"] == "overall_character"
        assert first["expressions"][0]["candidate"] is None
        assert second["expressions"][0]["candidate"] == "clean_finish"


def test_supplemented_note_counts_once_in_research_packet(tmp_path):
    from tools.catalog.evidence_replay import prior

    task = dict(case=1, id="wine", scope="published", fields=["aroma_tags"])
    with archive(tmp_path / "db") as db:
        old = dict(archive=2, position=31, basis=0, review_only=True)
        for value in (old, dict(old, source_vintage_year=2020), dict(old, basis=1)):
            record(db, "old", "line", dict(id="wine"), "aroma_tags", "archived_note", value)
        [match] = prior(db, [task], "new")
        assert match["context_records"] == [3, 2] and not match["records"]


def test_partial_locator_flag_stays_with_affected_passage_only(tmp_path):
    from tools.catalog.evidence_store import research

    task = dict(id="wine", scope="published", fields=["aroma_tags"])
    refs = [dict(note="private", url="https://other.test/product?" + query) for query in
            ("id=1&variant=opaque-value", "id=2&utm_source=campaign")]
    raw = {1: dict(id="wine", answers={}, evidence=refs)}
    with archive(tmp_path / "db") as db, pytest.warns(UserWarning, match="출처 주소"):
        research(db, "2026-12-31_test", {1: task}, raw)
        rows = [json.loads(r[0]) for r in db.execute("select payload from record order by id")]
        assert rows == [{"check_source_locator": True}, {}]


def test_sake_identifiers_distinguish_brewery_and_bottle():
    ginban = "https://ginban.co.jp/products?cat_id=57&kura_id=4"
    assert public_url(ginban.replace("&", "&amp;")) == ginban
    assert public_url(ginban.replace("kura_id=4", "kura_id=5")) != ginban
    assert public_url(ginban.replace("cat_id=57", "cat_id=58")) != ginban
    assert public_url("https://moritasake.com/products?kura_id=4") == "https://moritasake.com/products"
    niigata = "https://www.niigata-meijo.com/item_info.asp?itd="
    assert public_url(niigata + "59") != public_url(niigata + "13")
    chiyo = "https://www.chiyomusubi.co.jp/products/list?category_id=36"
    assert public_url(chiyo) == chiyo
