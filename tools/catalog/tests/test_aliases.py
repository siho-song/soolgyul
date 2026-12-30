import json

import pytest

from tools.catalog import observations
from tools.catalog.dictionary import project
from tools.catalog.manage import alias_queue, aliases, changes, grape_names, review, standardize, store
from tools.catalog.normalization import labels
from tools.catalog.tests import test_managed_catalog as catalog

catalog_path = catalog.path


def decide(db, field, word, target=None, *, mode="link", category="wine", country=None):
    options = dict(
        country=country, mode=mode, target=target, owner="tester", reason="verified sample label"
    )
    preview = aliases.decide(db, category, field, word, **options)
    return aliases.decide(db, category, field, word, expected=preview["basis"], **options)


def test_shared_categories_use_real_drinks_and_keep_disjoint_terms():
    assert {cat for cat, _, _ in labels.catalog_labels()} == set(project.DRINKS)
    for cat in project.DRINKS:
        assert labels.term("ingredient_keys", "정제수", cat) == "water_material"
        assert labels.term("ingredient_keys", "이스트", cat) == "yeast"
        assert labels.term("production_process_keys", "병 숙성", cat) == "bottle_ageing"
    assert labels.term("ingredient_keys", "사과", "whisky") != "apple"


def test_alias_approval_replays_a_blocked_finding_and_preserves_raw(catalog_path, tmp_path):
    with store.connect(catalog_path, write=True) as db:
        fid = catalog.observe(db, "grapes", "새표기 60%, Chardonnay 40%")
        with pytest.raises(ValueError):
            changes.preview(db, [fid])
        out = tmp_path / "before.jsonl"
        alias_queue.scan(db, out)
        rows = [json.loads(x) for x in out.read_text().splitlines()]
        row = next(x for x in rows if x["word"] == "새표기")
        assert row["status"] == "missing" and row["findings"] == [fid] and row["records"]
        result = decide(db, "grapes", "새표기", "merlot")
        assert result["status"] == "reviewed"
        assert result["recheck"] == {"preview": [fid]}
        plan = changes.preview(db, [fid])
        assert plan["patch"]["grape_shares"] == {"merlot": 60, "chardonnay": 40}
        assert plan["patch"]["grape_variety_keys"] == ["merlot", "chardonnay"]
        assert "새표기" in db.execute("select reading from finding").fetchone()[0]
        assert not db.execute("select 1 from delivery").fetchone()
        assert store.flat(store.product(db, catalog.ID)) == catalog.sample()
        assert alias_queue.scan(db)["groups"]["reviewed"] >= 1
        assert decide(db, "grapes", "새표기", mode="revoke")["recheck"] == {"review": [fid]}
        with pytest.raises(ValueError):
            changes.preview(db, [fid])


