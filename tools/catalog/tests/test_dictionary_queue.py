import pytest

from tools.catalog.field_rules import dictionary_queue as queue
from tools.catalog.field_rules.triage import write_rows


def by_key(rows, key):
    (row,) = [r for r in rows if r["key"] == key]
    return row


def test_reference_only_methods_need_scope_review_instead_of_a_new_term(tmp_path):
    rows = queue.build({"a": {"category": "wine", "production_process_keys":
                        ["extended_maturation", "appassimento"]}}, tmp_path)
    for key in ("extended_maturation", "appassimento"):
        row = by_key(rows, key)
        assert "scope_mismatch" in row["issues"]
        assert "missing_term" not in row["issues"]
        assert row["item_ids"] == ["a"]


def test_unknown_share_key_is_reviewed_without_amending_the_grape_list(tmp_path):
    items = {"a": {"category": "wine", "grape_variety_keys": ["syrah"],
                   "grape_shares": {"shiraz": 90, "new_grape": 10}}}
    rows = queue.build(items, tmp_path)
    assert by_key(rows, "new_grape")["item_ids"] == ["a"]
    assert by_key(rows, "new_grape")["issues"] == ["missing_term"]
    assert all(r["key"] != "shiraz" for r in rows)
    assert items["a"]["grape_variety_keys"] == ["syrah"]


def test_grape_names_and_indirect_hints_stay_review_candidates_only(tmp_path):
    keys = ["fiano_minutolo", "chablis", "no_such_grape"]
    items = {"a": {"category": "wine", "grape_variety_keys": list(keys)}}
    rows = queue.build(items, tmp_path)
    direct = by_key(rows, "fiano_minutolo")
    assert direct["candidate_keys"] == ["minutolo"]
    assert "name" in direct["candidate_sources"]["minutolo"]
    place = by_key(rows, "chablis")
    assert place["candidate_sources"]["chardonnay"] == ["on_labels"]
    assert "candidate_keys" not in by_key(rows, "no_such_grape")
    assert all(by_key(rows, key)["issues"] == ["missing_term"] for key in keys)
    assert items["a"]["grape_variety_keys"] == keys


def test_terms_are_drink_specific_and_count_bottles_not_vintages(tmp_path):
    items = {
        "a": {"category": "wine", "grape_variety_keys": ["viura", "new_term"]},
        "b": {"category": "wine", "wine_item_id": "a", "grape_variety_keys": ["New_Term"]},
        "c": {"category": "whisky", "production_process_keys": ["ex_bourbon_cask", "new_cask"]},
        "d": {"category": "sake", "ingredient_keys": ["new_term"], "style_key": "red_wine"},
        "e": {"category": "korean_traditional", "ingredient_keys": ["new_term"], "region_key": "new_region"},
    }
    job = tmp_path / "batch_making_evidence"
    job.mkdir()
    write_rows(job / "inputs.jsonl", [{"id": "d", "field": "rice_varieties", "value": ["rice_unmapped"]}])
    rows = queue.build(items, tmp_path)
    missing = {(r["category"], r["domain"], r["key"]): r for r in rows if "missing_term" in r["issues"]}
    assert set(missing) == {
        ("wine", "grape", "new_term"), ("whisky", "process", "new_cask"),
        ("sake", "ingredient", "rice_unmapped"), ("sake", "ingredient", "new_term"),
        ("korean_traditional", "ingredient", "new_term"), ("korean_traditional", "region", "new_region"),
    }
    grape = missing["wine", "grape", "new_term"]
    assert grape["item_ids"] == ["a", "b"] and grape["product_count"] == 1
    assert by_key(rows, "red_wine")["issues"] == ["scope_mismatch"]
    assert all(r["domain"] in queue.SHARED | queue.BY_DRINK for r in rows)


