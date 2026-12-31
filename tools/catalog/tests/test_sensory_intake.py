import json
from collections import Counter

import pytest

from tools.catalog import evidence_store, observations, sensory_reuse
from tools.catalog.manage import (
    alias_queue, aliases, changes, develop, review, sensory_archive, store, terms, work,
)
from tools.catalog.manage.__main__ import show
from tools.catalog.normalization import labels
from tools.catalog.sensory import expressions as sense
from tools.catalog.tests import test_managed_catalog as catalog
from tools.catalog.tests.test_aliases import decide
from tools.catalog.tests.test_catalog_scope import archive
from tools.catalog.tests.test_scoped_intake import release_details

catalog_path = catalog.path
ID = catalog.ID


@pytest.mark.parametrize("word,role,subject", [
    ("긴 여운", "axis", "finish_length"), ("긴여운", "axis", "finish_length"),
    ("short finish", "axis", "finish_length"), ("풍부한 바디", "axis", "body"),
    ("full-bodied", "axis", "body"), ("강한 산미", "axis", "acidity"),
    ("균형 잡힌 산미", "axis", "acidity"), ("은은한 단맛", "axis", "sweetness"),
    ("풍부한 감칠맛", "axis", "umami"), ("강한 피트", "axis", "peat"),
    ("약한 탄산감", "axis", "carbonation"), ("부드러운 타닌", "texture", "tannin"),
    ("벨벳 같은 탄닌", "texture", "tannin"), ("Silky tannins", "texture", "tannin"),
    ("아로마가 느껴진다.", "unspecified", None), ("우아함", "overall_character", None),
])
def test_qualitative_subject_is_not_a_score_or_tag(word, role, subject):
    assert sense.note(word) == (role, subject)
    assert not set(sense.meaning(word)) - {"role", "subject"}


def test_exact_only_and_finish_scoping(catalog_path):
    for word in ("긴 여운이 없다", "레몬보다 긴 여운", "짧지 않은 피니시", "피트", "부드러움", "산미와 레몬"):
        assert not sense.note(word)
    assert labels.sensory("finish_tags", "복합적인 여운") == "complex_finish"
    assert labels.sensory("finish_tags", "Clean finish") == "clean_finish"
    assert labels.sensory("aroma_tags", "깔끔한 마무리") == "깔끔한 마무리"
    with store.connect(catalog_path, write=True) as db:
        match = aliases.decide(db, "wine", "finish_tags", "드라이한 마무리")
        assert match["status"] == "conflict" and set(match["candidates"]) == {"dry_finish", "dry_character"}
        with pytest.raises(ValueError, match="qualitative"):
            decide(db, "palate_tags", "부드러운 타닌", "smooth_texture")


def test_observation_survives_partial_approval_and_recheck(catalog_path, tmp_path):
    with store.connect(catalog_path, write=True) as db:
        field = "finish_tags"
        words = ["레몬", "긴 여운", "빌베리", "새로운 과일 향"]
        origin = [dict(section="finish", expression=w) for w in words]
        fid = catalog.observe(db, field, ["lemon"], observations=origin)
        plan = changes.preview(db, [fid])
        assert plan["patch"] == {field: ["lemon"]}
        assert {n["expression"]: n["status"] for n in plan["sensory_notes"]} == {
            "긴 여운": "note", "빌베리": "reference_only", "새로운 과일 향": "missing",
        }
        assert store.flat(store.product(db, ID)) == catalog.sample()
        result = catalog.accept(db, fid)
        assert result["status"] == "pending_dev" and result["pending_findings"] == [fid]
        assert store.flat(store.product(db, ID)) == catalog.sample() | plan["patch"]
        assert json.loads(db.execute("select patch from delivery").fetchone()[0]) == plan["patch"]
        sql = develop.render(db, result["batch"])
        assert "lemon" in sql and not any(w in sql for w in words)
        reading, status = db.execute("select reading,status from finding").fetchone()
        assert status == "review" and json.loads(reading)["observations"] == origin
        assert show(db, ID)["work"][field] == "check_evidence"
        queue = [json.loads(d) for d, in db.execute("select detail from term_review")]
        assert {row["key"] for row in queue if row["domain"] == "expression"} == set(words[2:])
        out = tmp_path / "aliases.jsonl"
        alias_queue.scan(db, out)
        assert "긴 여운" not in out.read_text() and "빌베리" in out.read_text()
        assert changes.decide(db, [fid], owner="a", reason="test")["status"] == "blocked"


