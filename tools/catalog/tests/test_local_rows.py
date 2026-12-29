import sqlite3

import pytest

from tools.catalog.dictionary import from_catalog
from tools.catalog.field_rules import apply_spellings, check
from tools.catalog.local_rows import open_catalog
from tools.catalog.sensory import level_source_grades


@pytest.mark.parametrize("state", ["missing", "zero_bytes", "empty_table"])
def test_readers_do_not_create_or_process_an_empty_catalog(tmp_path, state, monkeypatch):
    db = tmp_path / "rows.sqlite3"
    if state == "zero_bytes":
        db.touch()
    elif state == "empty_table":
        with sqlite3.connect(db) as conn:
            conn.execute("create table products (id text primary key, current text)")
    monkeypatch.setattr(from_catalog, "DB", db)
    monkeypatch.setattr(level_source_grades, "DB", db)
    for read in (lambda: list(check.load_rows(db)), lambda: list(from_catalog.published_items()),
                 level_source_grades.report, lambda: apply_spellings.main(["--dry-run", "--db", str(db)])):
        with pytest.raises(ValueError, match="상품"):
            read()
    assert db.exists() == (state != "missing")


def test_catalog_reader_rejects_writes_even_on_an_existing_db(tmp_path):
    db = tmp_path / "rows.sqlite3"
    with sqlite3.connect(db) as conn:
        conn.execute("create table products (id text primary key, current text)")
        conn.execute("insert into products values ('test', '{}')")
    with open_catalog(db) as conn, pytest.raises(sqlite3.OperationalError, match="readonly"):
        conn.execute("delete from products")