def test_shared_tag_coverage_keeps_counts_and_separates_use_from_collection(tmp_path, monkeypatch):
    monkeypatch.setattr(queue, "fit_links", lambda _, tags: {"unused": set(tags) - {"lemon", "cherry"}, "styles": []})
    items = {
        "a": {"id": "a", "category": "wine", "aroma_tags": ["lemon", "fruit", "wine_note"],
              "finish_tags": ["fruit", "rich_character", "concentrated_texture"]},
        "b": {"id": "b", "category": "whisky", "palate_tags": ["cherry", "wine_note", "new_aroma"]},
    }
    rows = queue.build(items, tmp_path)
    fruit = by_key(rows, "fruit")
    assert fruit["route"] == "held" and fruit["pending"]["reason"] and fruit["not_compared"]
    assert fruit["tag_counts"] == {"aroma_tags": 1, "finish_tags": 1} and fruit["product_count"] == 1
    note = by_key(rows, "wine_note")
    assert note["route"] == "fit" and note["category"] == "shared" and note["item_ids"] == ["a", "b"]
    for key in ("rich_character", "concentrated_texture"):
        assert by_key(rows, key)["route"] == "excluded"
    assert by_key(rows, "new_aroma")["issues"] == ["missing_term"]
    assert not any(r["key"] in ("lemon", "cherry") for r in rows)


def test_aroma_relations_are_reviewed_once_without_hiding_existing_coverage(tmp_path, monkeypatch):
    checks = {"cherry": ["two effects"], "muscat": ["uncertain parent"]}
    monkeypatch.setattr(queue, "fit_links", lambda *_: {"unused": [], "styles": [], "aroma_checks": checks})
    items = {
        "a": {"id": "a", "category": "wine", "aroma_tags": ["cherry"]},
        "v": {"id": "v", "category": "wine", "wine_item_id": "a", "finish_tags": ["cherry"]},
    }
    rows = queue.build(items, tmp_path)
    cherry = by_key(rows, "cherry")
    assert cherry["route"] == "fit" and cherry["issues"] == ["fit_mapping"]
    assert cherry["product_count"] == 1 and not cherry["not_compared"]
    assert cherry["reports"]["aroma_mapping/cherry"]["reason"] == "two effects"
    assert by_key(rows, "muscat")["product_count"] == 0
    job = tmp_path / "check_dictionary_evidence"
    job.mkdir()
    write_rows(job / "out_1.jsonl", [{
        "category": "shared", "domain": "sense", "key": "cherry", "basis": cherry["basis"],
        "reason": "원문 확인", "result": "confirmed",
    }])
    items["b"] = {"id": "b", "category": "whisky", "aroma_tags": ["cherry"]}
    assert by_key(queue.build(items, tmp_path), "cherry")["route"] == "previous"
    checks["cherry"].append("different projection")
    assert by_key(queue.build(items, tmp_path), "cherry")["route"] == "fit"


def test_prior_sensory_batches_do_not_multiply_mentions_or_approve_mappings(tmp_path):
    items = {"a": {"category": "sake"}, "b": {"category": "whisky"}}
    for name in ("coverage", "all"):
        job = tmp_path / f"batch_sensory_{name}"
        job.mkdir()
        write_rows(job / "out_1.jsonl", [
            {"id": "a", "expression": "  새 향  ", "candidate_keys": []},
            {"id": "b", "observations": [{"expression": "새 향", "tag": None}]},
            {"id": "b", "expression": "통", "candidate_keys": ["oak", "wood"]},
            {"id": "b", "expression": "레몬", "candidate_keys": ["lemon"]},
        ])
    rows = queue.build(items, tmp_path)
    new = by_key(rows, "새 향")
    assert new["product_count"] == 2 and new["issues"] == ["unmatched_expression"]
    assert "tag_counts" not in new
    assert by_key(rows, "통")["candidate_keys"] == ["oak", "wood"]
    assert not any(r["key"] == "레몬" for r in rows)


