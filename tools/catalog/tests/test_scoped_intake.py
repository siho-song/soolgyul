import json

import pytest

from tools.catalog import observations
from tools.catalog.manage import alias_queue, aliases, changes, develop, store
from tools.catalog.normalization import labels
from tools.catalog.tests import test_managed_catalog as catalog
from tools.catalog.tests.test_aliases import decide

catalog_path = catalog.path


def test_regions_require_a_full_consistent_chain(catalog_path):
    with store.connect(catalog_path) as db:
        for name in ("부르고뉴 > Chablis", "Chablis (Burgundy)", "FR > Bourgogne > 샤블리"):
            assert labels.region(name, "wine", "FR") == "fr_chablis"
            hit = aliases.decide(db, "wine", "region", name, country="FRA")
            assert hit["path"] == ["fr", "fr_bourgogne", "fr_chablis"]
        for name in ("Bordeaux > 샤블리", "Chablis > missing", "Chablis > ", "Toscana (Chablis)"):
            with pytest.raises(ValueError):
                labels.region(name, "wine", "FR")
            with pytest.raises(ValueError):
                decide(db, "region", name, "fr_chablis", country="FR")
        assert labels.region("대전광역시 대덕구", "korean_traditional", "KR") == "kr_daedeok"
        assert labels.region("AOP Languedoc", "wine", "FR") == "fr_languedoc"
        with pytest.raises(ValueError):
            labels.region("부르고뉴 > 샤블리", "wine", "IT")
        with pytest.raises(ValueError, match="ancestor"):
            changes.extract(dict(field="region", result="confirmed", value="Bordeaux"), catalog.sample())
        with pytest.raises(ValueError, match="conflicting region"):
            changes.extract(
                dict(
                    field="region",
                    result="confirmed",
                    value={"country_code": "IT", "region_key": "fr_chablis"},
                ),
                catalog.sample(),
            )


def test_history_uses_named_evidence_without_reassigning_senses_or_reading_prose():
    records = dict(
        findings=dict(
            observations=[
                dict(section="aroma", expression="커피"),
                dict(section="palate", expression="자두"),
            ],
            cask_details=["올로로소 5년 숙성"],
            reason="셰리",
        )
    )
    assert set(alias_queue.archived_words("aroma_tags", records)) == {"커피"}
    assert set(alias_queue.archived_words("cask_details", records)) == {"올로로소 5년 숙성"}
    assert list(
        alias_queue.tokens(
            "cask_details",
            {"value": {"cask_number": "735", "cask_type": "1st Fill", "maturation_keys": ["ex_sherry_cask"]}},
        )
    ) == ["ex_sherry_cask", "1st Fill"]
    assert not list(alias_queue.tokens("aroma_tags", {"section": "finish", "value": "사과"}))
    assert not list(alias_queue.archived_words("producer", {"findings": {"producer_id": "id"}}))
    assert set(
        alias_queue.archived_words("producer", {"findings": {"producer": {"ko": "가", "en": "a"}}})
    ) == {"가", "a"}


