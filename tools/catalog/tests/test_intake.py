import json
import sqlite3
from pathlib import Path

import pytest

from tools.catalog.enrichment.generate_assignment_contract import grape_registry_sql
from tools.catalog.field_rules.check import MAX_KEYS, Vocab
from tools.catalog.intake import HOLD_FIELDS, apply_batch, main, prepare_change
from tools.catalog.local_rows import load_rows
from tools.catalog.normalization.abv import ABV_FIELDS, ABV_MAX
from tools.catalog.normalization.names import replacements
from tools.catalog.sensory.level_source_grades import LEVELS


@pytest.fixture(scope="module")
def rules():
    return dict(vocab=Vocab.load(), rules=replacements())


def bottle(uid="a", category="wine", **values):
    return {"item": dict(id=uid, name_ko="기존", category={"category_key": category},
                         publish_status="published", **values), "body": 3, "level_sources": {"body": 1}}


def change(row, **patch):
    keys = set(patch)
    if "abv_text" in keys:
        keys = keys - {"abv_text"} | set(ABV_FIELDS)
    return dict(id=row["item"]["id"], guard={"category": row["item"]["category"]["category_key"]},
                before={k: row.get(k, row["item"].get(k)) for k in keys}, after=patch)


def test_normalization_preserves_source_and_unrelated_values(rules):
    row = bottle(category="whisky", age_statement_years=16, abv_percent=43)
    title = "발렌타인 싱글몰트 글렌버기 16년 스몰 배치 2 (700ml)"
    patch = change(row, name_ko=title, abv_text="40,2% ~ 43%", acidity=2, level_sources={"acidity": 2})
    result = prepare_change(row, patch, **rules)
    item = result["item"]
    assert item["name_ko"] == "발렌타인 16년 싱글 몰트 글렌버기 스몰 배치 2"
    assert item["other_names"] == [title.removesuffix(" (700ml)")]
    assert item["abv_percent"] is None and (item["abv_min_percent"], item["abv_max_percent"]) == (40.2, 43)
    assert result["level_sources"] == {"body": 1, "acidity": 1}
    assert row["item"]["abv_percent"] == 43 and patch["after"]["name_ko"] == title
    assert row["level_sources"] == {"body": 1}


def test_grape_aliases_resolve_only_after_collision_checks(rules):
    row = bottle()
    patch = change(row, grape_variety_keys=["Shiraz", "merlot"], grape_shares={"shiraz": [40, 60], "merlot": [40, 60]})
    item = prepare_change(row, patch, **rules)["item"]
    assert item["grape_variety_keys"] == ["syrah", "merlot"]
    assert item["grape_shares"] == {"syrah": [40, 60], "merlot": [40, 60]}
    # A search label alone cannot resolve a compatibility alias, even via the older importer.
    with pytest.raises(ValueError, match="alias_requires_review"):
        prepare_change(row, change(row, grape_variety_keys=["Touriga", "syrah"],
            grape_shares={"touriga": [40, 60], "syrah": [40, 60]}), **rules)
    old = dict(row, item=dict(row["item"],grape_variety_keys=["malvasia_fina"],grape_shares={}))
    with pytest.raises(ValueError, match="replace a cultivar"):
        prepare_change(old, change(old, grape_variety_keys=["malvasia"]), **rules)
    patch = change(row, grape_variety_keys=["syrah"], grape_shares={"syrah": 50}, fit_review_fields=["grape_shares"])
    assert prepare_change(row, patch, **rules)["item"]["grape_shares"] == {"syrah": 50}


