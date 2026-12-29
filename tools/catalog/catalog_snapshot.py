"""Produce one complete, named export. A changing source invalidates the whole read."""

from __future__ import annotations

import hashlib
from functools import cache
import json
from pathlib import Path
import tempfile
from uuid import UUID

from tools.catalog.evidence_store import project_root

from tools.catalog.local_rows import load_rows
from tools.catalog.support import canonical_json

# No generated search text, media URLs or member data belong in collection jobs.
ROWS = """
select i.id, (
  (to_jsonb(i) - array['search_fold_text','search_typed_text','created_at','published_at','alcohol_category_id'])
  || coalesce(to_jsonb(t) - array['id','alcohol_item_id','created_at','updated_at'],'{}'::jsonb)
  || jsonb_build_object('category',c.category_key,'producer_key',p.producer_key,
       'producer_en',p.name_en,'producer_ko',p.name_ko,'updated_at',i.updated_at::text,
       'has_profile',t.id is not null,'updated_profile',t.updated_at::text,
       'wine_vintage_links',case when l.identity_pair is not null then
           jsonb_build_object('identity_pair',l.identity_pair) end)
)::text as line
from public.alcohol_items i
join public.alcohol_categories c on c.id=i.alcohol_category_id
left join public.alcohol_tasting_profiles t on t.alcohol_item_id=i.id
left join public.producers p on p.id=i.producer_id
left join catalog_data.releases l on l.id=i.id
"""
STAMP = f"""select count(*) n, md5(string_agg(md5(line),'' order by id)) stamp from ({ROWS}) s"""


def develop_lines(read, size=1000):
    """Use a read-only query callable. Verify *all* content, including non-versioned edits."""
    (before,) = read(STAMP)
    if not before["n"] or not 1 <= size <= 1000:
        raise ValueError("invalid catalog size")
    last = None
    check = hashlib.md5()
    for start in range(0, before["n"], size):
        where = f" where i.id > '{last}'::uuid" if last else ""
        rows = read(f"{ROWS}{where} order by i.id limit {size}")
        if len(rows) != min(size, before["n"] - start):
            raise ValueError("incomplete catalog page")
        for entry in rows:
            uid = UUID(entry["id"])
            if last and uid <= last:
                raise ValueError("catalog out of order")
            last = uid
            line = entry["line"]
            if json.loads(line)["id"] != str(uid):
                raise ValueError("catalog page identity mismatch")
            check.update(hashlib.md5(line.encode()).hexdigest().encode())
            yield line
    if check.hexdigest() != before["stamp"] or read(STAMP) != [before]:
        raise ValueError("catalog changed during export")


def local_lines(db):
    for profile in load_rows(db):
        item = profile.pop("item")
        category = item.get("category")
        if isinstance(category, dict):
            category = category["category_key"]
        for key in ("id", "alcohol_item_id", "created_at", "updated_at"):
            if key == "updated_at" and key in profile:
                item["updated_profile"] = profile[key]
            profile.pop(key, None)
        if item.keys() & profile.keys():
            raise ValueError("ambiguous item/profile fields")
        yield canonical_json(dict(item | profile, category=category))


def write_snapshot(folder, local, read_develop=None):
    """Never replace an existing snapshot or fall back past a corrupt local catalog."""
    folder = Path(folder)
    source = "local" if local.is_file() and local.stat().st_size else "develop"
    if source == "develop" and read_develop is None:
        raise ValueError("local catalog is empty; supply a develop reader explicitly")
    lines = local_lines(local) if source == "local" else develop_lines(read_develop)
    folder.parent.mkdir(parents=True, exist_ok=True)
    if folder.exists():
        raise FileExistsError(folder)
    with tempfile.TemporaryDirectory(dir=folder.parent) as tmp:
        path = Path(tmp) / "snapshot"
        path.mkdir()
        stamp = hashlib.sha256()
        ids = set()
        with (path / "items.jsonl").open("wb") as f:
            for line in lines:
                row = json.loads(line)
                if not row.get("id") or row["id"] in ids or not row.get("category"):
                    raise ValueError("missing or duplicate catalog identity")
                ids.add(row["id"])
                raw = (line + "\n").encode()
                stamp.update(raw)
                f.write(raw)
        if not ids:
            raise ValueError("empty catalog")
        info = dict(source=source, rows=len(ids), sha256=stamp.hexdigest())
        (path / "snapshot.json").write_text(canonical_json(info), encoding="utf8")
        path.rename(folder)
        return info


def verified_snapshot(folder):
    info = json.loads((folder / "snapshot.json").read_text(encoding="utf8"))
    with (folder / "items.jsonl").open("rb") as f:
        if (
            info["source"] not in ("local", "develop")
            or hashlib.file_digest(f, "sha256").hexdigest() != info["sha256"]
        ):
            raise ValueError("catalog snapshot changed")
    return info


@cache
def _query():
    # The existing project helper supplies credentials and selects only develop.
    import runpy

    helper = project_root() / ".agents/skills/live-deploy/scripts/remote.py"
    if not helper.is_file():
        raise ValueError("develop reader is unavailable")
    return runpy.run_path(str(helper))["query"]


def develop_reader(sql):
    return _query()("develop", sql)


def assert_current(folder, local, read=develop_reader):
    info = verified_snapshot(folder)
    if local.is_file() and local.stat().st_size:
        stamp = hashlib.sha256()
        for line in local_lines(local):
            stamp.update((line + "\n").encode())
        if info["source"] == "local" and stamp.hexdigest() == info["sha256"]:
            return
    elif info["source"] == "develop":
        stamp = hashlib.md5()
        with (folder / "items.jsonl").open("rb") as f:
            for line in f:
                stamp.update(hashlib.md5(line.rstrip(b"\n")).hexdigest().encode())
        if read(STAMP) == [{"n": info["rows"], "stamp": stamp.hexdigest()}]:
            return
    raise ValueError("catalog source changed; export again")


def main():
    import argparse

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("--local", type=Path, default=project_root() / "manual-import/fill-work/rows.sqlite3")
    parser.add_argument(
        "--develop", action="store_true", help="allow a read-only fallback if local DB is empty"
    )
    args = parser.parse_args()
    print(canonical_json(write_snapshot(args.output, args.local, develop_reader if args.develop else None)))


if __name__ == "__main__":
    main()
