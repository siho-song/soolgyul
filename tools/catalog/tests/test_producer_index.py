import pytest

from tools.catalog.discovery import Catalog, discover
from tools.catalog.inventory import Headings
from tools.catalog.producer_index import (
    changed_leads,
    group_leads,
    index_listings,
    list_rows,
    listing,
    process_leads,
    route_vintages,
)

WINE = {"category": "wine", "country": "FR", "producer": "Estate", "ref": "p"}
WHISKY = {
    "category": "whisky",
    "country": "US",
    "producer": "Brand",
    "ref": "w",
    "label": "Brand Malt",
    "heading": "Brand Malt",
}


def test_list_does_not_fetch_details_or_take_year_from_path():
    page = Headings()
    page.feed(
        '<a href="/wine/a-2019">Pommard 2023 6x75cl</a><a href="/wine/a-2019">Details</a>'
        '<a href="https://other.test/wine/b">wrong</a><a href="/wine/b?cart=1">buy</a>'
    )
    spec = dict(
        WINE,
        url="https://example.test/list",
        item="/wine/[^/]+",
        ignore_labels=["Details"],
    )
    [(url, row)] = list(list_rows(spec, page))
    assert url.endswith("2019") and "http" not in str(row)
    result = listing(row)
    assert result["name_en"] == "Estate Pommard" and result["vintage_year"] == 2023
    assert result["fields"] == []
    with pytest.raises(ValueError, match="competing"):
        list(list_rows(dict(spec, ignore_labels=[]), page))


def test_qualifier_is_not_lost_or_trusted():
    page = Headings()
    page.feed('<a href="/wine/1"><h2>Plot 2022</h2> Premier Cru</a>')
    [(_url, row)] = list(
        list_rows(
            dict(
                WINE, url="https://example.test/list", item="/wine/1", item_heading="h2"
            ),
            page,
        )
    )
    assert (
        row["qualifier"] == "Premier Cru"
        and "check_qualifier" in listing(row)["issues"]
    )


@pytest.mark.parametrize(
    "label", ["A 2018/2019", "A 2018-05", "A Lot 2021", "A since 1980", "A 2023x"]
)
def test_unreliable_year(label):
    candidate = listing(dict(WINE, label=label))
    assert candidate["vintage_year"] is None and "vintage_scope" in candidate["issues"]


def test_separate_same_label_and_strength_by_reviewed_release():
    wine = dict(WINE, label="Estate Chardonnay")
    listings = index_listings(
        [dict(wine, ref="a", release="A"), dict(wine, ref="b", release="B")]
    )
    observations = [dict(row, abv=12.5) for row in listings]
    assert {row["name_en"] for row in observations} == {"Estate Chardonnay"}
    candidates = list(discover(Catalog([]), observations))
    assert sorted(c["refs"] for c in candidates) == [["a"], ["b"]]
    assert all(
        c["route"] == "review" and "release_scope" in c["issues"] for c in candidates
    )


def test_various_packages_and_missing_identity():
    assert not list(
        index_listings(
            [dict(WINE, label="Caisse bois A 2021"), dict(WHISKY, category="rum")]
        )
    )
    with pytest.raises(ValueError, match="Duplicate"):
        list(index_listings([WHISKY, WHISKY]))
    with pytest.raises(ValueError, match="Missing wine"):
        listing(dict(WINE, label="2023 6x75cl"))
    assert (
        "detail_identity"
        in listing(dict(WINE, label="A 2019", heading="A 2020"))["issues"]
    )


@pytest.mark.parametrize(
    "change",
    [
        {"country": "GB"},
        {"heading": ""},
        {"heading": "Blend"},
        {"issues": ["release_scope"]},
        {"release": "Batch A"},
        {"proof": 210},
    ],
)
def test_proof_scope_is_checked(change):
    with pytest.raises(ValueError):
        listing({**WHISKY, "proof": 110, **change})