def test_priorities_and_reviews_follow_meaning_and_evidence_not_frequency(tmp_path):
    items = {"a": {"category": "sake", "ingredient_keys": ["new_rice"]}}
    job = tmp_path / "batch_dictionary_evidence"
    job.mkdir()
    path = job / "inputs.jsonl"
    ref = {"category": "sake", "domain": "ingredient", "key": "new_rice"}
    lead = dict(ref, issue="conflict", evidence_id="one", reason="용도 불일치", item_ids=["a"])
    add = dict(ref, issue="supplement", evidence_id="two", reason="쌀 품종별 용도")
    write_rows(path, [lead, lead])
    first = queue.build(items, tmp_path)[0]
    assert first["route"] == "conflict" and first["item_ids"] == ["a"]
    assert first["issues"] == ["conflict", "missing_term"]
    decision = dict(ref, basis=first["basis"], result="deferred", reason="원문 확인 중", next_evidence="용도별 원문")
    write_rows(job / "out_1.jsonl", [decision])
    items["b"] = dict(items["a"])
    held = by_key(queue.build(items, tmp_path), "new_rice")
    assert held["route"] == "held" and held["product_count"] == 2
    write_rows(path, [add, lead])
    reopened = queue.build(items, tmp_path)[0]
    assert reopened["route"] == "conflict" and reopened["basis"] != held["basis"]
    done = dict(ref, basis=reopened["basis"], result="confirmed", reason="검수 완료")
    write_rows(job / "out_2.jsonl", [done])
    assert by_key(queue.build(items, tmp_path), "new_rice")["route"] == "previous"
    write_rows(job / "out_3.jsonl", [dict(done, result="not_applicable")])
    with pytest.raises(ValueError, match="conflicting dictionary review"):
        queue.build(items, tmp_path)


def test_no_evidence_index_means_check_existing_data_first(tmp_path, monkeypatch):
    tree = queue.project.load()
    tree["drinks"]["wine"]["grapes"].append({"key": "unverified", "taste": {"body": "high"}})
    monkeypatch.setattr(queue.project, "load", lambda: tree)
    row = by_key(queue.build({}, tmp_path), "unverified")
    assert row["issues"] == ["no_evidence_entry"] and row["route"] == "internal"
    assert row["item_ids"] == []


def test_registered_term_retires_missing_report_and_automatic_review_needs_no_new_lead(tmp_path):
    job = tmp_path / "batch_dictionary_evidence"
    job.mkdir()
    ref = {"category": "shared", "domain": "sense", "key": "lemon"}
    write_rows(job / "inputs.jsonl", [dict(ref, issue="missing_term", evidence_id="a", reason="등록 확인")])
    rows = queue.build({}, tmp_path)
    assert not any(r["key"] == "lemon" for r in rows)
    review = tmp_path / "separate_dictionary_evidence"
    review.mkdir()
    pending = by_key(rows, "fruit")
    write_rows(review / "out_1.jsonl", [
        dict(ref, key="fruit", basis=pending["basis"], result="not_applicable", reason="포괄어 유지")
    ])
    assert by_key(queue.build({}, tmp_path), "fruit")["route"] == "previous"


@pytest.mark.parametrize("ids", [[], ["a", "a"], ["z"]])
def test_profile_mismatch_fails_before_queue_is_written(ids, tmp_path):
    path = tmp_path / "profiles.jsonl"
    write_rows(path, [{"id": i, "aroma_tags": [], "palate_tags": [], "finish_tags": []} for i in ids])
    with pytest.raises(ValueError, match="dictionary profile"):
        queue.build({"a": {"category": "whisky"}}, tmp_path, path)


def test_reader_bridge_checks_real_tags_and_wine_styles():
    items = {"a": {"category": "wine", "country_code": "FR", "region_key": "fr_champagne",
                   "style_key": "sparkling_wine", "name_en": "Champagne"}}
    links = queue.fit_links(items, ["vanilla", "lemon", "no_such_sense"])
    assert links["unused"] == ["no_such_sense"]
    assert links["styles"] == [["a", "champagne_sparkling"]]
