import json

import pytest

from tools.catalog import evidence_store
from tools.catalog.manage import grape_names, review, store, terms
from tools.catalog.tests import test_managed_catalog as data

catalog_path = data.path


def record_name(
    db, key, basis, line=1, proposed="example_grape", name="Sample Grape", exceptions=(), **meta
):
    origin = f"out_2.jsonl:{line}"
    decision = dict(
        basis=basis,
        category="wine",
        domain="grape",
        key=key,
        result="confirmed",
        review_only=True,
        classification="new",
        proposed_key=proposed,
        scope="name_only",
        detail="review/" + origin,
        reason="reviewed name only",
    )
    source = dict(
        decision,
        id=key,
        field="grape_dictionary",
        official_name=name,
        evidence=[{"line": 1}],
        item_ids=[data.ID],
        scope_exception_ids=list(exceptions),
    )
    evidence_store.record(db, "review", origin, source, "grape_dictionary", "history", source | meta)
    return dict(
        category="wine",
        domain="grape",
        key=key,
        basis=basis,
        issues=["missing_term"],
        route="previous",
        review=decision,
    )


def test_verified_aggregate_keeps_products_and_pending_service_edits_unchanged(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        db.execute("""update item set grape_variety_keys='["sample_grape"]'""")
        db.execute(
            "insert into delivery(batch,item,patch,original) values('pending',?,'{}','{}')", (data.ID,)
        )
        terms.refresh(db)
        basis = db.execute(
            "select basis from term_review where json_extract(detail,'$.key')='sample_grape'"
        ).fetchone()[0]
        row = record_name(db, "sample_grape", basis)
        review.log(db, None, "term_decisions", row["review"])
        original = store.product(db, data.ID)
        details = json.loads(
            db.execute("select detail from term_review where basis=?", (basis,)).fetchone()[0]
        )
        db.execute(
            "update term_review set route='previous',detail=? where basis=?",
            (json.dumps(dict(details, review=row["review"])), basis),
        )
        summary = grape_names.register(db)
        assert summary["spellings"] == summary["cultivars"] == 1 and not grape_names.index(db)
        with pytest.raises(ValueError):
            grape_names.register(db, "old")
        grape_names.register(db, summary["basis"])
        assert grape_names.register(db)["spellings"] == 0
        assert store.product(db, data.ID) == original
        assert db.execute("select batch from delivery where receipt is null").fetchone()[0] == "pending"
        registry = grape_names.index(db)
        assert registry["sample_grape"]["official_name"] == "Sample Grape"
        terms.refresh(db)
        assert grape_names.index(db) == registry
        store.check_books(db)
        assert "example_grape" not in grape_names.labels.grape_keys()
        terms.decide(db, basis, "held", "tester", "check again", "new evidence")
        assert not grape_names.index(db)


def test_names_merge_by_confirmed_key_only_and_conflicts_never_resolve(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        names = [record_name(db, key, str(i), i) for i, key in enumerate(("sample_one", "sample_two"), 1)]
        grape_names.attach(db, names)
        assert {n["local_name"]["key"] for n in names} == {"example_grape"}
        conflict = record_name(db, "new_key", "3", 3, name="Merlot")
        grape_names.attach(db, [conflict])
        assert conflict["route"] == "conflict" and "merlot" in conflict["name_conflict"]["candidates"]
        variants = [
            record_name(db, "term_a", "4", 4),
            record_name(db, "term_b", "5", 5, name="Different label"),
        ]
        grape_names.attach(db, variants)
        assert all(r["route"] == "conflict" for r in variants)
        ambiguous = [record_name(db, "term_c", "6", 6), record_name(db, "term_d", "7", 7, proposed="other")]
        grape_names.attach(db, ambiguous)
        assert all(r["route"] == "conflict" for r in ambiguous)


@pytest.mark.parametrize(
    "metadata",
    [
        dict(evidence=[]),
        dict(result="deferred"),
        dict(basis="moved"),
        dict(scope="context"),
        dict(review_only=False),
        dict(next_evidence="missing"),
        dict(proposed_key="other"),
        dict(id="different"),
        dict(canonical_key="merlot"),
    ],
)
def test_missing_or_mismatched_evidence_is_held(catalog_path, metadata):
    with store.connect(catalog_path, write=True) as db:
        row = record_name(
            db,
            "source",
            "test",
            **{k: v for k, v in metadata.items() if k not in {"basis", "proposed_key"}},
        )
        row["review"].update({k: v for k, v in metadata.items() if k in {"basis", "proposed_key"}})
        grape_names.attach(db, [row])
        assert row["route"] == "previous" and "local_name" not in row


def test_usage_requires_exact_item_release_and_term_record(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        row = record_name(db, "source", "a")
        exception = record_name(db, "excluded", "b", 2, exceptions=[data.ID])
        grape_names.attach(db, [row, exception])
        registry = {r["key"]: r["local_name"] for r in [row, exception]}
        item = dict(data.sample(), grape_variety_keys=["source", "excluded", "touriga"])
        names = grape_names.for_item(db, item, registry)
        assert names["excluded"] == dict(status="scope_exception")
        assert names["touriga"] == dict(status="alias_review")
        assert names["source"]["status"] == "name_only"
        observed = dict(
            id=data.ID,
            scope="published",
            field="grape_variety_keys",
            key="source",
            proposed_key="example_grape",
            term_line=1,
            scope_of_decision="name_resolution",
            result="confirmed",
            classification="new",
            product_check="exact bottle",
            usage_verified=True,
            review_only=True,
        )
        evidence_store.record(
            db, "review", "out_3.jsonl:1", observed, observed["field"], "history", observed
        )
        matched = grape_names.for_item(db, item, registry)["source"]
        assert matched["status"] == "usage_evidence" and "current_share" not in matched
        for edit in (
            dict(id="different"),
            dict(publish_status="vintage", vintage_year=2020, wine_item_id="parent"),
        ):
            assert grape_names.for_item(db, item | edit, registry)["source"]["status"] == "name_only"
        evidence_store.record(
            db,
            "review",
            "out_3.jsonl:2",
            observed,
            observed["field"],
            "history",
            dict(observed, usage_verified=False),
        )
        assert grape_names.for_item(db, item, registry)["source"]["status"] == "name_only"


def test_new_name_cannot_take_an_already_registered_label(catalog_path):
    def add(db, key, basis, line, proposed):
        entry = record_name(db, key, basis, line, proposed=proposed)
        db.execute(
            "insert into term_review values(?,?,?,null)",
            (entry.pop("basis"), entry.pop("route"), json.dumps(entry)),
        )

    with store.connect(catalog_path, write=True) as db:
        add(db, "first", "a", 1, "one")
        preview = grape_names.register(db)
        grape_names.register(db, preview["basis"])
        assert grape_names.register(db)["updates"] == 0
        add(db, "second", "b", 2, "two")
        conflict = grape_names.register(db)
        assert conflict["conflicts"] == conflict["updates"] == 2
        with pytest.raises(ValueError, match="preview"):
            grape_names.register(db, preview["basis"])
        grape_names.register(db, conflict["basis"])
        assert all(v == dict(status="name_conflict") for v in grape_names.index(db).values())
        assert grape_names.register(db)["updates"] == 0


def test_service_projection_tracks_bottle_evidence_and_withdrawals(catalog_path, tmp_path):
    from tools.catalog.manage import grape_service

    with store.connect(catalog_path, write=True) as db:
        db.execute("""update item set grape_variety_keys='["source","excluded","merlot"]'""")
        for entry in (
            record_name(db, "source", "a", name="L'Example"),
            record_name(db, "other_source", "b", 2, name="L'Example"),
            record_name(db, "excluded", "c", 3, "unrelated", "Other", [data.ID]),
            record_name(db, "clash", "d", 4, "clash", "Merlot"),
        ):
            db.execute(
                "insert into term_review values(?,?,?,null)",
                (entry.pop("basis"), entry.pop("route"), json.dumps(entry)),
            )
        with pytest.raises(ValueError, match="refresh"):
            grape_service.projection(db)
        grape_names.register(db, grape_names.register(db)["basis"])
        names, before = grape_service.projection(db)
        assert before["cultivars"] == 2 and before["spellings"] == 3
        assert names["uses"] == []
        assert names["names"][0] == dict(
            key="example_grape", label="L'Example", spellings=["other_source", "source"]
        )
        evidence = dict(
            id=data.ID,
            scope="published",
            field="grape_variety_keys",
            key="source",
            proposed_key="example_grape",
            term_line=1,
            scope_of_decision="name_resolution",
            result="confirmed",
            classification="new",
            product_check="internal observation",
            usage_verified=True,
            review_only=True,
        )
        evidence_store.record(
            db, "review", "out_3.jsonl:1", evidence, evidence["field"], "history", evidence
        )
        initial = db.total_changes
        output = tmp_path / "projection.sql"
        with pytest.raises(ValueError, match="fresh"):
            grape_service.export(db, output, before["basis"])
        assert not output.exists()
        data_out, preview = grape_service.projection(db)
        assert preview["products"] == preview["links"] == 1
        assert data_out["uses"][0]["raw_key"] == "source"
        assert grape_service.export(db, output, preview["basis"]) == preview
        script = output.read_text()
        assert "L''Example" in script and "internal observation" not in script and "record" not in script
        with pytest.raises(FileExistsError):
            grape_service.export(db, output, preview["basis"])
        assert db.total_changes == initial
        for change in (
            "update inspection set identity_hold=1",
            "update inspection set scope_changed=1",
            "insert into incoming values('" + data.ID + "','changed',null)",
            """update item set fit_review_fields='["grape_variety_keys"]'""",
            "update item set vintage_year=2020",
            "update item set publish_status='staging'",
        ):
            db.execute("savepoint hold")
            db.execute(change)
            assert grape_service.projection(db)[0]["uses"] == []
            db.execute("rollback to hold")
            db.execute("release hold")