def test_do_not_round_us_proof():
    row = listing(dict(WHISKY, proof="110.3"))
    assert row["abv"] == 55.15
    catalog = Catalog(
        [
            {
                "id": "1",
                "category": "whisky",
                "name_en": "Brand Malt",
                "country": "US",
                "producer_en": "Brand",
                "abv": 55.1,
            }
        ]
    )
    [c] = discover(catalog, [row])
    assert c["route"] == "review" and "abv" in c["issues"]


def test_worklist_scope_and_changes():
    product = {
        "id": "i",
        "name_en": "Estate Plot",
        "name_ko": "와인",
        "category": "wine",
        "country": "FR",
        "producer_en": "Estate",
        "abv": 13,
        "parent_id": None,
        "vintage_year": None,
        "scope": "published",
    }
    task = {
        "id": "i",
        "name": "Estate Plot",
        "ko": "와인",
        "category": "wine",
        "country": "FR",
        "producer": "Estate",
        "abv": 13,
        "parent": None,
        "year": None,
        "scope": "published",
        "case": 1,
        "fields": ["finish_tags"],
    }

    def groups(items, **kwargs):
        return list(group_leads([dict(task, **kwargs)], items, {"i": product}))

    item = {
        "candidate_id": "a",
        "catalog_ids": ["i"],
        "target_id": "i",
        "issues": [],
        "route": "existing",
        "basis": "x",
        "vintage_year": None,
    }
    other = dict(item, candidate_id="b", target_id="v", vintage_year=2022)
    rows = groups([item, other])
    assert rows[0]["links"]["a"]["status"] == "same_scope"
    assert rows[0]["links"]["b"]["status"] == "different_year"
    assert (
        groups([item], prior_conflicts=["scope"])[0]["links"]["a"]["status"]
        == "prior_conflict"
    )
    assert not groups([dict(item, unavailable_refs=["p"])])[0]["links"]
    assert not list(changed_leads(groups([item], case=4), rows))
    assert len(list(changed_leads(groups([dict(item, basis="new"), other]), rows))) == 1
    assert len(list(changed_leads(groups([item], fields=["palate_tags"]), rows))) == 1
    with pytest.raises(ValueError, match="Stale"):
        groups([item], abv=12)
    with pytest.raises(ValueError, match="Duplicate"):
        groups([item, item])


def test_importer_table_year_needs_verified_parent_and_own_row():
    from tools.catalog.domestic import assess, detail_identity, importer_table_rows

    source = {
        "ref": "I-1",
        "category": "wine",
        "country": "FR",
        "name_en": "Estate Plot",
        "name_ko": "마을",
        "producer_en": "Estate",
        "prior_ids": ["p"],
        "vintage_year": 2018,
        "abv": 13.5,
    }
    listing = dict(source, channel="importer_named", vintage_year=None)
    page = {
        "ref": "I-1",
        "status": "read",
        "identity": detail_identity(source),
        "importer_named": True,
        "listed_vintages": [2011, 2018],
    }
    task = {
        "category": "wine",
        "route": "new_vintage",
        "vintage_year": 2011,
        "parent_id": "p",
        "catalog_ids": ["p"],
    }

    def lookup(s=source, r=listing, p=page, t=task):
        return list(importer_table_rows({"I-1": s}, {"I-1": r}, {"I-1": p}, [t]))

    [row] = lookup()
    assert row["ref"] == "I-1#2011" and "abv" not in row
    assert assess(dict(source, vintage_year=2011, abv=13), row, task, {}) == (
        "same_scope",
        [],
    )
    assert (
        assess(dict(source, vintage_year=2011), row, dict(task, parent_id="q"), {})[0]
        == "review"
    )
    assert not lookup(p=dict(page, listed_vintages=[2018]))
    assert not lookup(p=dict(page, importer_named=False))
    assert not lookup(p=dict(page, identity="old"))
    assert not lookup(t=dict(task, unavailable_refs=["x"]))
    assert not lookup(t=dict(task, parent_id="other"))
    assert not lookup(r=dict(listing, name_ko="다른 상품"))
    assert not lookup(s=dict(source, prior_ids=["p", "q"]))
    assert not lookup(s=dict(source, issues=["producer"]))
    assert not lookup(p=dict(page, status="partial"))


