"""Shared, local-only catalog. Legacy product readers see a read-only projection."""

import json
import os
import sqlite3
import subprocess
from contextlib import closing, contextmanager
from pathlib import Path

from tools.catalog.evidence_store import ROOT, project_root
from tools.catalog.field_contract import PROFILE
from tools.catalog.manage import constraints
from tools.catalog.sensory.level_source_grades import DISPLAY, LEVELS
from tools.catalog.support import canonical_json as encode

WORK = project_root() / "manual-import/fill-work"
DATABASE = WORK / "rows.sqlite3"
# Queue semantics are part of compatibility. Older writers would drop work on refresh.
VERSION = 3
BOOLEANS = {"abv_needs_review", "korea_sale_seen", "suggested_price_estimated"}
ARRAYS = {
    "other_names",
    "grape_variety_keys",
    "ingredient_keys",
    "production_process_keys",
    "fit_review_fields",
    "aroma_tags",
    "palate_tags",
    "finish_tags",
}
OBJECTS = {
    "grape_shares",
    "making_amounts",
    "wine_vintage_links",
    "legacy_price_estimate",
    "level_sources",
    DISPLAY,
}
PRODUCER = ("producer_key", "producer_en", "producer_ko")
TASTING = sorted(PROFILE | {DISPLAY})
NUMBERS = (
    "abv_percent",
    "abv_min_percent",
    "abv_max_percent",
    "age_statement_years",
    "serving_temp_low_c",
    "serving_temp_high_c",
    "rice_polishing_percent",
)
ITEM = (
    "id",
    "category",
    "publish_status",
    "wine_item_id",
    "vintage_year",
    "producer_id",
    "name_ko",
    "name_en",
    "style_key",
    "country_code",
    "region_key",
    "updated_at",
    "updated_profile",
    "suggested_price_year",
    "suggested_price_won",
    *NUMBERS,
    *sorted(BOOLEANS | ((ARRAYS | OBJECTS) - set(TASTING))),
)


def column(k):
    if k in LEVELS:
        return f"{k} integer check({k} between 1 and 5)"
    if k in BOOLEANS:
        return f"{k} integer not null check({k} in (0,1))"
    if k in NUMBERS:
        return f"{k} any check(typeof({k}) in ('integer','real','null'))"
    if k in ARRAYS | OBJECTS:
        kind = "array" if k in ARRAYS else "object"
        required = "" if k in ("legacy_price_estimate", "wine_vintage_links") else "not null"
        return f"{k} text {required} check(json_valid({k}) and json_type({k})='{kind}' or {k} is null)"
    return (
        k
        + " "
        + {
            "id": "text primary key",
            "category": "text not null check(category in ('wine','whisky','sake','korean_traditional'))",
            "publish_status": "text not null check(publish_status in ('published','vintage','staging'))",
            "wine_item_id": "text references item(id) deferrable initially deferred",
            "producer_id": "text references producer(id)",
            "name_ko": "text not null check(length(trim(name_ko))>0)",
            "updated_at": "text not null",
            "vintage_year": "integer",
            "suggested_price_year": "integer",
            "suggested_price_won": "integer check(suggested_price_won>0)",
        }.get(k, "text")
    )


def pairs(keys, table):
    for key in keys:
        val = f"{table}.{key}"
        if key in BOOLEANS:
            val = f"json(case {val} when 1 then 'true' else 'false' end)"
        elif key in ARRAYS | OBJECTS:
            val = f"json({val})"
        yield f"'{key}',{val}"


