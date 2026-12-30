import csv
import json

import pytest

from tools.catalog import observations, research_batch
from tools.catalog.field_rules import check
from tools.catalog.manage import changes, develop, normalize, standardize, store
from tools.catalog.normalization import labels, market
from tools.catalog.tests import test_managed_catalog
from tools.catalog.tests.test_managed_catalog import ID, accept, observe, sample

catalog_path = test_managed_catalog.path


def reading(field, value, category="wine", **attributes):
    return changes.extract(
        dict(result="confirmed", field=field, value=value, **attributes), {"category": category}
    )


def test_full_review_round_trip_keeps_source_and_estimate(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        raw = "60,5% 메를로, 카베르네 소비뇽 (39,5％)"
        ids = [observe(db, "abv_percent", "13,5% vol."), observe(db, "grapes", raw)]
        patch = changes.preview(db, ids)["patch"]
        assert patch["grape_variety_keys"] == ["merlot", "cabernet_sauvignon"]
        assert patch["grape_shares"] == {"merlot": 60.5, "cabernet_sauvignon": 39.5}
        assert patch["abv_percent"] == 13.5
        assert store.flat(store.product(db, ID)) == sample()
        accept(db, *ids)
        assert store.flat(store.product(db, ID)) == sample() | patch
        assert (
            db.execute(
                "select json_extract(payload,'$.value') from record where field='grapes'"
            ).fetchone()[0]
            == raw
        )
        assert json.loads(db.execute("select patch from delivery").fetchone()[0]) == patch


def test_region_uses_new_country_in_any_order(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        ids = [observe(db, "region_key", "Tuscany"), observe(db, "country_code", "ITA")]
        assert changes.preview(db, ids)["patch"] == {"country_code": "IT", "region_key": "it_toscana"}
    for label in ("프랑스", "France", "fr", "FRA"):
        assert labels.country(label) == "FR"
    assert labels.country("NOR") == "NO"
    for label in ("Toscana", "fr", "France", "fr_bordeaux or fr_pauillac"):
        with pytest.raises(ValueError):
            labels.region(label, "wine", "FR")


def test_market_and_review_share_exact_matches():
    source = dict(category="wine", country="FR", ref="M-1", name_ko="예제")
    row = dict(
        top=1,
        category="와인",
        name_ko="예제",
        country="FRA",
        region="보르도",
        grapes=["60% 메를로", "카베르네 소비뇽 40％"],
    )
    candidate = market.normalize(row, source)["proposed"]
    assert candidate["region_key"] == labels.region("보르도", "wine", "FR")
    assert {k["key"]: k["percent"] for k in candidate["grapes"]} == reading("grapes", row["grapes"])[
        "grape_shares"
    ]
    assert "region_identity" in market.normalize(dict(row, region="Bordeaux or Tuscany"), source)["issues"]


def test_process_amount_is_not_bottle_age(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        amount = observe(db, "making_amounts", {"오크": {"months": "18 months"}})
        with pytest.raises(ValueError):
            changes.preview(db, [amount])
        ids = [amount, observe(db, "process", "오크")]
        patch = changes.preview(db, ids)["patch"]
        assert patch == dict(
            production_process_keys=["oak_wood"], making_amounts={"oak_wood": {"months": [18, 18]}}
        )
        accept(db, *ids)
        assert store.flat(store.product(db, ID))["age_statement_years"] is None


@pytest.mark.parametrize(
    "field,value,category,output",
    [
        ("cask_details", "버번 캐스크", "whisky", dict(production_process_keys=["ex_bourbon_cask"])),
        ("rice_varieties", "야마다니시키", "sake", dict(ingredient_keys=["rice_yamada_nishiki"])),
        ("ingredient_keys", "쌀", "korean_traditional", dict(ingredient_keys=["rice"])),
        ("rice_polishing_percent", "55,5%", "sake", dict(rice_polishing_percent=55.5)),
        ("serving_temp_low_c", "-2℃", "sake", dict(serving_temp_low_c=-2)),
        ("age_statement_years", "12년", "whisky", dict(age_statement_years=12)),
        ("aroma_tags", "바닐라", "whisky", dict(aroma_tags=["vanilla"])),
        ("grape_shares", {"메를로": "20~40%"}, "wine", dict(grape_shares={"merlot": [20, 40]})),
        (
            "grapes",
            "메를로 30%, 카베르네 소비뇽",
            "wine",
            dict(grape_variety_keys=["merlot", "cabernet_sauvignon"], grape_shares={"merlot": 30}),
        ),
    ],
)
def test_fields(field, value, category, output):
    assert reading(field, value, category) == output


def test_direct_scale_and_strength():
    assert reading("tannin", "3", scale=["1", "5"]) == {"astringency": 3}
    assert reading("abv_percent", "40 – 43", unit="%") == {
        "abv_percent": None,
        "abv_min_percent": 40,
        "abv_max_percent": 43,
    }
    assert observations.strength("13.5％ ABV") == observations.strength(13.5)
    assert "grape_shares" not in reading("grapes", ["메를로"])


@pytest.mark.parametrize(
    "field,value,meta",
    [
        ("abv_percent", "13,5% vol", dict(unit="proof")),
        ("abv_percent", "13.00000000000000000001%", {}),
        ("abv_percent", "40~43%", dict(abv_percent=41.5)),
        ("abv_percent", True, {}),
        ("grapes", "메를로 60%, 메를롯 40%", {}),
        ("grapes", "메를로 60%", dict(grape_shares={"merlot": 70})),
        ("grapes", "메를로", dict(complete_grape_list=False)),
        ("grapes", "40% 메를로 60%", {}),
        ("grape_shares", {"merlot": 50, "메를로": 50}, {}),
        ("grape_shares", {"merlot": True}, {}),
        ("grape_shares", {"merlot": "0.6"}, {}),
        ("sweetness", 3.9, dict(scale=5)),
        ("sweetness", 3, dict(scale=[0, 5])),
        ("sweetness", 3, dict(scale=5, observations=[{"method": "mean", "value": 3.2}])),
        ("sweetness", 3, dict(scale=5, grade=4)),
        ("age_statement_years", "18 months", {}),
        ("serving_temp_low_c", "32°F", {}),
        ("making_amounts", {"오크": {"months": "18 years"}}, {}),
        ("suggested_price", 12000, {}),
        ("level_sources", {"body": 1}, {}),
    ],
)
def test_no_silent_guess_or_overwrite(field, value, meta):
    with pytest.raises(ValueError):
        reading(field, value, **meta)


def test_batch_accepts_structured_fields_without_coercion():
    answers = dict(
        grape_shares={"메를로": "100%"},
        grapes=["메를로"],
        abv_percent=13.5,
        sweetness=3,
        making_amounts={"오크": {"months": 18}},
    )
    cases = {1: dict(id=ID, fields=list(answers))}
    row = dict(
        case=1,
        id=ID,
        answers={key: dict(value=value, reason="direct", risks=[]) for key, value in answers.items()},
    )
    row["answers"]["grapes"]["complete_grape_list"] = False
    assert research_batch.answers(cases, [row])[1]["answers"] == row["answers"]
    assert not research_batch.same_observation("grape_shares", {"merlot": True}, {"merlot": 1})
    row["answers"]["sweetness"]["value"] = True
    with pytest.raises(ValueError):
        research_batch.answers(cases, [row])


def test_normalize_read_only_and_idempotent(catalog_path, tmp_path):
    title = "다 빈치 끼안티 리제르바"
    with store.connect(catalog_path, write=True) as db:
        db.execute("update item set region_key='fr', name_ko=?", (title,))
    out = tmp_path / "candidates.csv"
    with store.connect(catalog_path) as db:
        original = store.product(db, ID)
        result = normalize.simulate(db, out)
        assert result["country_only"] == {"wine": 1}
        assert result["products"] == result["candidates"] == 1
        with out.open(encoding="utf-8-sig") as stream:
            [row] = csv.DictReader(stream)
        patch = json.loads(row["정제 후보"])
        assert patch["name_ko"] == title.replace("끼", "키")
        assert title in patch["other_names"]
        assert "region_key" not in patch
        with pytest.raises(ValueError):
            normalize.simulate(db, out)
        assert normalize.simulate(db) == result
        assert db.total_changes == 0 and store.product(db, ID) == original


def test_normalization_never_loses_values():
    before = dict(name_en="Rosé", grape_shares={"메를로": 60, "카베르네 소비뇽": 40}, sweetness=3)
    after = dict(before, name_en="Rosé", grape_shares={"merlot": 60, "cabernet_sauvignon": 40})
    assert not normalize.loss_reasons(before, after)
    assert normalize.loss_reasons(
        before, dict(after, grape_shares={"merlot": 40, "cabernet_sauvignon": 60})
    ) == ["share_changed"]
    assert normalize.loss_reasons(before, dict(after, sweetness=None)) == ["unexpected_change_sweetness"]


def test_normalization_holds_edited_member_only():
    a = dict(sample(), name_ko="다 빈치 끼안티 리제르바", name_en="A")
    b = dict(a, id="b", name_ko="다 빈치 키안티 리제르바", name_en="B")
    proposed = {ID: dict(a, name_ko=b["name_ko"])}
    rejected = {}
    normalize.screen({ID: a, "b": b}, proposed, rejected, check.Vocab.load(), set())
    assert not proposed and list(rejected) == [ID]


def test_compatibility_alias_and_search_collision_need_review(tmp_path):
    from tools.catalog.field_rules.dictionary_queue import build

    assert not labels.alias_review("shiraz")
    aliases = labels.alias_review("touriga")
    assert "also_keys" in aliases["touriga_nacional"]
    issues = set()
    [listing] = market.grape_candidates(["touriga"], issues)
    assert "grape_identity" in issues and listing["key"] is None
    for field, value in (("grapes", ["touriga"]), ("grape_shares", {"touriga": 80})):
        with pytest.raises(ValueError, match="alias"):
            reading(field, value)
    rows = build({ID: dict(sample(), grape_variety_keys=["touriga"])}, tmp_path)
    [record] = [row for row in rows if row["key"] == "touriga"]
    assert record["issues"] == ["unconfirmed_alias"]
    assert record["candidate_sources"] == aliases
    assert record["item_ids"] == [ID]


def test_standardization_guards_promoted_alias_and_strength():
    a = dict(sample(), other_names=["변경 후"])
    b = dict(sample(), id="b", other_names=["변경 후"])
    items = {ID: a, "b": b}
    assert standardize.title_conflicts(items, {ID: dict(a, name_ko="변경 후")}) == {ID}
    assert standardize.title_conflicts(items, {ID: dict(a, name_ko="새 이름 12")}) == {ID}
    assert not standardize.title_conflicts({ID: a}, {ID: dict(a, name_ko="변경 후")})


def test_standardize_readback_delivery_and_no_second_write(catalog_path, tmp_path):
    with store.connect(catalog_path, write=True) as db:
        db.execute("""update item set name_ko='다 빈치 끼안티 리제르바',
            grape_variety_keys='["shiraz"]',grape_shares='{"shiraz":100}'""")
    with store.connect(catalog_path) as db:
        result = standardize.run(db, out=tmp_path / "result.csv")
        assert db.total_changes == 0 and result["eligible"] == 1
        assert result["grapes"] == result["titles"] == 1
        original = store.flat(store.product(db, ID))
    with store.connect(catalog_path, write=True) as db:
        applied = standardize.run(db, result["basis"], "tester", "matched title and registered alias")
        assert applied["pending_dev"] == 1
    with store.connect(catalog_path) as db:
        (batch,) = db.execute("select batch from delivery where receipt is null").fetchone()
        uid, before, patch = develop.pending(db, batch)
        assert before == original and uid == ID
        assert patch == dict(
            name_ko="다 빈치 키안티 리제르바",
            other_names=[original["name_ko"]],
            grape_variety_keys=["syrah"],
            grape_shares={"syrah": 100},
        )
        assert batch in develop.render(db, batch)
        assert standardize.run(db)["eligible"] == 0
        assert not db.execute("select * from available").fetchone()
        with pytest.raises(ValueError, match="preview"):
            standardize.run(db, result["basis"], "tester", "repeat")


def test_standardize_stale_and_late_failure_roll_back(catalog_path, monkeypatch):
    with store.connect(catalog_path, write=True) as db:
        db.execute("update item set name_ko='다 빈치 끼안티 리제르바'")
        original = store.product(db, ID)
        basis = standardize.run(db)["basis"]
        db.execute("update inspection set identity_hold=1")
        with pytest.raises(ValueError, match="preview"):
            standardize.run(db, basis, "tester", "obsolete")
        db.execute("update inspection set identity_hold=0")

    def fail(_):
        raise ValueError("failed dictionary refresh")

    monkeypatch.setattr(standardize.terms, "refresh", fail)
    with (
        pytest.raises(ValueError, match="failed dictionary refresh"),
        store.connect(catalog_path, write=True) as db,
    ):
        standardize.run(db, basis, "tester", "rollback")
    with store.connect(catalog_path) as db:
        assert store.product(db, ID) == original
        assert not db.execute("select 1 from delivery").fetchone()
        assert not db.execute("select 1 from event where kind='accepted'").fetchone()


def test_standardize_synonym_only_with_matching_scope(catalog_path):
    from tools.catalog.manage import review

    with store.connect(catalog_path, write=True) as db:
        db.execute("""update item set grape_variety_keys='["verified_name"]',
                    grape_shares='{"verified_name":100}'""")
        review.flag(db, ID, "C6 품종 사전 미연결 verified_name")
        record = dict(
            category="wine", domain="grape", key="verified_name", item_ids=[ID], issues=["missing_term"]
        )
        decision = dict(
            category="wine",
            domain="grape",
            key="verified_name",
            result="confirmed",
            classification="existing",
            scope="context",
            canonical_key="merlot",
            basis="demo",
        )
        db.execute(
            "insert into term_review values('demo','previous',?,null)",
            (json.dumps(dict(record, review=decision)),),
        )
        assert not standardize.run(db)["eligible"]
        decision["scope"] = "synonym"
        db.execute("update term_review set detail=?", (json.dumps(dict(record, review=decision)),))
        db.execute("update review set status='보류',next_check='read again'")
        assert not standardize.run(db)["eligible"]
        db.execute("update review set status='대기',next_check=''")
        basis = standardize.run(db)["basis"]
        assert standardize.run(db, basis, "tester", "same grape")["repaired"] == 1
        assert store.flat(store.product(db, ID))["grape_shares"] == {"merlot": 100}
        assert db.execute("select status from review").fetchone()[0] == "해소"


def test_named_members_are_not_search_hits_or_aliases_of_the_group(tmp_path):
    from tools.catalog.field_rules.dictionary_queue import build

    issues = set()
    [listing] = market.grape_candidates(["Malvasia Fina"], issues)
    assert not issues and listing["key"] == "malvasia_fina"
    assert "boal" in listing["candidates"]  # A search hint never rewrites the stored name.
    assert labels.grape("Sárga Muskotály") == "sargamuskotaly"
    assert labels.grape("Sárgamuskotály") == "sargamuskotaly"
    market.grape_candidates(["Lambrusco", "Lambrusco di Sorbara"], issues)
    assert "overlapping_grape" in issues
    blend = reading("grapes", "Lambrusco di Sorbara 40%, Lambrusco Salamino 60%")
    assert blend == {
        "grape_variety_keys": ["lambrusco_di_sorbara", "lambrusco_salamino"],
        "grape_shares": {"lambrusco_di_sorbara": 40, "lambrusco_salamino": 60},
    }
    rows = build({ID: dict(sample(), **blend)}, tmp_path)
    assert not any("alias_collisions" in row or "missing_term" in row["issues"] for row in rows)
