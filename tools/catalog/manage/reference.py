"""Read existing DEV catalog metadata only. No users, storage objects or generated search columns."""

import hashlib
import json
import tempfile
from pathlib import Path

from tools.catalog.catalog_snapshot import develop_reader
from tools.catalog.support import canonical_json as encode

QUERIES = {
    "producer_style": "select jsonb_build_array(producer_id,category_key)::text as id,producer_id,category_key,name_ko,name_en,style,researched_at,created_at,updated_at,making from public.producer_styles",
    "alias": "select said as id,means from public.catalog_search_other_names",
    "unlisted": "select jsonb_build_array(term,kind)::text as id,term,kind from public.catalog_unlisted_terms",
    "maker": "select id,producer_key,name_ko,name_en,name_native,other_names,created_at,updated_at from public.producers",
    "media": "select id,alcohol_item_id,media_path,publish_status,published_at,created_at,updated_at from public.catalog_media_assets",
    "category": "select id,category_key,name_ko,name_en,sort_order,is_active,interest_key,created_at,updated_at from public.alcohol_categories",
    "help": "select jsonb_build_array(drink,term_type,term_key)::text as id,drink,term_type,term_key,body,shown,updated_at from public.dictionary_help",
    "term": "select jsonb_build_array(term_type,term_key)::text as id,term_type,term_key,label_ko,label_en,synonyms,parent_term_key,applicable_sections,metadata,taxonomy_version,sort_order,is_active,created_at,updated_at from public.catalog_taxonomy",
    "identity": """select i.id,i.created_at,i.published_at,i.alcohol_category_id,t.id as profile_id,t.created_at as profile_created
        from public.alcohol_items i left join public.alcohol_tasting_profiles t on t.alcohol_item_id=i.id""",
}


def stamp(read):
    rows = read(
        " union all ".join(
            f"""select '{key}' as kind,count(*) n,md5(string_agg(md5(to_jsonb(q)::text),'' order by id::text collate "C")) stamp
              from ({query}) q"""
            for key, query in QUERIES.items()
        )
    )
    result = {r["kind"]: [r["n"], r["stamp"]] for r in rows}
    if result.keys() != QUERIES.keys() or any(not n for n, _ in result.values()):
        raise ValueError("incomplete catalog metadata")
    return result


def export(folder, read=develop_reader):
    before = stamp(read)
    with tempfile.TemporaryDirectory(dir=folder.parent) as tmp:
        target = Path(tmp) / "dev"
        target.mkdir()
        for key, query in QUERIES.items():
            n, checksum = before[key]
            md = hashlib.md5()
            size = 2000 if key in ("term", "help") else 6000
            with (target / (key + ".jsonl")).open("x") as f:
                for start in range(0, n, size):
                    sql = f"""select json_agg(line order by k collate "C") as page from (
                        select id::text k,to_jsonb(q)::text as line from ({query}) q
                        order by id::text collate "C" limit {size} offset {start}) s"""
                    page = read(sql)[0]["page"]
                    if len(page) != min(n - start, size):
                        raise ValueError("incomplete metadata page")
                    for line in page:
                        md.update(hashlib.md5(line.encode()).hexdigest().encode())
                        f.write(line + "\n")
            if md.hexdigest() != checksum:
                raise ValueError("metadata changed during export")
            print(key, n, flush=True)
        if stamp(read) != before or folder.exists():
            raise ValueError("changed metadata or output exists")
        (target / "source.json").write_text(encode(before))
        target.rename(folder)


def load(db, folder, expected):
    for kind, (n, checksum) in expected.items():
        md = hashlib.md5()
        with (folder / (kind + ".jsonl")).open() as src:
            count = 0
            for line in src:
                md.update(hashlib.md5(line.rstrip("\n").encode()).hexdigest().encode())
                row = json.loads(line)
                key = row.pop("id")
                if kind == "maker":
                    fields = (key, row.pop("producer_key"), row.pop("name_en"), row.pop("name_ko"))
                    db.execute("insert into producer values(?,?,?,?) on conflict(id) do nothing", fields)
                    if tuple(db.execute("select * from producer where id=?", (key,)).fetchone()) != fields:
                        raise ValueError("producer metadata mismatch")
                item = key if kind == "identity" else row.pop("alcohol_item_id", None)
                db.execute("insert into reference values(?,?,?,?)", (kind, key, item, encode(row)))
                count += 1
        if count != n or md.hexdigest() != checksum:
            raise ValueError("metadata checksum mismatch")
    if db.execute("""select 1 from item i left join reference r on r.kind='identity' and r.id=i.id
                left join reference c on c.kind='category' and c.id=json_extract(r.data,'$.alcohol_category_id')
                where json_extract(c.data,'$.category_key') is not i.category or
                (json_extract(r.data,'$.profile_id') is null)<>(i.updated_profile is null) limit 1""").fetchone():
        raise ValueError("missing or conflicting profile identity")
    if db.execute("select count(*) from producer").fetchone()[0] != expected["maker"][0]:
        raise ValueError("missing producer metadata")
