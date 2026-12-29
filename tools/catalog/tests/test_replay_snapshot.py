"""The audit can be replayed from a complete export without an editable catalog."""
from hashlib import md5
import json

import pytest

from tools.catalog.field_rules import replay_snapshot as replay


@pytest.fixture
def job(tmp_path):
    folder = tmp_path / "snapshot"
    folder.mkdir()
    for i in range(0, 256, 4):
        (folder / f"{i:02x}.jsonl").touch()
    columns = sorted(replay.REQUIRED)
    item = dict(id="00-bottle", category="wine", publish_status="staging",
                style_key="red_wine", abv_percent=12, vintage_year=2030,
                korea_sale_seen=False, suggested_price_estimated=False)
    (tmp_path / "columns.json").write_text(json.dumps(columns))
    (folder / "00.jsonl").write_text(json.dumps([item.get(k) for k in columns]) + "\n")
    group = dict.fromkeys(replay.COUNTS, 0)
    group.update(cat="wine", scope="staging", n=1, ids=1,
                 id_set=md5(b"00-bottle").hexdigest(), abvs=1)
    (tmp_path / "crosscheck.jsonl").write_text(json.dumps(group))
    return tmp_path


@pytest.mark.parametrize("problem", ["missing_part", "duplicate", "short_row", "wrong_part",
                                     "missing_column", "id_set", "abvs", "empty_check"])
def test_incomplete_or_shifted_snapshots_cannot_pass(job, problem):
    row = job / "snapshot/00.jsonl"
    check = job / "crosscheck.jsonl"
    if problem == "missing_part":
        (job / "snapshot/fc.jsonl").unlink()
    elif problem == "duplicate":
        row.write_text(row.read_text() * 2)
    elif problem == "short_row":
        row.write_text(json.dumps(json.loads(row.read_text())[:-1]))
    elif problem == "wrong_part":
        row.write_text(row.read_text().replace("00-bottle", "04-bottle"))
    elif problem == "missing_column":
        (job / "columns.json").write_text("[]")
    elif problem == "empty_check":
        check.write_text("")
    else:
        check.write_text(json.dumps(json.loads(check.read_text()) | {problem: 0}))
    with pytest.raises(ValueError):
        replay.load(job)


def test_replay_checks_staging_preserves_multiplicity_and_marks_missing_columns(job, capsys):
    previous = job / "current.jsonl"
    args = [str(job), "--year", "2026", "--compare", str(previous)]
    warning = json.dumps(dict(id="00-bottle", rule="N3", detail="빈티지 2030", fields=[])) + "\n"
    previous.write_text(warning)
    assert replay.main(args) == 0
    output = capsys.readouterr().out
    assert "N2 평가 제외" in output and "N7 평가 제외" in output
    assert "일치 1건" in output
    previous.write_text(warning * 2)
    assert replay.main(args) == 1
    assert "제외 1건" in capsys.readouterr().out


def test_present_empty_source_column_still_yields_missing_source_warning(job):
    items, columns = replay.load(job)
    for item in items.values():
        item["abv_source"] = None
    warnings = list(replay.warnings(items, columns | {"abv_source"}, 2026))
    assert any(rule == "N2" for _, rule, *_ in warnings)


def test_updated_snapshot_requires_same_identity_and_final_totals(job):
    [row] = replay.load(job)[0].values()
    update = job / "update.jsonl"
    update.write_text(json.dumps(dict(row, abv_percent=None)))
    totals = job / "end.jsonl"
    [summary] = replay.records(job / "crosscheck.jsonl")
    summary.pop("ids")
    totals.write_text(json.dumps(dict(summary, shares=0, rice=0, abvs=0)))
    items, _ = replay.load(job, updates=[update], crosscheck=totals)
    assert items[row["id"]]["abv_percent"] is None
    with pytest.raises(ValueError, match="final cross-check"):
        replay.load(job, updates=[update])
    for text in [json.dumps(dict(row, category="sake")), json.dumps(row), '{"id":"00-bottle"}',
                 (json.dumps(row) + "\n") * 2]:
        update.write_text(text)
        with pytest.raises(ValueError):
            replay.load(job, updates=[update], crosscheck=totals)


def test_typed_export_only_restores_known_numeric_columns():
    raw = dict(name_ko="12", body="3", age_statement_years="12.0", abv_percent="13.50",
               sweetness="3점", acidity="true", bitterness="NaN", level_sources={"body": "1"})
    assert replay.decode_export(raw) == dict(raw, body=3, age_statement_years=12, abv_percent=13.5)
    assert type(replay.decode_export(raw)["age_statement_years"]) is int
    assert type(replay.decode_export({"age_statement_years": 12.0})["age_statement_years"]) is int
    assert replay.decode_export({"age_statement_years": 12.5})["age_statement_years"] == 12.5
    assert raw["body"] == "3"