def test_scoped_regions_and_producers_are_not_global(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        decide(db, "region", "특별 산지", "it_toscana", country="IT")
        region = catalog.observe(db, "region_key", "특별 산지")
        with pytest.raises(ValueError):
            changes.preview(db, [region])
        country = catalog.observe(db, "country_code", "ITA")
        assert changes.preview(db, [region, country])["patch"]["region_key"] == "it_toscana"
        with pytest.raises(ValueError):
            decide(db, "region", "엉뚱한 산지", "it_toscana", country="FR")
        with pytest.raises(ValueError):
            decide(db, "producer", "새이름", "producer", country="FR")
        hit = decide(db, "producer", "새이름", "producer", country="FR", mode="search")
        assert hit["candidates"] == ["producer"] and "target" not in hit
        assert aliases.decide(db, "wine", "producer", "새이름", country="IT")["status"] == "missing"
        assert aliases.decide(db, "wine", "producer", "새이름")["status"] == "need_country"


def test_aliases_share_a_scope_with_measurements_and_never_drop_duplicates(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        decide(db, "grapes", "별칭", "merlot")
        decide(db, "process", "병에서 숙성", "bottle_ageing")
        decide(db, "aroma_tags", "신선 사과향", "apple")
        resolve = aliases.Registry(db).for_item(catalog.sample())
        assert observations.proportions({"별칭": "85%"}, resolve=resolve) == {"merlot": 85}
        with pytest.raises(ValueError, match="duplicate"):
            observations.proportions({"별칭": "85%", "merlot": "15%"}, resolve=resolve)
        with pytest.raises(ValueError, match="duplicate"):
            observations.blend(["메를로", "별칭"], resolve)
        assert observations.reading(
            dict(field="making_amounts", value={"병에서 숙성": {"months": 6}}),
            "making_amounts",
            item=catalog.sample(),
            resolve=resolve,
        ) == {"bottle_ageing": {"months": [6, 6]}}
        assert resolve("aroma_tags", "신선 사과향") == "apple"
        assert resolve("finish_tags", "신선 사과향") == "신선 사과향"
        assert (
            aliases.Registry(db).for_item({"category": "sake"})("aroma_tags", "신선 사과향")
            == "신선 사과향"
        )
        assert aliases.decide(db, "wine", "aroma_tags", "fruit")["status"] == "exact"


def test_alias_does_not_override_collisions_search_only_or_revoked_scope(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        for name in ("touriga", "Moscato Giallo", "샤도네", "Merlot + Chardonnay", "50% x"):
            with pytest.raises(ValueError):
                decide(db, "grapes", name, "merlot")
        with pytest.raises(ValueError):
            decide(db, "finish_tags", "부드러움", "smooth_texture")
        assert decide(db, "grapes", "예시", "merlot", mode="search")["status"] == "search"
        assert aliases.Registry(db).for_item(catalog.sample())("grapes", "예시") == "예시"
        args = dict(mode="link", target="merlot", owner="tester", reason="verified")
        preview = aliases.decide(db, "wine", "grapes", "예시", **args)
        decide(db, "grapes", "예시", mode="hold")
        with pytest.raises(ValueError, match="preview changed"):
            aliases.decide(db, "wine", "grapes", "예시", expected=preview["basis"], **args)
        with pytest.raises(ValueError, match="requires_review"):
            aliases.Registry(db).for_item(catalog.sample())("grapes", "예시")


def test_standardize_rechecks_only_open_c6_with_matching_scope(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        db.execute(
            """update item set grape_variety_keys='["new_synonym"]',grape_shares='{"new_synonym":100}'"""
        )
        review.flag(db, catalog.ID, "C6 품종 사전 미연결 new_synonym")
        decide(db, "grapes", "new_synonym", "merlot", country="IT")
        assert not standardize.run(db)["eligible"]
        decide(db, "grapes", "new_synonym", "merlot", country="FR")
        assert standardize.run(db)["repaired"] == 1
        db.execute("update review set status='보류',next_check='new bottle'")
        assert not standardize.run(db)["eligible"]


def test_old_hold_and_review_metadata_cannot_be_overridden(catalog_path, tmp_path):
    with store.connect(catalog_path, write=True) as db:
        fid = catalog.observe(db, "grapes", "포도 원표기")
        db.execute("update finding set status='held'")
        result = decide(db, "grapes", "포도 원표기", "merlot")
        assert result["recheck"] == {"held": [fid]}
        assert db.execute("select status from finding").fetchone()[0] == "held"
        export = tmp_path / "out.jsonl"
        alias_queue.scan(db, export)
        row = next(
            r for r in map(json.loads, export.read_text().splitlines()) if r["word"] == "포도 원표기"
        )
        assert row["target"] == "merlot" and row["findings"] == [fid]
        with pytest.raises(FileExistsError):
            alias_queue.scan(db, export)


def test_canonical_spelling_in_later_dictionary_makes_old_link_unusable(catalog_path, monkeypatch):
    with store.connect(catalog_path, write=True) as db:
        decide(db, "grapes", "sample_renamed", "merlot")
        monkeypatch.setattr(labels, "grape_candidates", lambda word: {"chardonnay": {"name"}})
        registry = aliases.Registry(db)
        assert registry.lookup(aliases.scope("wine", "grapes", "sample_renamed"))["status"] == "conflict"
        with pytest.raises(ValueError, match="requires_review"):
            registry.for_item(catalog.sample())("grapes", "sample_renamed")


def test_existing_identifier_cannot_disappear_in_a_successful_label_lookup(catalog_path, tmp_path):
    with store.connect(catalog_path, write=True) as db:
        db.execute("""update item set grape_variety_keys='["verdicchio"]'""")
        assert labels.grape("verdicchio") == "verdicchio_bianco"
        assert labels.stored_grape_needs_review("verdicchio")
        out = tmp_path / "review.jsonl"
        alias_queue.scan(db, out)
        group = next(
            row for row in map(json.loads, out.read_text().splitlines()) if row["word"] == "verdicchio"
        )
        assert group["status"] == "stored_key" and "target" not in group
        assert group["items"] == [catalog.ID]
        assert standardize.run(db)["reasons"]["alias_requires_review"] == 1


def test_legacy_synonym_requires_country_review_and_can_be_revoked(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        for word, target, code in [
            ("rolle", "vermentino", None),
            ("rolle", "merlot", "FR"),
            ("touriga", "touriga_nacional", "PT"),
            ("malvasia_fina", "malvasia", "PT"),
            ("verdicchio", "verdicchio_bianco", "IT"),
            ("other", "merlot", "FR"),
        ]:
            with pytest.raises(ValueError):
                decide(db, "grapes", word, target, country=code, mode="synonym")
        with pytest.raises(ValueError):
            decide(db, "region", "other", "it_toscana", country="IT", mode="synonym")
        with pytest.raises(ValueError):
            decide(db, "grapes", "rolle", "vermentino", country="FR")
        result = decide(db, "grapes", "rolle", "vermentino", country="FR", mode="synonym")
        assert result["status"] == "reviewed"
        for code in (None, "US", "IT"):
            assert aliases.decide(db, "wine", "grapes", "Rolle", country=code)["status"] == "conflict"
        assert decide(db, "grapes", "rolle", country="FR", mode="revoke")["status"] == "conflict"


def test_synonym_rekeys_shares_with_the_grape_but_never_merges_cultivars(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        db.execute("""update item set grape_variety_keys='["rolle","chardonnay"]',
                   grape_shares='{"rolle":60,"chardonnay":40}'""")
        assert not standardize.run(db)["eligible"]
        decide(db, "grapes", "rolle", "vermentino", country="FR", mode="synonym")
        summary, edits, _ = standardize.plan(db)
        assert summary["eligible"] == 1
        assert edits[catalog.ID][1] == {
            "grape_variety_keys": ["vermentino", "chardonnay"],
            "grape_shares": {"vermentino": 60, "chardonnay": 40},
        }
        for other in ("vermentino", "touriga", "verdicchio"):
            db.execute(
                "update item set grape_variety_keys=?,grape_shares='{}'", (json.dumps(["rolle", other]),)
            )
            assert not standardize.run(db)["eligible"]
        db.execute("""update item set grape_variety_keys='["rolle"]',grape_shares='{"rolle":100}'""")
        review.flag(db, catalog.ID, "manual")
        assert not standardize.run(db)["eligible"]


def test_synonym_evidence_understands_stored_shares_and_new_readings(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        db.execute("""update item set grape_variety_keys='["rolle","chardonnay"]',
                   grape_shares='{"rolle":60,"chardonnay":40}'""")
        decide(db, "grapes", "rolle", "vermentino", country="FR", mode="synonym")
        fid = catalog.observe(db, "grapes", "Rolle 55%, Chardonnay 45%")
        plan = changes.preview(db, [fid])
        assert plan["patch"]["grape_shares"] == {"vermentino": 55, "chardonnay": 45}
        assert plan["patch"]["grape_variety_keys"] == ["vermentino", "chardonnay"]


@pytest.mark.parametrize(
    "reading,reason",
    [
        ("Rolle 80%, Chardonnay 40%", "C[0-9]"),
        ("Chardonnay 100%", "cannot discard"),
    ],
)
def test_reviewed_synonym_does_not_allow_bad_blends(catalog_path, reading, reason):
    with store.connect(catalog_path, write=True) as db:
        db.execute("""update item set grape_variety_keys='["rolle","chardonnay"]',grape_shares='{}'""")
        decide(db, "grapes", "rolle", "vermentino", country="FR", mode="synonym")
        fid = catalog.observe(db, "grapes", reading)
        with pytest.raises(ValueError, match=reason):
            changes.preview(db, [fid])


def test_synonym_rechecked_against_current_index_and_local_names(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        decide(db, "grapes", "tinta_amarela", "trincadeira", country="PT", mode="synonym")
        key = aliases.scope("wine", "grapes", "Tinta Amarela", "PT")
        book = aliases.Registry(db)
        assert book.lookup(key)["target"] == "trincadeira"
        book.local_grapes[labels.fold("tinta amarela")].add("merlot")
        assert book.lookup(key)["status"] == "conflict"
        with pytest.raises(ValueError, match="requires_review"):
            book.for_item({"country_code": "PT", "category": "wine"})("grapes", "tinta_amarela")


def test_regional_synonym_only_matches_exact_product_region(catalog_path, tmp_path):
    with store.connect(catalog_path, write=True) as db:
        opts = dict(country="PT", mode="synonym", target="vinhao", owner="tester", reason="only in Douro")
        with pytest.raises(ValueError):
            aliases.decide(db, "wine", "grapes", "sousao", region="fr_pauillac", **opts)
        args = dict(opts, region="pt_douro")
        preview = aliases.decide(db, "wine", "grapes", "sousao", **args)
        entry = aliases.decide(db, "wine", "grapes", "sousao", expected=preview["basis"], **args)
        assert entry["status"] == "reviewed"
        book = aliases.Registry(db)
        for region in (None, "pt_vinho_verde", "pt_douro"):
            row = dict(category="wine", country_code="PT", region_key=region)
            resolve = book.for_item(row)
            if region == "pt_douro":
                assert resolve("grapes", "Sousão") == "vinhao"
            else:
                assert resolve("grapes", "Sousão") == "Sousão"
                with pytest.raises(ValueError):
                    observations.blend(["sousao"], resolve)
        db.execute("""update item set country_code='PT',region_key='pt_douro',
            grape_variety_keys='["sousao"]',grape_shares='{"sousao":100}'""")
        out = tmp_path / "review.jsonl"
        alias_queue.scan(db, out)
        linked = [r for r in map(json.loads, out.read_text().splitlines()) if r.get("target") == "vinhao"]
        assert len(linked) == 1 and linked[0]["items"] == [catalog.ID]
        assert linked[0]["scope"][-1] == "pt_douro"
        product = store.flat(store.product(db, catalog.ID))
        assert grape_names.for_item(db, product, aliases=book)["sousao"]["status"] == "reviewed_synonym"
        assert grape_names.for_item(db, product)["sousao"]["status"] == "alias_review"
        assert standardize.run(db)["eligible"] == 1
        db.execute("update item set region_key='pt_vinho_verde'")
        assert not standardize.run(db)["eligible"]


def test_group_lookup_does_not_turn_a_group_into_a_cultivar(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        for listed in (
            ["lambrusco"],
            ["lambrusco_salamino", "lambrusco_marani"],
            ["lambrusco", "lambrusco_marani"],
        ):
            db.execute("update item set grape_variety_keys=?,grape_shares='{}'", (json.dumps(listed),))
            result = grape_names.group_items(db, "Lambrusco Marani")
            assert result == grape_names.group_items(db, "lambrusco")
            assert result["count"] == 1
            assert result["items"] == [
                dict(id=catalog.ID, stated=listed, overlap=len(listed) > 1 and "lambrusco" in listed)
            ]
        assert aliases.decide(db, "wine", "grapes", "Lambrusco Marani")["group"] == "lambrusco"
        with pytest.raises(ValueError):
            decide(db, "grapes", "lambrusco_marani", "lambrusco")
        with pytest.raises(ValueError):
            grape_names.group_items(db, "touriga")


def test_reviewed_name_used_for_audit_only_in_its_scope_without_losing_a_share(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        decide(db, "grapes", "meunier", "pinot_meunier", country="FR", mode="synonym")
        raw = dict(
            catalog.sample(),
            grape_variety_keys=["chardonnay", "meunier"],
            grape_shares={"chardonnay": 80, "pinot_meunier": 20},
        )
        other = dict(raw, country_code="US")
        clash = dict(raw, grape_shares={"meunier": 60, "pinot_meunier": 40})
        audited = aliases.audit_items(db, {"a": raw, "b": other, "c": clash})
        assert audited["a"]["grape_variety_keys"] == ["chardonnay", "pinot_meunier"]
        assert audited["a"]["grape_shares"] == raw["grape_shares"]
        assert audited["b"] == other and audited["c"] == clash
        assert raw["grape_variety_keys"][-1] == "meunier"
        # Simulate a pre-constraint snapshot. Today's local DB rejects that mismatched raw input.
        from tools.catalog.manage import normalize
        from tools.catalog.field_rules import check

        current = store.product(db, catalog.ID)
        current["item"].update(
            grape_variety_keys=raw["grape_variety_keys"], grape_shares=raw["grape_shares"]
        )
        vocab = check.Vocab.load()
        row, problems = normalize.candidate(
            current, store.flat(current), vocab, normalize.replacements(), aliases.Registry(db)
        )
        assert not problems and row["grape_variety_keys"] == audited["a"]["grape_variety_keys"]
        proposed = {catalog.ID: row}
        normalize.screen({catalog.ID: audited["a"]}, proposed, {}, vocab, set())
        assert catalog.ID in proposed


def test_percentages_only_reuse_verified_spelling_and_recheck_duplicate_shares(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        db.execute("""update item set grape_variety_keys='["meunier","chardonnay"]',
            grape_shares='{"meunier":20,"chardonnay":80}'""")
        decide(db, "grapes", "meunier", "pinot_meunier", country="FR", mode="synonym")
        fid = catalog.observe(db, "grape_shares", {"Meunier": 25, "Chardonnay": 75})
        patch = changes.preview(db, [fid])["patch"]
        assert patch["grape_variety_keys"] == ["pinot_meunier", "chardonnay"]
        assert patch["grape_shares"] == {"pinot_meunier": 25, "chardonnay": 75}
        with pytest.raises(ValueError, match="duplicate"):
            observations.proportions(
                {"meunier": 10, "pinot_meunier": 15, "chardonnay": 75},
                resolve=aliases.Registry(db).for_item(catalog.sample()),
            )
