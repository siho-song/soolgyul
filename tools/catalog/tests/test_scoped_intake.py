import json

import pytest

from tools.catalog import observations
from tools.catalog.manage import alias_queue, aliases, changes, develop, store
from tools.catalog.normalization import labels
from tools.catalog.tests import test_managed_catalog as catalog
from tools.catalog.tests.test_aliases import decide

catalog_path = catalog.path


def release_details(db):
    from tools.catalog.normalization.sensory_service_vocabulary import project_service_terms

    for term in project_service_terms(local=True):
        if term["term_key"] in ("lemon_peel", "red_cherry"):
            db.execute("insert into reference values('term',?,null,?)", (term["term_key"], json.dumps(term)))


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


def test_old_folds_are_review_hints_and_preserve_active_names_and_input_phase(catalog_path):
    assert labels.sensory("aroma_tags", "말린 파인애플") == "말린 파인애플"
    assert labels.sensory("palate_tags", "빌베리") == "빌베리"
    assert labels.sensory("aroma_tags", "간장") == "soy_sauce"
    assert labels.sensory("aroma_tags", "식초") == "vinegar"
    with store.connect(catalog_path, write=True) as db:
        book = aliases.Registry(db)
        for (phase, form), keys in labels.sensory_conversions().items():
            if phase + "_tags" not in aliases.TAGS:
                continue
            hit = book.lookup(aliases.scope("wine", phase + "_tags", form))
            assert hit["status"] in ("reference_only", "conflict")
            assert "target" not in hit and set(hit["candidates"]) == keys
            assert labels.sensory(phase + "_tags", form) == form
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
            catalog.observe(db, "aroma_tags", ["레몬 껍질", "레몬 제스트", "레몬", "붉은 체리"]),
            catalog.observe(db, "region", {"country_code": "FR", "region_key": "Burgundy > Chablis"}),
        ]
        plan = changes.preview(db, fids)
        assert plan["patch"] == {
            "region_key": "fr_chablis",
            "making_amounts": {"bottle_ageing": {"months": [6, 6]}},
            "production_process_keys": ["bottle_ageing"],
            "aroma_tags": ["lemon_peel", "lemon", "red_cherry"],
        }
        assert store.flat(store.product(db, catalog.ID)) == catalog.sample()
    with store.connect(catalog_path, write=True) as db:
        blocked = catalog.accept(db, *fids)
        assert blocked["status"] == "blocked" and blocked["terms"] == ["lemon_peel", "red_cherry"]
        assert not db.execute("select 1 from delivery").fetchone()
        assert store.flat(store.product(db, catalog.ID)) == catalog.sample()
        release_details(db)
        catalog.accept(db, *fids)
    with store.connect(catalog_path) as db:
        assert store.flat(store.product(db, catalog.ID)) == catalog.sample() | plan["patch"]
        sql = develop.render(db, plan["batch"])
        assert "bottle_ageing" in sql and "fr_chablis" in sql and "lemon_peel" in sql and "레몬 제스트" not in sql
        assert json.loads(db.execute("select reading from finding where id=?", (fids[2],)).fetchone()[0])[
            "value"
        ] == ["레몬 껍질", "레몬 제스트", "레몬", "붉은 체리"]


def test_unregistered_aroma_is_reviewable_and_cannot_replace_the_original(catalog_path, tmp_path):
    from tools.catalog.manage import terms

    with store.connect(catalog_path, write=True) as db:
        expressions = ["레몬 껍질", "빌베리", "새로운 과일 향"]
        fid = catalog.observe(db, "aroma_tags", expressions)
        result = changes.decide(db, [fid], owner="test", reason="check")
        assert result["status"] == "review"
        assert store.flat(store.product(db, catalog.ID)) == catalog.sample()
        assert not db.execute("select 1 from delivery").fetchone()
        assert json.loads(db.execute("select reading from finding where id=?", (fid,)).fetchone()[0])["value"] == expressions
        out = tmp_path / "terms.jsonl"
        alias_queue.scan(db, out)
        leads = {row["word"]: row for row in map(json.loads, out.read_text().splitlines())}
        assert leads["빌베리"]["candidates"] == ["berry"] and "target" not in leads["빌베리"]
        assert leads["새로운 과일 향"]["findings"] == [fid]
        terms.refresh(db)
        rows = {r["key"]: r for r in (json.loads(raw) for raw, in db.execute("select detail from term_review"))
                if r["domain"] == "expression"}
        assert "레몬 껍질" not in rows
        assert rows["빌베리"]["candidate_keys"] == ["berry"]
        assert rows["새로운 과일 향"]["item_ids"] == [catalog.ID]
        assert rows["새로운 과일 향"]["tag_counts"] == {"aroma_tags": 1}