@pytest.mark.parametrize("patch", [
    dict(name_ko="  "), dict(name_ko=5), dict(abv_percent=True), dict(korea_sale_seen=1),
    dict(abv_percent=13.235), dict(abv_percent=81), dict(abv_text="15% 이상 16% 미만"),
    dict(abv_text="15%", abv_percent=14), dict(abv_min_percent=12, abv_max_percent=14, abv_percent=13),
    dict(abv_needs_review=True), dict(abv_min_percent=12, abv_max_percent=14, upper_exclusive=True),
    dict(grape_variety_keys=["touriga", "touriga_nacional"]),
    dict(grape_variety_keys=["touriga"], grape_shares={"touriga": 50, "touriga_nacional": 50}),
    dict(grape_variety_keys=["merlot"], grape_shares={"merlot": 50}),
    dict(grape_variety_keys=["merlot", "syrah"], grape_shares={"merlot": 100}),
    dict(grape_variety_keys=["merlot", "syrah"], grape_shares={"merlot": 60, "syrah": 60},
         fit_review_fields=["grape_shares"]),
    dict(grape_variety_keys=["unknown_grape"]), dict(grape_shares={"merlot": 100}),
    dict(rice_polishing_percent=48), dict(age_statement_years=2.5),
    dict(making_amounts={"oak": {"months": [6, 12]}}), dict(production_process_keys=["kimoto_starter"]),
    dict(country_code="JP", region_key="fr_bourgogne"), dict(style_key="single_malt_whisky"),
    dict(body=2), dict(body=4, level_sources={"body": 4}), dict(level_sources={"sweetness": 1}),
    dict(acidity="3", level_sources={"acidity": 1}), dict(acidity=3, level_sources={"acidity": True}),
    dict(acidity=3, level_sources={"acidity": 1, "body": 4}),
    dict(country_code=False), dict(region_key=0), dict(style_key=[]), dict(aroma_tags=["vanilla", "vanilla"]),
    dict(aroma_tags=["unknown_tag"]), dict(korea_sale_seen=1), dict(suggested_price_won=15000),
    dict(serving_temp_low_c=14, serving_temp_high_c=12), dict(publish_status="published"),
    dict(fit_review_fields=["other"]),
])
def test_rejects_invalid_facts(rules, patch):
    row = bottle()
    with pytest.raises(ValueError):
        prepare_change(row, change(row, **patch), **rules)


def test_mutually_exclusive_processes_are_caught_on_import_and_in_the_audit(rules):
    row = bottle(category="whisky")
    fields = dict(production_process_keys=["chill_filtration", "non_chill_filtered"])
    with pytest.raises(ValueError, match="excluded_combination"):
        prepare_change(row, change(row, **fields), **rules)
    from tools.catalog.field_rules.check import check
    row["item"].update(fields)
    assert check([row], rules["vocab"]).count("C2") == 1


def test_legacy_repairs_leave_unrelated_defects_alone(rules):
    row = bottle(grape_variety_keys=["unknown_grape"], fit_review_fields=["grape_variety_keys"])
    row["acidity"] = 4
    changed = prepare_change(row, change(row, body=4, level_sources={"body": 1}), **rules)
    assert changed["level_sources"] == {"body": 1} and changed["acidity"] == 4
    assert changed["item"] == row["item"]
    with pytest.raises(ValueError, match="clear review"):
        prepare_change(row, change(row, fit_review_fields=[]), **rules)


def catalog(tmp_path, *rows):
    db = tmp_path / "rows.sqlite3"
    with sqlite3.connect(db) as conn:
        conn.execute("create table products (id text primary key, current text)")
        conn.executemany("insert into products values (?,?)", [(r["item"]["id"], json.dumps(r)) for r in rows])
    return db


def test_batch_requires_fresh_guards_and_backs_up_once(tmp_path):
    a, b = bottle(), bottle("b")
    db = catalog(tmp_path, a, b)
    one = change(a, abv_text="12~13%")
    two = change(b, sweetness=3, level_sources={"sweetness": 1})
    for bad in [one, dict(two, guard={"category": "sake"}), dict(two, before={}),
                dict(two, id="unknown"), change(b, body=6, level_sources={"body": 1})]:
        with pytest.raises(ValueError):
            apply_batch(db, [one, bad], apply=True)
    job = tmp_path / "changes.jsonl"
    job.write_text("\n".join(map(json.dumps, [one, two])))
    assert main([str(job), "--db", str(db)]) == 0
    assert list(load_rows(db)) == [a, b] and not (tmp_path / "backups").exists()
    with pytest.raises(SystemExit):
        main([str(job), "--db", str(db), "--apply"])
    assert len(apply_batch(db, [one, two], apply=True)) == 2
    [backup] = (tmp_path / "backups").glob("*.sqlite3")
    assert list(load_rows(backup)) == [a, b]
    first, second = load_rows(db)
    assert first["item"]["abv_max_percent"] == 13 and first["item"]["abv_percent"] is None
    assert second["sweetness"] == 3 and second["level_sources"] == {"body": 1, "sweetness": 1}
    with pytest.raises(ValueError, match="stale"):
        apply_batch(db, [one], apply=True)