def test_value_only_qualitative_note_stays_local_without_blank_or_estimated_writes(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        words = ["풍부한 바디", "부드러운 타닌", "아로마가 느껴진다", "우아함"]
        fid = catalog.observe(db, "palate_tags", words)
        plan = changes.preview(db, [fid])
        assert plan["patch"] == {} and len(plan["sensory_notes"]) == 4
        assert catalog.accept(db, fid)["status"] == "unchanged"
        assert not db.execute("select 1 from delivery").fetchone()
        assert store.flat(store.product(db, ID)) == catalog.sample()
        records = show(db, ID)["sensory_expressions"]
        assert {r["expression"] for r in records} == set(words)
        assert {r["role"] for r in records} == {"axis", "texture", "unspecified", "overall_character"}
        assert all(r["records"] and r["field"] == "palate_tags" for r in records)


def test_unavailable_detail_not_folded_or_dropped_and_stale_approval_fails(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        fid = catalog.observe(db, "aroma_tags", ["레몬", "레몬 껍질", "아로마가 느껴진다"])
        plan = changes.preview(db, [fid])
        assert plan["patch"] == {"aroma_tags": ["lemon"]}
        assert any(r.get("key") == "lemon_peel" and r["status"] == "missing_service"
                   for r in plan["sensory_notes"])
        release_details(db)
        with pytest.raises(ValueError, match="preview changed"):
            changes.decide(db, [fid], expected=plan["batch"], owner="a", reason="test")
        assert changes.preview(db, [fid])["patch"]["aroma_tags"] == ["lemon", "lemon_peel"]
        assert not db.execute("select 1 from delivery").fetchone()


def test_split_cannot_relabel_omit_or_fabricate_observations(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        for idx, values in enumerate([["레몬"], ["레몬 껍질", "사과"], ["레몬 껍질", "새 표현"]]):
            original = [dict(section="finish_tags", expression=w) for w in ["레몬 껍질", "긴 여운"]]
            fid = catalog.observe(db, "finish_tags", values, observations=original, job=f"bad-{idx}")
            with pytest.raises(ValueError, match="differ"):
                changes.preview(db, [fid])
            changes.reject(db, fid, "mismatch", "tester")
        assert not db.execute("select 1 from delivery").fetchone()


def test_ineligible_nested_sources_never_contribute_to_tags_or_reuse():
    sample = [ID, "wine", "published", None, None]
    obs = dict(section="palate", expression="레몬")
    for override in (dict(id="other"), dict(item_id="other"), dict(inferred=True), dict(withdrawn=True),
                     dict(market="other"), dict(estimated=True), dict(field="finish_tags"), dict(risks=["scope"])):
        row = dict(id=ID, result="confirmed", observations=[obs | override])
        with pytest.raises(ValueError):
            observations.sensory_expressions(row, "palate_tags")
        assert not sensory_reuse.observations(sample, sample, row, "palate_tags")
    assert not list(sensory_archive.mentions(dict(id=ID, field="palate_tags", observations=[obs | dict(id="other")])))


def test_review_stage_cannot_replace_an_original_value_only_description():
    field = "aroma_tags"
    source = dict(answers={field: dict(value=["레몬 껍질"])}, evidence=[dict(url="https://example.org/a")])
    result = dict(field=field, result="confirmed", stage="sol", value=["레몬"],
                  observations=[dict(section="aroma", expression="레몬")])
    reviewed = work.scoped_result(dict(fields=[field]), source, result)
    assert observations.sensory_expressions(reviewed, field) == ["레몬 껍질"]
    with pytest.raises(ValueError, match="differ"):
        changes.extract(reviewed, catalog.sample())


def test_sections_replay_only_exact_counts_and_keep_previous_review(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        old = dict(expression="긴 여운", candidate_keys=[])
        legacy = dict(id=ID, observations=[old])
        for phase in ("palate", "finish"):
            review.log(db, None, "term_sensory", legacy)
            archive(db, f"date_sensory_job/out_{phase}.jsonl", dict(id=ID, **old, section=phase))
        terms.refresh(db)
        basis, detail = db.execute("select basis,detail from term_review where json_extract(detail,'$.key')='긴 여운'").fetchone()
        data = json.loads(detail)
        assert data["tag_counts"] == {"palate_tags": 1, "finish_tags": 1}
        assert data["role"] == "axis" and data["tag_candidate"] is False
        terms.decide(db, basis, "held", "test", "keep the raw cue", "recheck")
        archive(db, "date_sensory_job/out_extra.jsonl", dict(id=ID, **old, section="aroma"))
        before = db.total_changes
        assert list(terms.sensory_events(db)) == [legacy, legacy]
        assert db.total_changes == before
        terms.refresh(db)
        route, detail = db.execute("select route,detail from term_review where basis=?", (basis,)).fetchone()
        assert route == "held" and "tag_counts" not in json.loads(detail)


def test_seed_preserves_explicit_sections_and_survey_original_only(catalog_path, tmp_path):
    folder = tmp_path / "date_sensory_test"
    folder.mkdir()
    original = dict(id=ID, observations=[dict(section="finish", expression="레몬"), dict(
        section="aroma", expression="우아함", withdrawn=True)])
    (folder / "out_1.jsonl").write_text(json.dumps(original) + "\n")
    with store.connect(catalog_path, write=True) as db:
        terms.seed(db, tmp_path)
        assert list(terms.sensory_events(db)) == [
            dict(id=ID, observations=[dict(section="finish_tags", expression="레몬")])]
        for kind, data in (("reading", dict(answer=original)), ("decision", dict(expression="사과", section="finish"))):
            evidence_store.record(db, "test", kind, dict(id=ID), "finish_tags", kind, data)
        assert Counter(row["expression"] for row in show(db, ID)["sensory_expressions"]) == {"레몬": 1}


def test_unplaced_mention_is_preserved_without_borrowing_the_section(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        original = [dict(section="aroma", expression="레몬"), dict(section=None, expression="사과")]
        fid = catalog.observe(db, "aroma_tags", ["레몬", "사과"], observations=original)
        plan = changes.preview(db, [fid])
        assert plan["patch"] == {"aroma_tags": ["lemon"]}
        assert plan["pending_findings"] == [fid]
        assert [(n["expression"], n["status"]) for n in plan["sensory_notes"]] == [("사과", "missing_section")]
        assert list(alias_queue.tokens("aroma_tags", dict(value=["레몬", "사과"], observations=original))) == ["레몬"]


def test_vintage_qualifiers_are_compared_before_using_a_nested_observation():
    obs = dict(section="aroma", expression="레몬", vintage_year=2023, parent_id="parent")
    row = dict(id=ID, result="confirmed", observations=[obs])
    item = dict(id=ID, vintage_year=2023, wine_item_id="parent")
    assert observations.sensory_expressions(row, "aroma_tags", item) == ["레몬"]
    for other in (dict(item, vintage_year=2024), dict(item, wine_item_id="other"), dict(id=ID)):
        with pytest.raises(ValueError):
            observations.sensory_expressions(row, "aroma_tags", other)


def test_batch_does_not_extract_a_positive_tag_from_a_negated_or_conditional_list():
    for word in ("레몬, 사과 향이 없다", "not lemon, apple", "레몬, 가수 후 사과"):
        field = "aroma_tags"
        answer = dict(value=word, risks=[])
        source = dict(answers={field: answer}, evidence=[dict(url="https://example.org/a")])
        result = dict(field=field, result="confirmed", value=word)
        row = work.scoped_result(dict(fields=[field]), source, result)
        assert "scope" in row["risks"] and row["value"] == word
        with pytest.raises(ValueError):
            changes.extract(row, catalog.sample())


def test_split_keeps_explicit_holds_and_unrelated_measurements(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        decide(db, "finish_tags", "긴 여운", mode="hold")
        pending = catalog.observe(db, "finish_tags", ["레몬", "긴 여운"])
        measured = catalog.observe(db, "abv_percent", "12.5%")
        plan = changes.preview(db, [pending, measured])
        assert plan["patch"]["finish_tags"] == ["lemon"] and plan["patch"]["abv_percent"] == 12.5
        assert plan["sensory_notes"][0]["status"] == "hold"
        assert catalog.accept(db, pending, measured)["pending_findings"] == [pending]
        assert dict(db.execute("select id,status from finding")) == {pending: "review", measured: "applied"}


def test_a_known_impression_keeps_its_dictionary_key_without_becoming_an_aroma(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        fid = catalog.observe(
            db, "aroma_tags", ["레몬", "balanced_character"],
            observations=[dict(section="aroma", expression=w) for w in ["레몬", "균형감"]],
        )
        plan = changes.preview(db, [fid])
        assert plan["patch"] == {"aroma_tags": ["lemon"]}
        note, = plan["sensory_notes"]
        assert (note["role"], note["key"], note["expression"]) == ("overall_character", "balanced_character", "균형감")
        assert plan["pending_findings"] == []


def test_stored_impression_does_not_block_readback_or_allow_new_aroma():
    from tools.catalog.field_rules import check
    from tools.catalog.manage import normalize

    row = dict(catalog.sample(), aroma_tags=["balanced_character", "lemon"])
    patch = normalize.stored_patch(row, check.Vocab.load(), normalize.replacements())
    assert "aroma_tags" not in patch
    assert normalize.loss_reasons(row, dict(row, aroma_tags=["lemon"])) == ["component_count_changed"]
    with pytest.raises(ValueError, match="impression"):
        observations.reading(dict(field="aroma_tags", value=row["aroma_tags"]), "aroma_tags", item=row)


def test_direct_patch_checks_only_new_impressions_and_audits_existing_ones(catalog_path):
    from tools.catalog import intake
    from tools.catalog.field_rules import check
    from tools.catalog.manage import quality

    with store.connect(catalog_path, write=True) as db:
        previous = store.product(db, ID)
        tag = "balanced_character"
        patch = dict(id=ID, before={"aroma_tags": previous["aroma_tags"]},
                     after={"aroma_tags": [tag, "lemon"]})
        opts = dict(vocab=check.Vocab.load(), rules=intake.replacements())
        with pytest.raises(ValueError, match="impression"):
            intake.prepare_change(previous, patch, **opts)
        db.execute("update tasting set aroma_tags=? where id=?", (json.dumps([tag]), ID))
        previous = store.product(db, ID)
        patch["before"]["aroma_tags"] = [tag]
        assert intake.prepare_change(previous, patch, **opts)["aroma_tags"] == [tag, "lemon"]
        assert quality.scan(db)["affected"]["향과 구분할 기존 표현"] == 1
        assert store.product(db, ID) == previous


def test_scope_and_document_refer_to_same_record_and_statement(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        db.execute("update tasting set aroma_tags=? where id=?", (json.dumps(["lemon"]), ID))
        evidence_store.record(db, "old", "1", dict(id=ID, scope="published"), "aroma_tags",
                              "observation", dict(result="confirmed", observations=[
                                  dict(section="aroma", expression="레몬"),
                                  dict(section="aroma", expression="사과", vintage_year=2018)]))
        rows = {r["expression"]: r for r in show(db, ID)["sensory_expressions"]}
        assert rows["레몬"]["already_in_section"]
        assert rows["레몬"]["same_scope_records"] and not rows["레몬"]["same_scope_with_document"]
        assert not rows["사과"]["already_in_section"] and not rows["사과"]["same_scope_records"]


def test_edition_hold_keeps_reading_but_not_as_a_new_sensory_clue(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        task = dict(id=ID, scope="published", fields=["aroma_tags"])
        source = dict(id=ID, evidence=[], identity_review=True,
                      answers={"aroma_tags": {"value": "레몬 껍질", "risks": []}})
        evidence_store.research(db, "old", {1: task}, {1: source})
        stored = json.loads(db.execute("select payload from record where kind='reading'").fetchone()[0])
        assert stored["identity_review"] and stored["answer"]["value"] == "레몬 껍질"
        output = show(db, ID)
        assert not output["sensory_clues"] and not output["sensory_expressions"]


def test_final_review_retires_only_the_original_positions_across_reads_and_reindex(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        old = [
            dict(fact="원료"),
            dict(section=None, expression="미지정"),
            dict(section="finish", expression="레몬 껍질"),
            dict(section="aroma", expression="사과"),
            dict(section="palate", expression="긴 여운"),
            dict(section="aroma", expression="바닐라"),
        ]
        job, field = "check", "rice_varieties"
        source = archive(db, "check/raw.jsonl", dict(id=ID, observations=old))
        evidence_store.record(db, job, "raw.jsonl:1/1", dict(id=ID, scope="published"), field,
                              "extraction", dict(result="confirmed", observations=old))
        rid, original = db.execute("select id,payload from record where kind='extraction'").fetchone()
        evidence_store.record(db, job, "checked.jsonl:1/1", dict(id=ID, scope="unscoped"), field,
                              "extraction", dict(result="deferred", observations=[
                                  dict(expression="레몬 껍질", section="palate")]))
        # Even a pointer created before the review must not bring back the old section.
        evidence_store.record(db, "sensory_archive", f"{source}/1", dict(id=ID), "finish_tags",
                              "archived_expression", dict(old[2], archive=source, position=1))
        decisions = dict(group="sources", source_record=rid, source_index=1, exclude_sense_positions=[3],
                         phase_review=[
                             dict(position=2, action="section", previous_section="finish", section="palate"),
                             dict(position=4, action="context_only", previous_section="palate", section=None),
                             dict(position=-5, action="context_only", previous_section="aroma"),
                             dict(position=5, action="keep", previous_section="aroma"),
                         ])
        report = dict(id=ID, field=field, job=job, position=1, initial_archive=source,
                      expression_review=[decisions])
        review.log(db, ID, "collection_final", dict(report, position=2))
        assert len(show(db, ID)["sensory_expressions"]) == 5
        review.log(db, ID, "collection_final", report)
        changes_before = db.total_changes
        output = show(db, ID)
        current = {(e["expression"], e["field"]): e for e in output["sensory_expressions"]}
        assert set(current) == {("바닐라", "aroma_tags"), ("레몬 껍질", "palate_tags")}
        assert current["바닐라", "aroma_tags"]["same_scope_records"] == [rid]
        assert not current["레몬 껍질", "palate_tags"]["same_scope_records"]
        assert not any(h["field"] == "finish_tags" for h in output["sensory_clues"])
        assert sensory_archive.index(db)["changes"] == 0
        assert db.total_changes == changes_before
        assert db.execute("select payload from record where id=?", (rid,)).fetchone()[0] == original
        # The same phrase in a separate, independent source is still available.
        archive(db, "independent/other.jsonl", dict(id=ID, observations=[old[3]]))
        assert sensory_archive.index(db)["changes"] == 1


def test_source_rejection_keeps_independent_wording_and_blocks_stale_tag_approval(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        observation = dict(section="aroma", expression="레몬")
        source = archive(db, "check/raw.jsonl", dict(id=ID, observations=[observation]))
        fid = catalog.observe(db, "aroma_tags", ["레몬"], job="check", origin="raw.jsonl:1/1",
                              observations=[observation], result="confirmed")
        rid = db.execute("select id from record where kind='extraction'").fetchone()[0]
        changes.preview(db, [fid])
        evidence_store.record(db, "check", "checked.jsonl:1/1", dict(id=ID, scope="unscoped"),
                              "aroma_tags", "extraction", dict(result="deferred", observations=[observation]))
        review.log(db, ID, "collection_final", dict(
            id=ID, job="check", field="aroma_tags", initial_archive=source, position=1,
            excluded_source_record=rid,
            expression_review=[dict(group="sources", source_record=rid, source_index=1)]))
        entry, = show(db, ID)["sensory_expressions"]
        assert rid not in entry["records"] and not entry["same_scope_records"]
        with pytest.raises(ValueError, match="fresh observation"):
            changes.preview(db, [fid])
        with pytest.raises(ValueError, match="fresh observation"):
            changes.consider(db, rid)


def test_comparison_sources_do_not_count_as_an_independent_bottle_or_as_a_new_clue(catalog_path):
    with store.connect(catalog_path, write=True) as db:
        common = dict(expression="사과", section="aroma")
        separate = dict(expression="오렌지", section="aroma")
        direct = dict(expression="배", section="palate")
        observed = dict(sources=[dict(senses=[common, direct]), dict(senses=[common], comparison=True)],
                        unscoped=[dict(senses=[separate])])
        raw = dict(id=ID, observed=observed)
        assert list(sensory_archive.mentions(raw)) == [(ID, "aroma_tags", "사과"), (ID, "palate_tags", "배")]
        assert not list(sensory_archive.mentions(dict(id=ID, comparison_only=True, observations=[separate])))
        src = archive(db, "study/raw.jsonl", raw)
        for i, obs in enumerate(([common, direct], [common]), 1):
            evidence_store.record(db, "study", f"raw.jsonl:1/{i}", dict(id=ID, scope="unscoped"),
                                  "rice_varieties", "extraction", dict(result="deferred", observations=obs))
        a, b = [row[0] for row in db.execute("select id from record where kind='extraction' order by id")]
        verified = archive(db, "study/checked.jsonl", dict(
            id=ID, case=1, source_reference=dict(archive=src), wording=[
                dict(group="sources", source_index=1, source_record=a, comparison_only=False),
                dict(group="sources", source_index=2, source_record=b, comparison_only=True)]))
        review.log(db, ID, "collection_final", dict(id=ID, job="study", field="rice_varieties",
                   initial_archive=src, position=1, archive=verified, expression_review=[]))
        assert {x["expression"]: x["records"] for x in show(db, ID)["sensory_expressions"]} == {
            "사과": [a], "배": [a]}
        assert sensory_archive.index(db)["changes"] == 0