def test_process_leads_select_a_passage_not_the_whole_page():
    task = {
        "id": "p",
        "category": "wine",
        "name": "N",
        "ko": "한",
        "producer": "Estate",
        "country": "FR",
        "abv": 13,
        "scope": "published",
        "parent": None,
        "year": None,
        "fields": ["no_process_keys", "palate_tags"],
    }
    detail = {"ref": "I-1", "making": "steel tanks", "flags": [], "years": [2020]}
    row = {
        "id": "p",
        "producer": ["Estate", None],
        "name": ["한", "N"],
        "country": "FR",
        "abv": 13,
        "scope": "published",
        "details": [detail],
    }

    def leads(source=row, pages=("p",), **kwargs):
        return list(process_leads({"p": task}, [source], pages, **kwargs))

    [selected] = leads()
    assert selected["fields"] == {"no_process_keys": "I-1"}
    assert selected["producer_page"] and selected["route"] == "producer_check"
    assert leads(pages=[])[0]["route"] == "source_needed"
    [lookup] = leads(pages=[], directories={"p": 43})
    assert lookup["route"] == "producer_lookup" and lookup["directory_record"] == 43
    for forecast in (
        "최소 7년 추가 숙성 잠재력 보유",
        "빈티지로부터 최소 15년의 숙성 잠재력 보유",
        "10년~12년 추가 숙성 가능",
        "Ageing potential of at least 7 years from vintage.",
    ):
        only = dict(detail, making=None, ageing=forecast)
        old = dict(row, details=[only])
        assert not leads(old)
        assert leads(old, include_cellaring_only=True)
        assert leads(dict(row, details=[dict(only, making="저온 발효")]))
        assert leads(
            dict(
                row, details=[dict(only, ageing="오크통에서 14개월 숙성, " + forecast)]
            )
        )
    with pytest.raises(ValueError, match="duplicate"):
        list(process_leads({"p": task}, [row, row], {"p"}))
    assert leads(conflicts={"p": ["source_conflict"]})[0]["route"] == "identity_review"
    assert (
        leads(dict(row, details=[dict(detail, flags=["abv"])]))[0]["route"]
        == "identity_review"
    )
    for details in (
        [],
        [detail, detail],
        [dict(detail, ageing="2019 harvest")],
        [dict(detail, flags=["dated_process"])],
        [dict(detail, making=" ")],
    ):
        assert not leads(dict(row, details=details))
    for stale in (
        dict(row, abv=14),
        dict(row, scope="vintage"),
        dict(row, producer=["Other", None]),
    ):
        with pytest.raises(ValueError, match="Stale"):
            leads(stale)
    task["fields"] = ["palate_tags"]
    assert not leads()


def test_route_vintages_keeps_ref_and_parent_scope():
    parent = {"id": "p", "category": "wine", "name_en": "Estate Wine", "country": "FR"}
    catalog = Catalog(
        [
            parent,
            dict(parent, id="other"),
            dict(parent, id="v", parent_id="p", vintage_year=2019),
            dict(parent, id="w", category="whisky"),
        ]
    )
    lead = {"parent_id": "p", "vintage_year": 2021, "ref": "a"}
    rows = list(
        route_vintages(
            catalog,
            [
                lead,
                lead,
                dict(lead, ref="b"),
                dict(lead, vintage_year=2019),
                dict(lead, vintage_year=2020),
            ],
            {("p", 2020): "old:1"},
        )
    )
    assert [(r["vintage_year"], r["action"], r["target_id"]) for r in rows] == [
        (2019, "existing", "v"),
        (2020, "previous_review", None),
        (2021, "identity_review", None),
    ]
    assert rows[1]["previous"] == "old:1" and rows[2]["refs"] == ["a", "b"]
    assert all(r["review_only"] and "value" not in r for r in rows)
    for bad in (
        [dict(lead, parent_id=i) for i in ("other", "w", "v", "missing")]
        + [dict(lead, vintage_year=y) for y in (True, 1781, "2020", None)]
        + [dict(lead, ref="")]
    ):
        with pytest.raises(ValueError, match="Invalid vintage"):
            list(route_vintages(catalog, [lead, bad], {}))