def test_failed_update_rolls_back_the_whole_batch(tmp_path):
    a, b = bottle(), bottle("b")
    db = catalog(tmp_path, a, b)
    with sqlite3.connect(db) as conn:
        conn.execute("""create trigger stop_update before update on products when new.id='b'
                     begin select raise(abort, 'cannot update b'); end""")
    with pytest.raises(sqlite3.IntegrityError, match="cannot update"):
        apply_batch(db, [change(a, abv_percent=13), change(b, abv_percent=15)], apply=True)
    assert list(load_rows(db)) == [a, b]


def test_checks_both_ends_of_a_vintage_after_all_changes(tmp_path):
    a = bottle(style_key="red_wine")
    b = bottle("b", style_key="red_wine", wine_item_id="a", vintage_year=2012)
    b["item"]["publish_status"] = "vintage"
    db = catalog(tmp_path, a, b)
    for patch in [change(a, style_key="white_wine"), change(b, style_key="white_wine"), change(a, vintage_year=2012)]:
        with pytest.raises(ValueError, match="C5"):
            apply_batch(db, [patch])
    assert len(apply_batch(db, [change(r, style_key="white_wine") for r in (a, b)])) == 2


def test_vintage_blend_cannot_bypass_a_conflicting_link(tmp_path):
    a = bottle(style_key="red_wine", producer_id="p")
    b = bottle("b", style_key="red_wine", producer_id="q", vintage_year=2018, wine_item_id="a",
               grape_variety_keys=["merlot", "syrah"], grape_shares={})
    b["item"]["publish_status"] = "vintage"
    db = catalog(tmp_path, a, b)
    with pytest.raises(ValueError, match="C5"):
        apply_batch(db, [change(b, grape_shares={"merlot": 70, "syrah": 30})])
    # An unrelated change does not force a merge or a repair of this family.
    assert len(apply_batch(db, [change(b, korea_sale_seen=True)])) == 1


def test_snapshot_keeps_the_year_and_its_blend_on_the_right_wine(tmp_path):
    from tools.catalog.intake import check_snapshot

    base = dict(id="a", category="wine", publish_status="published", style_key="red_wine",
                producer_id="maker", vintage_year=None)
    year = dict(base, id="b", wine_item_id="a", vintage_year=2019, publish_status="vintage",
                grape_variety_keys=["merlot", "syrah"], grape_shares={}, updated_at="v1")
    guard = dict(category="wine", publish_status="vintage", wine_item_id="a", vintage_year=2019, version_item="v1")
    edit = dict(id="b", guard=guard, before={"grape_shares": {}}, after={"grape_shares": {"merlot": 75}})
    snapshot = tmp_path / "before.jsonl"

    def verify(*other, change=edit):
        snapshot.write_text("\n".join(map(json.dumps, [year, *other])))
        return check_snapshot(snapshot, [change])

    assert verify(base) == 1
    for bad in (dict(base, producer_id="other"), dict(base, style_key="white_wine"),
                dict(base, vintage_year=2020), dict(base, publish_status="staging")):
        with pytest.raises(ValueError, match="C5"):
            verify(bad)
    with pytest.raises(ValueError, match="duplicate vintage"):
        verify(base, dict(year, id="c"))
    with pytest.raises(ValueError, match="incomplete vintage"):
        verify()
    with pytest.raises(ValueError, match="incomplete vintage"):
        verify({k: v for k, v in base.items() if k != "producer_id"})
    with pytest.raises(ValueError, match="missing vintage identity"):
        verify(base, change=dict(edit, guard={k: v for k, v in guard.items() if k != "wine_item_id"}))


def test_db_guard_matches_the_catalog_dictionary_and_fields():
    folder = Path(__file__).resolve().parents[3] / "supabase/migrations"
    sql = (folder / "20270308190000_catalog_fact_integrity.sql").read_text()
    latest = next(text for p in sorted(folder.glob("*.sql"), reverse=True)
                  if "function public.soolgyul_grape_key(raw_key text)" in (text := p.read_text()))
    assert grape_registry_sql() in latest
    assert f"cardinality(grapes) > {MAX_KEYS} " in sql
    migration = (folder / "20270308200000_display_level_estimates.sql").read_text()
    assert f"foreach axis in array array{list(LEVELS)} loop" in migration
    assert f"coalesce(new.abv_percent,new.abv_max_percent) > {ABV_MAX} " in sql
    review = (folder / "20270308181000_catalog_abv_ranges.sql").read_text()
    terms = review.split("fit_review_fields <@ array[")[1].split("]::text[]")[0]
    assert {value.strip().strip("'") for value in terms.split(",")} == HOLD_FIELDS