def test_additional_mentions_keep_old_tags_and_stages(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        first = catalog.observe(db, "aroma_tags", ["레몬 껍질"])
        second = catalog.observe(db, "aroma_tags", ["레몬", "레몬 제스트"], job="second-aroma")
        finish = catalog.observe(db, "finish_tags", ["레몬 껍질"])
        plan = changes.preview(db, [first, second, finish])
        assert plan["patch"] == {"aroma_tags": ["lemon_peel", "lemon"], "finish_tags": ["lemon_peel"]}
        assert changes.extract({"field": "aroma_tags", "value": ["레몬"], "result": "confirmed"},
                               {"aroma_tags": ["lemon_peel"]}) == {"aroma_tags": ["lemon_peel", "lemon"]}


def test_archived_details_are_only_clues_until_reviewed_for_this_bottle_and_phase(catalog_path):
    from tools.catalog import evidence_store
    from tools.catalog.manage import quality
    from tools.catalog.manage.__main__ import show

    with store.connect(catalog_path, write=True) as db:
        for i, (section, word) in enumerate([
            ("aroma", "레몬 껍질"), ("aroma", "레몬 제스트"), ("aroma", "레몬"),
            ("aroma", "빌베리"), ("finish", "붉은 체리"),
        ]):
            evidence_store.record(
                db, "old", str(i), dict(id=catalog.ID), "aroma_tags", "expression",
                dict(expression=word, section=section),
            )
        before = db.total_changes
        clues = show(db, catalog.ID)["sensory_clues"]
        assert len(clues) == 1 and clues[0]["field"] == "aroma_tags"
        assert clues[0]["key"] == "lemon_peel" and clues[0]["expression"] == "레몬 껍질"
        assert clues[0]["scope"] == "unscoped" and clues[0]["review_only"]
        assert quality.scan(db)["details"]["세부 감각 대조"] == {"aroma_tags": 1}
        assert db.total_changes == before and store.flat(store.product(db, catalog.ID)) == catalog.sample()
        release_details(db)
        catalog.accept(db, catalog.observe(db, "aroma_tags", ["레몬 제스트"]))
        assert not list(quality.sensory_clues(db))


def test_a_suggested_representative_cannot_erase_a_captured_detail(catalog_path):
    from tools.catalog import evidence_store
    from tools.catalog.manage import work

    original = [dict(section="aroma", expression="레몬 껍질", tag="lemon")]
    with store.connect(catalog_path, write=True) as db:
        fid = catalog.observe(db, "aroma_tags", ["lemon"], observations=original)
        result = changes.decide(db, [fid], owner="test", reason="check")
        assert result["status"] == "review" and "differ" in result["reason"]
        assert not db.execute("select 1 from delivery").fetchone()
        obs = dict(
            id=catalog.ID, field="aroma_tags", scope="published", result="confirmed",
            job="expressions", origin="1", collected_at="2026-12-21", url="https://example.org/tasting",
            catalog_identity=work.identity(catalog.sample()),
            observations=original + [dict(section="finish", expression="사과")],
        )
        evidence_store.capture(db, obs)
        raw_id = db.execute("select max(id) from record").fetchone()[0]
        new_fid = changes.consider(db, raw_id)
        with pytest.raises(ValueError, match="competing evidence"):
            changes.preview(db, [new_fid])
        changes.reject(db, fid, "The proposed tag lost the original detail", "test")
        assert changes.preview(db, [new_fid])["patch"] == {"aroma_tags": ["lemon_peel"]}
        assert "value" not in json.loads(db.execute("select payload from record where id=?", (raw_id,)).fetchone()[0])
    assert observations.reading(
        dict(field="aroma_tags", value=["레몬 제스트"], observations=original), "aroma_tags"
    ) == ["lemon_peel"]


def test_batch_carries_the_original_expression_through_review():
    from tools.catalog.manage import work

    answer = dict(value="레몬", observations=[dict(section="aroma", expression="레몬 껍질")])
    source = dict(answers={"aroma_tags": answer}, evidence=[dict(url="https://example.org/tasting")])
    result = dict(
        field="aroma_tags", result="confirmed", value="레몬",
        observations=[dict(section="aroma", expression="레몬")],
    )
    entry = work.scoped_result(dict(fields=["aroma_tags"]), source, result)
    assert entry["observations"] == answer["observations"]
    with pytest.raises(ValueError, match="differ"):
        changes.extract(entry, catalog.sample())