def schema(db, *, importing=False):
    item = ",".join((*pairs(ITEM, "i"), *pairs(PRODUCER, "p")))
    profile = ",".join(pairs(TASTING, "t"))
    grades = ",".join(
        f"check(({k} is null and json_type(level_sources,'$.{k}') is null) or "
        f"({k} is not null and json_type(level_sources,'$.{k}') is 'integer' and json_extract(level_sources,'$.{k}') is 1 "
        f"and json_type({DISPLAY},'$.{k}') is null))"
        for k in LEVELS
    )
    db.executescript(f"""
    create table producer(id text primary key,producer_key text not null,producer_en text,producer_ko text) strict;
    create table item({",".join(map(column, ITEM))},
        check((publish_status='vintage')=(wine_item_id is not null)),
        check(wine_item_id is null or (wine_item_id<>id and category='wine' and vintage_year is not null)),
        check(suggested_price_estimated=0),
        check((abv_min_percent is null and abv_max_percent is null and
              (abv_percent is null or abv_percent between 0 and 100))
           or (abv_percent is null and abv_min_percent is not null and abv_max_percent is not null
               and abv_min_percent>=0 and abv_min_percent<abv_max_percent and abv_max_percent<=100))
    ) strict;
    create unique index vintage on item(wine_item_id,vintage_year) where wine_item_id is not null;
    create index by_producer on item(producer_id);
    create table tasting(id text primary key references item(id),{",".join(map(column, TASTING))},{grades}) strict;
    create view products as select i.id,
       json_set(case when t.id is null then '{{}}' else json_object({profile}) end,
                '$.item',json_object({item},'has_profile',json(case when t.id is null then 'false' else 'true' end)))
       as current from item i left join tasting t on t.id=i.id left join producer p on p.id=i.producer_id;
    create view components as
        select i.id,'grape' as kind,g.key as position,g.value as term,s.value as amount
        from item i,json_each(i.grape_variety_keys) g left join json_each(i.grape_shares) s on s.key=g.value
        union all select i.id,'unmatched_share',null,s.key,s.value from item i,json_each(i.grape_shares) s
            where not exists(select 1 from json_each(i.grape_variety_keys) g where g.value=s.key)
        union all select i.id,'ingredient',g.key,g.value,null from item i,json_each(i.ingredient_keys) g
        union all select i.id,'process',g.key,g.value,null from item i,json_each(i.production_process_keys) g;
    """)
    db.executescript(Path(__file__).with_name("workflow.sql").read_text())
    from tools.catalog.manage import history

    history.install(db)
    if not importing:
        constraints.install(db)


def bind(row, keys):
    return tuple(encode(row[k]) if k in ARRAYS | OBJECTS and row[k] is not None else row[k] for k in keys)


def insert_sql(table, keys):
    return f"insert into {table}({','.join(keys)}) values({','.join('?' for k in keys)})"


def flat(row):
    return row["item"] | {k: v for k, v in row.items() if k != "item"}


def product(db, uid):
    found = db.execute("select current from products where id=?", (uid,)).fetchone()
    if not found:
        raise ValueError("unknown product")
    return json.loads(found[0])


def books():
    paths = [
        *(ROOT / "catalog/dictionary").glob("*.json"),
        *(ROOT / "catalog/sensory").glob("*.json"),
        ROOT / "config/catalog/taxonomy.json",
        ROOT / "config/catalog/enrichment_taxonomy_v2.json",
    ]
    return {str(p.relative_to(ROOT)): encode(json.loads(p.read_text())) for p in paths}


def check_books(db):
    if dict(db.execute("select path,body from dictionary")) != books():
        raise ValueError("dictionary and validator release differ")


def managed(db):
    return (
        db.execute("select 1 from sqlite_master where name='catalog_meta' and type='table'").fetchone()
        is not None
    )


@contextmanager
def connect(path=DATABASE, *, write=False, validate=True, upgrading=False):
    path = Path(path)
    if path.is_symlink() or not path.is_file() or path.stat().st_nlink != 1:
        raise ValueError("expected a private catalog file")
    mode = "rw" if write else "ro"
    db = sqlite3.connect(path.resolve().as_uri() + "?mode=" + mode, uri=True, timeout=60)
    try:
        db.row_factory = sqlite3.Row
        db.execute("pragma foreign_keys=on")
        db.execute("begin immediate" if write else "begin")
        versions = (1, 2, VERSION) if upgrading else (VERSION,)
        try:
            initialized = managed(db)
        except sqlite3.OperationalError as exc:
            if write or getattr(exc, "sqlite_errorname", None) != "SQLITE_READONLY_ROLLBACK":
                raise
            # A killed writer left a hot journal. Only SQLite may undo that transaction.
            # Keep the caller's connection read-only, including after recovery.
            db.rollback()
            with closing(sqlite3.connect(path.resolve().as_uri() + "?mode=rw", uri=True, timeout=60)) as recovery:
                recovery.execute("select 1 from sqlite_master limit 1").fetchone()
            db.execute("begin")
            initialized = managed(db)
        if not initialized or db.execute("select version from catalog_meta").fetchone()[0] not in versions:
            raise ValueError("uninitialized or incompatible catalog")
        if write and validate:
            check_books(db)
        yield db
        db.commit()
    finally:
        db.close()


def backup(db, note):
    path = Path(db.execute("pragma database_list").fetchone()[2])
    if path.name != "rows.sqlite3":
        raise ValueError("expected managed rows.sqlite3")
    result = subprocess.run(
        ["bash", str(ROOT / "tools/catalog/backup_local_db.sh"), note],
        env={**os.environ, "SOOL_FILL_WORK_DIR": str(path.parent)},
        check=True,
        capture_output=True,
        text=True,
    )
    return Path(result.stdout.strip())