def test_separate_estimates_preview_commit_and_collection(tmp_path, rules):
    from tools.catalog.sensory.level_source_grades import DISPLAY, display_estimates, grade_sources, separate_estimates
    from tools.catalog.intake import separate_local_estimates

    old = bottle() | {"body": 3, "sweetness": 5, "acidity": 3,
                      "level_sources": {"body": 4, "sweetness": 4, "acidity": 1}, "aroma_tags": ["cherry"]}
    only = bottle("b") | {"level_sources": {"body": 4}}
    db = catalog(tmp_path, old, only)

    def stored():
        with sqlite3.connect(db) as conn:
            return [json.loads(s) for s, in conn.execute("select current from products order by id")]

    assert main(["--db", str(db), "--separate-estimates"]) == 0
    assert stored() == [old, only] and not (tmp_path / "backups").exists()
    mixed, blank = list(load_rows(db))
    assert mixed == old | {"body": None, "sweetness": None, "level_sources": {"acidity": 1},
                           DISPLAY: {"body": 3, "sweetness": 5}}
    assert blank["body"] is None and blank[DISPLAY] == {"body": 3}
    assert display_estimates(old) == display_estimates(mixed) == mixed[DISPLAY]
    assert grade_sources({"body": "category_median", "sweetness": 4, "acidity": 1}) == {"acidity": 1}
    assert main(["--db", str(db), "--separate-estimates", "--apply"]) == 0
    assert stored() == [mixed, blank]
    assert not separate_local_estimates(db, apply=True)
    [backup] = (tmp_path / "backups").glob("*.sqlite3")
    with sqlite3.connect(backup) as conn:
        assert json.loads(conn.execute("select current from products where id='a'").fetchone()[0]) == old
    for patch in [dict(body=3, level_sources={"body": 4}), {DISPLAY: {"body": 4}}]:
        with pytest.raises(ValueError):
            prepare_change(mixed, change(mixed, **patch), **rules)
    real = change(mixed, body=3, level_sources={"body": 1})
    replaced = prepare_change(mixed, real, **rules)
    assert prepare_change(old, real, **rules) == replaced
    assert replaced["body"] == 3 and replaced["level_sources"] == {"body": 1, "acidity": 1}
    assert replaced[DISPLAY] == {"sweetness": 5}
    assert separate_estimates(replaced) == replaced


def test_local_split_stops_before_writing_on_ambiguous_origins(tmp_path):
    from tools.catalog.intake import separate_local_estimates
    db = catalog(tmp_path, bottle() | {"level_sources": {"body": 4}},
                 bottle("b") | {"level_sources": {"acidity": 4}})
    with pytest.raises(ValueError, match="b: invalid"):
        separate_local_estimates(db, apply=True)
    assert not (tmp_path / "backups").exists()
    with sqlite3.connect(db) as conn:
        assert json.loads(conn.execute("select current from products where id='a'").fetchone()[0])["body"] == 3


def test_source_terms_keep_their_key_and_own_phase_without_overwriting_input(rules):
    row = bottle()
    proposal = change(row, aroma_tags=["black_pepper", "pepper", "vanilla"], finish_tags=["cognac"])
    result = prepare_change(row, proposal, **rules)
    assert result["aroma_tags"] == ["black_pepper", "pepper", "vanilla"]
    assert result["finish_tags"] == ["cognac"]
    assert proposal["after"]["aroma_tags"][0] == "black_pepper"
    assert proposal["after"]["finish_tags"] == ["cognac"]
    for invalid in ({"aroma_tags": ["cognac"]}, {"palate_tags": ["alcohol_aroma"]},
                    {"aroma_tags": ["clean_finish"]}, {"other_names": False}):
        with pytest.raises(ValueError):
            prepare_change(row, change(row, **invalid), **rules)


def test_optional_or_suspect_facts_do_not_block_independent_edits(rules):
    from tools.catalog.field_rules.check import check
    row = bottle(style_key="red_wine")
    patch = change(row, carbonation=2, level_sources={"carbonation": 1})
    bubbly = prepare_change(row, patch, **rules)
    assert check([bubbly], rules["vocab"]).count("S3") == 1
    assert prepare_change(bubbly, change(bubbly, ingredient_keys=["grape"]), **rules)["carbonation"] == 2
    with pytest.raises(ValueError):
        prepare_change(row, change(row, region_key="gb_islay"), **rules)
    with pytest.raises(ValueError):
        prepare_change(row, change(row, production_process_keys=["wooden_cask"],
                                   making_amounts={"wooden_cask": {}}), **rules)


