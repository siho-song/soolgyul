import csv
import gzip
import json

import pytest

from tools.catalog.field_rules import wine_review as review


def wine(uid, **fields):
    return dict(id=uid, name_ko="와인", name_en="wine", category="wine", style_key="red_wine",
                publish_status="published", producer_key="maker", producer_id="maker",
                country_code="FR", region_key="fr_bordeaux", wine_item_id=None, vintage_year=None,
                grape_variety_keys=["merlot"], grape_shares={}) | fields


def test_status_is_preserved_until_the_problem_changes_or_disappears(tmp_path, monkeypatch):
    monkeypatch.setattr(review.dictionary_queue, "build", lambda *a: [])
    item = wine("a", grape_shares={"merlot": 65})
    with gzip.open(tmp_path / "inputs.jsonl.gz", "wt") as out:
        print(json.dumps(item), file=out)
    (tmp_path / "previous.jsonl").write_text("")
    review.refresh(tmp_path)
    path = tmp_path / review.REGISTER
    row = review.read_progress(path)["a"]
    assert row["상태"] == "대기"
    row.update({"담당": "검수자", "상태": "보류", "처리 메모": "메모", "다음 확인 조건": "전체 배합표"})
    review.write_csv(path, review.COLUMNS, [row])
    review.refresh(tmp_path)
    assert review.read_progress(path)["a"] == row
    queue = tmp_path / "review_queue.jsonl"
    assert json.loads(queue.read_text())["fields"]["grape_shares"]["route"] == "held"
    snapshot = tmp_path / "new.jsonl"
    snapshot.write_text(json.dumps(wine("a", grape_shares={"merlot": 65.0})))
    review.refresh(tmp_path, snapshot)
    assert review.read_progress(path)["a"]["상태"] == "보류"
    snapshot.write_text(json.dumps(wine("a", grape_shares={"merlot": 75})))
    review.refresh(tmp_path, snapshot)
    assert review.read_progress(path)["a"]["상태"] == "재확인"
    snapshot.write_text(json.dumps(wine("a", grape_shares={"merlot": 100})))
    review.refresh(tmp_path, snapshot)
    review.refresh(tmp_path)
    assert not queue.read_text() and review.read_progress(path)["a"]["상태"] == "해소"
    snapshot.write_text(json.dumps(item))
    review.refresh(tmp_path, snapshot)
    reopened = review.read_progress(path)["a"]
    assert [reopened[k] for k in review.EDITABLE] == ["재확인", "검수자", "메모", "전체 배합표"]
    snapshot.write_text(json.dumps(wine("other")))
    before = path.read_bytes()
    with pytest.raises(ValueError):
        review.refresh(tmp_path, snapshot)
    assert path.read_bytes() == before


def test_grouped_vintages_keep_each_id_and_prior_decision_separate():
    rows = [wine("parent")] + [
        wine(str(y), publish_status="vintage", wine_item_id="parent", vintage_year=y, producer_id="other")
        for y in (2018, 2019)]
    items = {row["id"]: row for row in rows}
    flags = {"2018": {"C5": ["불일치"]}, "2019": {"C5": ["불일치"], "C6": ["미연결"]}}
    prior = {("2018", "C5", "불일치"): dict(result="confirmed", reason="라벨 확인", ref="old:1"),
             ("2019", "C5", "불일치"): dict(result="held", reason="미상", ref="old:2", next_evidence="명세")}
    output, queue, groups = review.build(items, flags, prior, {})
    assert len(queue) == len(output) == 2 and set(groups) == {"parent"}
    assert [(x["id"], x["target_id"], x["status"]) for x in queue] == [
        ("parent", "2018", "대기"), ("parent", "2019", "대기")]
    assert queue[1]["fields"]["vintage_link"]["route"] == "held"
    assert queue[1]["fields"]["grape_variety_keys"]["route"] == "internal"
    assert list(review.family_rows(groups))[0]["기존 확인"] == 1


def test_register_never_discards_duplicate_rows_or_accepts_empty_holds(tmp_path):
    path = tmp_path / review.REGISTER
    row = {"대상 ID": "p", "상태": "보류", "상품명": "=2+2"}
    review.write_csv(path, review.COLUMNS, [row])
    with path.open(encoding="utf-8-sig") as stream:
        assert next(csv.DictReader(stream))["상품명"] == "'=2+2"
    with pytest.raises(ValueError, match="보류"):
        review.read_progress(path)
    row["상태"] = "진행 중"
    review.write_csv(path, review.COLUMNS, [row, row])
    with pytest.raises(ValueError, match="검수 ID"):
        review.read_progress(path)
