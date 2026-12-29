from datetime import date
from io import BytesIO
import json
from zipfile import ZipFile

import pytest

from tools.catalog.declarations import (
    COLUMN_NAMES,
    abbreviated_wine_matches,
    declarations,
    verified_parts,
    wine_filing_candidates,
)

ROW = {
    "B": "가공식품",
    "D": "홍길동 2021",
    "E": "Estate Red",
    "F": "과실주",
    "G": "Estate",
    "H": "2026-08-01",
    "J": "프랑스",
    "N": "포도원액,무수아황산",
}


def test_separate_estate_name_selects_every_matching_parent_for_review():
    product = dict(
        id="p",
        category="wine",
        country="IT",
        producer_en="Tenuta Aurora",
        name_en="Tenuta Aurora Sole Riserva",
        aliases=["Tenuta Aurora Sole Riserva"],
    )
    other = dict(
        product, id="q", name_en="Sole", aliases=["Tenuta Aurora Sole Riserva"]
    )
    filing = dict(
        ref="F-1",
        producer_en="AZ. TENUTA AURORA S.R.L.",
        country="IT",
        name_en="Sole Riserva",
        category="wine",
        filing_type="과실주",
    )
    products = [product, other, dict(product, id="v", parent_id="p", vintage_year=2014)]
    assert list(abbreviated_wine_matches(products, [filing])) == [("F-1", ["p", "q"])]
    for change in (
        dict(name_en="Sole"),
        dict(name_en="Sole Riserva 2014"),
        dict(country="FR"),
        dict(country=None),
        dict(producer_en="Aurora"),
        dict(producer_en=None),
        dict(filing_type="청주"),
        dict(category="sake"),
    ):
        assert not list(abbreviated_wine_matches(products, [dict(filing, **change)]))


def exported(*rows):
    content = BytesIO()
    with ZipFile(content, "w") as book:
        xml = [
            '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>'
        ]
        for number, entry in enumerate(rows, 1):
            xml.append("<row>")
            for key, value in entry.items():
                xml.append(
                    f'<c r="{key}{number}" t="inlineStr"><is><t>{value}</t></is></c>'
                )
            xml.append("</row>")
        xml.append("</sheetData></worksheet>")
        book.writestr("xl/worksheets/sheet1.xml", "".join(xml))
    return content.getvalue()


def parse(book, total):
    return list(
        declarations(book, "과실주", date(2026, 8, 1), date(2026, 8, 31), total)
    )


def test_repeated_filings_keep_counts_and_dates_without_inferring_a_vintage():
    rows = [dict(ROW, C="업체"), ROW, dict(ROW, H="2026-08-31")]
    a = parse(exported(COLUMN_NAMES, *rows), 3)
    assert a == parse(exported(COLUMN_NAMES, *reversed(rows)), 3)
    assert [r["count"] for r in a] == [2, 1]
    assert a[0]["ref"] != a[1]["ref"] and a[0]["ingredients"] == ROW["N"]
    assert "업체" not in str(a) and "vintage_year" not in a[0]
    assert parse(exported(COLUMN_NAMES, ROW), 1)[0]["ref"] == a[0]["ref"]


@pytest.mark.parametrize(
    "head,row,total",
    [
        (dict(COLUMN_NAMES, H="소비기한"), ROW, 1),
        (COLUMN_NAMES, dict(ROW, H="2026-09-01"), 1),
        (COLUMN_NAMES, dict(ROW, F="약주"), 1),
        (COLUMN_NAMES, dict(ROW, D="", E=""), 1),
        (COLUMN_NAMES, ROW, 2),
    ],
)
def test_changed_columns_incomplete_or_unrelated_exports_are_rejected(head, row, total):
    with pytest.raises(ValueError):
        parse(exported(head, row), total)


def test_split_replay_checks_both_days_and_parent_total(tmp_path):
    a, b = date(2026, 8, 1), date(2026, 8, 2)

    def part(start, end, total, **extra):
        path = tmp_path / f"과실주_{start}_{end}.json"
        path.write_text(
            json.dumps(
                dict(
                    kind="과실주",
                    code="C",
                    start=str(start),
                    end=str(end),
                    total=total,
                    **extra,
                )
            )
        )
        return path.with_suffix(".jsonl")

    def load():
        return list(verified_parts(tmp_path, "과실주", a, b))

    part(a, b, 2, split=True)
    day1 = part(a, a, 2, distinct=1)
    day1.write_text(json.dumps(dict(filing_type="과실주", observed=str(a), count=2)))
    with pytest.raises(FileNotFoundError):
        load()
    day2 = part(b, b, 0, distinct=0)
    day2.write_text("")
    assert [x["count"] for x in load()] == [2]
    part(a, b, 3, split=True)
    with pytest.raises(ValueError, match="Split totals"):
        load()
    part(b, b, 1, distinct=1)
    with pytest.raises(ValueError, match="Partial"):
        load()
    day2.write_text(day1.read_text())
    with pytest.raises(ValueError, match="Misplaced"):
        load()


def test_wine_candidates_retain_competitors_and_parent_without_changing_evidence():
    p = {
        "id": "p",
        "name_en": "Domaine Rouge Cabernet Montagne",
        "category": "wine",
        "country": "FR",
    }
    f = {
        "ref": "A",
        "category": "wine",
        "filing_type": "과실주",
        "country": "FR",
        "name_en": "Rouge Montagne Cabernet (13%) 750ml",
    }
    other = dict(p, id="q", name_en="Chateau Montagne Rouge Cabernet")
    alias = dict(p, id="v", parent_id="p", aliases=["Rouge Cabernet Montagne"])
    assert wine_filing_candidates([alias, other, p], [f]) == {
        "A": {"p": "full", "q": "estate"}
    }
    assert f["name_en"].endswith("(13%) 750ml")
    assert wine_filing_candidates([p], [f]) == {"A": {"p": "estate"}}
    for diff in (
        {"country": "IT"},
        {"country": None},
        {"category": "beer"},
        {"filing_type": "청주"},
        {"name_en": "Rouge Cabernet Montagne 2020"},
        {"name_en": "Rouge Rouge Montagne Cabernet"},
        {"name_en": "Rouge Montagne Cabernet Riserva"},
    ):
        assert not wine_filing_candidates([p, alias], [dict(f, **diff)])


def test_spelling_comparison_requires_all_other_words_and_one_long_alpha_edit():
    p = {
        "id": "p",
        "name_en": "Aurora Valley Cabernet",
        "category": "wine",
        "country": "IT",
    }
    f = {
        "ref": "A",
        "category": "wine",
        "filing_type": "과실주",
        "country": "IT",
        "name_en": "Cabernt Valley Aurora",
    }
    assert wine_filing_candidates([p], [f]) == {"A": {"p": "spelling"}}
    for title in (
        "Cabernt Valley",
        "Cabernet Vallei Aurora",
        "Cabern3t Valley Aurora",
        "Caberrrt Valley Aurora",
        "Cabernt Vallei Aurora",
    ):
        assert not wine_filing_candidates([p], [dict(f, name_en=title)])
    assert not wine_filing_candidates([dict(p, category="whisky")], [f])