def test_new_estimates_and_partial_price_promotions_are_refused(rules):
    fields = dict(suggested_price_won=15000, suggested_price_year=2026, suggested_price_estimated=True)
    row = bottle(**fields)
    assert prepare_change(row, change(row, korea_sale_seen=True), **rules)["item"]["suggested_price_estimated"]
    for case, patch in ((bottle(), fields), (row, {"suggested_price_estimated": False}),
                        (row, {"suggested_price_won": 17000})):
        with pytest.raises(ValueError):
            prepare_change(case, change(case, **patch), **rules)
    actual = fields | {"suggested_price_estimated": False}
    assert not prepare_change(row, change(row, **actual), **rules)["item"]["suggested_price_estimated"]


def test_sql_snapshot_checks_original_versions_dependencies_and_exact_payload(tmp_path):
    snapshot, batch = tmp_path / "dev_before.jsonl", tmp_path / "changes.jsonl"
    source = dict(id="a", category="wine", publish_status="published", abv_percent="13.50",
                  updated_at="v1", updated_profile="p1", has_profile=True, aroma_tags=[],
                  production_process_keys=[], ingredient_keys=["grape"], style_key="red_wine", making_amounts={})
    guard = dict(category="wine", publish_status="published", abv_percent=13.5, version_item="v1", version_profile="p1")
    proposal = dict(id="a", guard=guard, before=dict(aroma_tags=[]), after=dict(aroma_tags=["pepper"]))

    def verify(rows, changes):
        snapshot.write_text("\n".join(map(json.dumps, rows)))
        batch.write_text("\n".join(map(json.dumps, changes)))
        return main([str(batch), "--snapshot", str(snapshot)])

    assert verify([source], [proposal]) == 0
    assert verify([source], [proposal | dict(after=dict(aroma_tags=["black_pepper"]))]) == 0
    assert json.loads(snapshot.read_text()) == source
    with pytest.raises(SystemExit):
        main([str(batch), "--snapshot", str(snapshot), "--apply"])
    for patch in (dict(guard=guard | {"version_profile": "p0"}), dict(guard=guard | {"version_item": "v0"}),
                  dict(guard=guard | {"missing": None}), dict(guard={}), dict(create_profile=True),
                  dict(after=dict(aroma_tags=["unknown_aroma"])), dict(after=dict(aroma_tags=["clean_finish"]))):
        with pytest.raises(ValueError):
            verify([source], [proposal | patch])
    for rows, changes in (([source, source], [proposal]), ([source], [proposal, proposal]),
                          ([], [proposal]), ([source], [])):
        with pytest.raises(ValueError):
            verify(rows, changes)
    process = dict(id="a", guard={k: v for k, v in guard.items() if k != "version_profile"},
                   before=dict(production_process_keys=[]), after=dict(production_process_keys=["wooden_cask"]))
    assert verify([source], [process]) == 0
    with pytest.raises(ValueError, match="incomplete snapshot"):
        verify([{k: v for k, v in source.items() if k != "making_amounts"}], [process])


def test_guard_distinguishes_json_booleans_and_rejects_duplicate_input_fields(tmp_path, rules):
    row = bottle()
    change_set = change(row, body=4, level_sources={"body": 1})
    change_set["before"]["level_sources"] = {"body": True}
    with pytest.raises(ValueError, match="stale"):
        prepare_change(row, change_set, **rules)
    db = catalog(tmp_path, row)
    path = tmp_path / "changes.jsonl"
    path.write_text('{"id":"a","before":{"grape_shares":null},"after":{"grape_shares":{"syrah":70,"syrah":50}}}')
    with pytest.raises(ValueError, match="duplicate JSON field"):
        main([str(path), "--db", str(db)])
    assert list(load_rows(db)) == [row] and not (tmp_path / "backups").exists()


def test_untagged_source_text_never_certifies_a_bottle_reading():
    from tools.catalog.sensory.level_source_grades import grade_sources, grade_of
    assert grade_of("  CATEGORY_MEDIAN:old") == 4
    assert grade_sources({"body": "unknown", "sweetness": "blog", "acidity": 1}) == {"acidity": 1}


