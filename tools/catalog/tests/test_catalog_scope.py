import hashlib
import json

import pytest

from tools.catalog import evidence_store
from tools.catalog.manage import (
    field_scope,
    fields,
    history,
    quality,
    review,
    sensory_archive,
    store,
    work,
)
from tools.catalog.manage.__main__ import show
from tools.catalog.tests import test_managed_catalog as catalog

catalog_path = catalog.path
ID = catalog.ID


def archive(db, name, data):
    content = (json.dumps(data, ensure_ascii=False) + "\n").encode()
    return history.save(db, "collect", name, content, expected=hashlib.sha256(content).hexdigest())


def test_queue_upgrade_refreshes_formatting_and_protects_writes_from_earlier_clients(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        # v2 had already retired the import queue into inspection.detail.
        assert not db.execute("select 1 from sqlite_master where name like 'queue_%'").fetchone()
        db.execute("update catalog_meta set version=2")
        db.execute("""update inspection set detail='{"formatting":["old"],"held":["sweetness"]}'""")
        db.execute("update item set style_key='orange_wine'")
        db.execute("insert into field_work values(?,'astringency','alongside')", (ID,))
    with pytest.raises(ValueError, match="incompatible"), store.connect(catalog_path, write=True):
        pass
    with store.connect(catalog_path, upgrading=True, write=True) as db:
        before = store.product(db, ID)
        preview = quality.scan(db)
        assert preview["delta"]["writer_update"] and preview["delta"]["formatting_updates"] == 1
        assert not db.total_changes
        assert quality.scan(db, apply=True)["applied"]
        assert db.execute("select version from catalog_meta").fetchone()[0] == store.VERSION > 2
        assert "old" not in db.execute("select detail from inspection").fetchone()[0]
        routes = dict(db.execute("select field,route from field_work"))
        assert routes["sweetness"] == "held" and routes["astringency"] == "alongside"
        assert not any(quality.scan(db)["delta"].values())
        assert store.product(db, ID) == before


def test_other_field_never_unblocks_collection_or_overrides_independent_hold(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        row = catalog.sample()
        evidence_store.record(db, "job", "1", {"id": ID}, "abv_percent", "history", {"previous": "other"})
        rid = db.execute("select max(id) from record").fetchone()[0]
        review.log(
            db,
            ID,
            "catalog_trace",
            dict(
                identity=fields.identity_stamp(row),
                held_fields={"abv_percent": dict(relation="other_field", records=[rid])},
            ),
        )
        detail = {"history": {"abv_percent": {"held": "job/1"}}}
        db.execute("update inspection set detail=?,identity_hold=1", (json.dumps(detail),))
        scope = field_scope.decisions(db, {ID: row})[ID]
        assert field_scope.plan(row, detail, [], scope)[1]["abv_percent"] == "review_result"
        assert (
            field_scope.plan(row, dict(detail, held=["abv_percent"]), [], scope)[1]["abv_percent"] == "held"
        )
        assert (
            field_scope.plan(row, detail, [("abv_percent", "review", "confirmed")], scope)[1]["abv_percent"]
            == "check_evidence"
        )
        changed = dict(history={"abv_percent": {"held": "job/2"}})
        assert field_scope.plan(row, changed, [], scope)[1]["abv_percent"] == "held"
        assert not field_scope.decisions(db, {ID: dict(row, name_ko="changed")})[ID]
        quality.scan(db, apply=True)
        assert not db.execute("select * from available").fetchone()
        review.refresh_fields(db, ID, row, [])
        assert dict(db.execute("select field,route from field_work"))["abv_percent"] == "review_result"
        assert not any(quality.scan(db)["delta"].values())


def test_only_verified_exemptions_remove_requirements_and_wood_is_partial():
    wine = dict(catalog.sample(), grape_variety_keys=[], ingredient_keys=["grape"])
    assert "grape_variety_keys" in field_scope.plan(wine, {}, [], {})[0]
    scope = dict(checks={"grape_requirement": dict(result="not_applicable_to_non_grape")})
    gaps, routes, notes, _ = field_scope.plan(wine, {}, [], scope)
    assert "grape_variety_keys" not in gaps and "grape_variety_keys" not in routes
    assert notes["grape_variety_keys"][0] == "not_applicable"
    whisky = dict(
        wine, category="whisky", style_key="single_malt_whisky", production_process_keys=["american_oak"]
    )
    gaps, routes, notes, _ = field_scope.plan(whisky, {}, [], {})
    assert notes["cask_details"][0] == "partial" and "cask_details" in gaps
    assert "peat_details" in routes
    whisky["production_process_keys"].append("ex_sherry_cask")
    assert "cask_details" not in field_scope.plan(whisky, {}, [], {})[0]


def test_archive_and_nested_findings_are_searchable_once_without_publishing(catalog_path, tmp_path):
    with store.connect(catalog_path, write=True) as db:
        original = store.product(db, ID)
        obs = dict(expression="흰 복숭아", tag="peach", section="aroma")
        evidence_store.record(
            db, "j", "1", dict(id=ID), "cask_details", "history", {"findings": {"observations": [obs]}}
        )
        archive(
            db,
            "observations.jsonl",
            dict(
                id=ID,
                observations=[
                    obs,
                    dict(expression="레몬 껍질", section="finish"),
                    dict(expression="잘못된 구간", section=None),
                ],
            ),
        )
        basis = dict(
            field="aroma_note", source_url="https://example.org/", source_excerpt="private", inferred=False
        )
        key = archive(
            db,
            "enrichment/editorial_sensory.jsonl",
            dict(
                alcohol_item_id=ID,
                source_basis=[
                    basis,
                    dict(basis, withdrawn=True),
                    dict(basis, inferred=True),
                    dict(basis, alcohol_item_id="other"),
                ],
            ),
        )
        before = db.total_changes
        preview = sensory_archive.index(db)
        assert preview["changes"] == 2 and db.total_changes == before
        assert sensory_archive.index(db, apply=True)["applied"]
        assert not sensory_archive.index(db, apply=True)["changes"]
        out = show(db, ID)
        assert {r["field"] for r in out["sensory_clues"]} == {"aroma_tags", "finish_tags"}
        assert len(out["archived_notes"]) == 1
        assert "private" not in str(out["archived_notes"]) and "https:" not in str(out["archived_notes"])
        history.restore(db, key, tmp_path / "row.json", position=1)
        assert store.product(db, ID) == original and not db.execute("select 1 from delivery").fetchone()
        record_id = db.execute("select id from record where kind='archived_expression'").fetchone()[0]
        with pytest.raises(ValueError):
            catalog.changes.consider(db, record_id)
        assert not db.execute("select 1 from finding").fetchone()


def test_index_rejects_bad_archive_before_any_writes(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        archive(db, "evidence.jsonl", dict(id=ID, expression="레몬 껍질", section="aroma"))
        db.execute("update archive_content set size=size+1")
        before = db.total_changes
        with pytest.raises(ValueError, match="damaged"):
            sensory_archive.index(db, apply=True)
        assert db.total_changes == before


def test_ready_for_research_is_distinct_from_holds_and_partial_cask_data(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        db.execute(
            "update item set category='whisky',style_key='single_malt_whisky',grape_variety_keys='[]',region_key=null,production_process_keys=?",
            (json.dumps(["american_oak"]),),
        )
        task = dict(id=ID, fields=["cask_details"], scope="published", category="whisky")
        assert work.companions(db, task)["known_cask_attributes"] == ["american_oak"]
        details = {"cask_details": ("partial", "american_oak")}
        args = dict(notes=details, other=set(), decisions={})
        assert (
            field_scope.next_step("cask_details", "missing", blocked=False, **args)
            == "부족한 세부 정보 조사"
        )
        assert field_scope.next_step("cask_details", "missing", blocked=True, **args) == "상품 보류"
        assert field_scope.next_step("cask_details", "held", blocked=False, **args) == "해당 항목 보류"


def test_expression_does_not_cross_product_or_phase_boundaries(catalog_path):
    from tools.catalog.manage import sensory_history

    with store.connect(catalog_path, write=True) as db:
        obs = dict(expression="레몬 껍질", section="aroma")
        for n, data in enumerate(
            (
                {"observations": [dict(obs, id="another")]},
                {"findings": {"withdrawn": True, "observations": [obs]}},
                {"observations": [dict(obs, inferred=True)]},
                {"observations": [dict(obs, section="finish")]},
            )
        ):
            evidence_store.record(db, "batch", str(n), dict(id=ID), "aroma_tags", "history", data)
        assert not list(sensory_history.records(db))
        assert not list(sensory_history.suggestions(db))
