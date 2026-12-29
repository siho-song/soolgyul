"""Open an existing local product catalog without creating an empty SQLite file."""
from contextlib import contextmanager
import json
from pathlib import Path
import sqlite3

from tools.catalog.sensory.level_source_grades import separate_estimates


@contextmanager
def _open_catalog(path: Path, *, writable):
    if not path.is_file() or not path.stat().st_size:
        raise ValueError(f"상품 DB가 없거나 비어 있습니다 ({path})")
    mode = "rw" if writable else "ro"
    conn = sqlite3.connect(f"{path.resolve().as_uri()}?mode={mode}", uri=True)
    try:
        if not conn.execute("select 1 from products limit 1").fetchone():
            raise ValueError(f"상품이 없는 DB입니다 ({path})")
        yield conn
    finally:
        conn.close()


def open_catalog(path: Path):
    """Public readers cannot opt into unvalidated writes."""
    return _open_catalog(path, writable=False)


def load_rows(path: Path):
    with open_catalog(path) as conn:
        for (current,) in conn.execute("select current from products"):
            yield separate_estimates(json.loads(current))