def test_snapshot_allows_only_the_automatic_display_cleanup(tmp_path):
    from tools.catalog.intake import check_snapshot
    snapshot = tmp_path / "dev_before.jsonl"
    row = dict(id="a", category="wine", publish_status="published", updated_at="v1",
               updated_profile="p1", has_profile=True, body=None, level_sources={},
               display_level_estimates={"body": 3, "sweetness": 2})
    snapshot.write_text(json.dumps(row))
    guard = dict(category="wine", publish_status="published", version_item="v1", version_profile="p1")
    patch = dict(id="a", guard=guard, before=dict(body=None, level_sources={}),
                 after=dict(body=3, level_sources={"body": 1}))
    assert check_snapshot(snapshot, [patch]) == 1


def test_last_profile_value_cannot_be_removed_on_its_own(rules):
    row = {"item": bottle()["item"], "aroma_tags": ["apple"]}
    with pytest.raises(ValueError, match="empty tasting profile"):
        prepare_change(row, change(row, aroma_tags=[]), **rules)
    with_display = row | {"display_level_estimates": {"body": 3}}
    assert prepare_change(with_display, change(with_display, aroma_tags=[]), **rules)["aroma_tags"] == []


def test_wine_link_is_bound_to_individual_labels():
    from tools.catalog.field_rules.check import wine_identity, vintage_link_problems
    base = dict(id="a", category="wine", publish_status="published", style_key="red_wine",
                name_ko="대표", name_en=None, producer_id="maker", vintage_year=None)
    year = dict(base, id="b", name_ko="빈티지", wine_item_id="a", vintage_year=2019,
                producer_id="estate", publish_status="vintage")
    assert vintage_link_problems(year, base)
    year["wine_vintage_links"] = {"identity_pair": wine_identity(year, base)}
    assert not vintage_link_problems(year, base)
    for key in ("name_ko", "name_en", "producer_id", "id", "style_key", "vintage_year"):
        assert vintage_link_problems(dict(year, **{key: "changed"}), base)
        assert vintage_link_problems(year, dict(base, **{key: "changed"}))


def test_render_normalized_snapshot_sql_is_atomic_and_never_executes(tmp_path):
    snapshot, batch, sql = (tmp_path / k for k in ("in.jsonl", "change.jsonl", "apply.sql"))
    source = dict(id="a", category="wine", publish_status="published", abv_percent="13.50",
                  updated_at="v1", abv_min_percent=None, abv_max_percent=None, abv_needs_review=False)
    guard = dict(category="wine", publish_status="published", version_item="v1")
    patch = dict(id="a", guard=guard, before={k: source[k] for k in ABV_FIELDS}, after=dict(abv_text="14~15%"))
    patch["before"]["abv_percent"] = 13.5
    snapshot.write_text(json.dumps(source))
    from tools.catalog.intake import check_snapshot

    def render():
        return check_snapshot(snapshot, [json.loads(batch.read_text())], sql_path=sql)

    with pytest.raises(SystemExit):
        main([str(batch), "--snapshot", str(snapshot), "--sql", str(sql)])
    assert not sql.exists()
    for bad in (dict(guard=guard | {"version_item": "stale"}), dict(after=dict(abv_text="80~90%"))):
        batch.write_text(json.dumps(patch | bad))
        with pytest.raises(ValueError):
            render()
        assert not sql.exists()
    batch.write_text(json.dumps(patch))
    assert render() == 1
    rendered = sql.read_text()
    assert rendered.startswith("begin;") and rendered.endswith("commit;\n")
    assert "abv_text" not in rendered and '"abv_min_percent":14' in rendered and "for update" in rendered
    with pytest.raises(FileExistsError):
        render()
    from tools.catalog.intake_sql import _literal
    with pytest.raises(ValueError):
        _literal({"text": "$batch$"})


def test_separate_legacy_price_keeps_the_year_but_clears_actual_fields(tmp_path):
    from tools.catalog.intake import separate_local_estimates
    row = bottle(suggested_price_won=45000, suggested_price_year=2026, suggested_price_estimated=True)
    db = catalog(tmp_path, row)
    assert len(separate_local_estimates(db, apply=True)) == 1
    [result] = load_rows(db)
    item = result["item"]
    assert item["legacy_price_estimate"] == {"won": 45000, "year": 2026}
    assert item["suggested_price_won"] is None and item["suggested_price_year"] is None
    assert not item["suggested_price_estimated"]
    assert not separate_local_estimates(db)