def test_maker_alias_never_assigns_a_product(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        hit = decide(db, "producer", "Estate alternate", "producer", mode="search", country="FR")
        assert hit["roles"] == {"producer": ["winery"]} and "target" not in hit
        assert aliases.decide(db, "wine", "producer", "Estate alternate", country="IT")["status"] == "missing"
        with pytest.raises(ValueError):
            changes.extract(
                dict(field="producer", value="Estate alternate", result="confirmed"), catalog.sample()
            )
        assert not db.execute("select 1 from delivery").fetchone()


def test_making_hints_are_not_permissions_and_do_not_drop_cask_details(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        hint = aliases.decide(db, "whisky", "cask_details", "First Fill Bourbon")
        assert hint["status"] == "search" and "target" not in hint
        assert aliases.decide(db, "wine", "process", "appassimento")["status"] == "reference_only"
        decide(db, "process", "Toasted Barrel", "toasted_cask", category="whisky")
        whisky = {"category": "whisky", "country_code": "GB"}
        read = aliases.Registry(db).for_item(whisky)
        assert read("process", "Toasted Barrel") == "toasted_cask"
        assert (
            aliases.Registry(db).for_item(catalog.sample())("process", "Toasted Barrel") == "Toasted Barrel"
        )
        for value in (["Toasted Barrel"], ["First Fill Bourbon"], ["Bourbon Cask 18 months"]):
            with pytest.raises(ValueError):
                observations.reading(
                    dict(field="cask_details", value=value), aliases.PROCESS, item=whisky, resolve=read
                )
        for value in (
            {"maturation_keys": ["toasted_cask"], "cask_number": "5"},
            {"process_keys": ["toasted_cask"]},
            {"maturation_keys": ["toasted_cask", "Toasted Barrel"]},
        ):
            with pytest.raises(ValueError):
                observations.reading(
                    dict(field="process", value=value), aliases.PROCESS, item=whisky, resolve=read
                )
        assert observations.reading(
            dict(field="cask_details", value=["버번 배럴"]), aliases.PROCESS, item=whisky, resolve=read
        ) == ["ex_bourbon_cask"]


def test_sensory_conversions_keep_active_names_and_input_phase(catalog_path):
    assert labels.sensory("aroma_tags", "말린 크랜베리") == "dried_fruit"
    assert labels.sensory("palate_tags", "빌베리") == "berry"
    assert labels.sensory("aroma_tags", "간장") == "soy_sauce"
    assert labels.sensory("aroma_tags", "식초") == "vinegar"
    with store.connect(catalog_path, write=True) as db:
        book = aliases.Registry(db)
        for (phase, form), keys in labels.sensory_conversions().items():
            if phase + "_tags" not in aliases.TAGS:
                continue
            hit = book.lookup(aliases.scope("wine", phase + "_tags", form))
            assert hit["status"] in ("converted", "conflict")
            if hit["status"] == "converted":
                assert labels.sensory(phase + "_tags", form) == hit["target"] and keys == {hit["target"]}
        assert aliases.decide(db, "wine", "finish_tags", "부드러움")["status"] == "conflict"
        with pytest.raises(ValueError, match="section mismatch"):
            observations.reading(dict(field="finish_tags", section="aroma", value=["빌베리"]), "finish_tags")
        with pytest.raises(ValueError):
            decide(db, "aroma_tags", "빌베리", "apple")


def test_from_raw_measurements_to_delivery_keeps_originals_and_scope(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        decide(db, "process", "Bottle Aged", "bottle_ageing")
        fids = [
            catalog.observe(db, "making_amounts", {"Bottle Aged": {"months": "6개월"}}),
            catalog.observe(db, "process", {"maturation_keys": ["Bottle Aged"]}),
            catalog.observe(db, "aroma_tags", ["에스프레소", "빌베리"]),
            catalog.observe(db, "region", {"country_code": "FR", "region_key": "Burgundy > Chablis"}),
        ]
        plan = changes.preview(db, fids)
        assert plan["patch"] == {
            "region_key": "fr_chablis",
            "making_amounts": {"bottle_ageing": {"months": [6, 6]}},
            "production_process_keys": ["bottle_ageing"],
            "aroma_tags": ["coffee", "berry"],
        }
        assert store.flat(store.product(db, catalog.ID)) == catalog.sample()
    with store.connect(catalog_path, write=True) as db:
        catalog.accept(db, *fids)
    with store.connect(catalog_path) as db:
        assert store.flat(store.product(db, catalog.ID)) == catalog.sample() | plan["patch"]
        sql = develop.render(db, plan["batch"])
        assert "bottle_ageing" in sql and "fr_chablis" in sql and "빌베리" not in sql
        assert json.loads(db.execute("select reading from finding where id=?", (fids[2],)).fetchone()[0])[
            "value"
        ] == ["에스프레소", "빌베리"]
