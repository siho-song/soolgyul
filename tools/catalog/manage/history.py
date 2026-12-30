"""Private, immutable source material. No source here can nominate a catalog change."""

import gzip
import hashlib
import io
import json
import os
from pathlib import Path


def install(db):
    # Also usable inside a transaction on a previously initialized working copy.
    db.execute("""create table if not exists archive_content(
        id integer primary key, sha256 text unique not null check(length(sha256)=64),
        size integer not null check(size>=0), gzip integer not null check(gzip in (0,1)),
        body blob not null) strict""")
    db.execute("""create table if not exists archive_source(
        origin text not null, path text not null, content integer not null references archive_content,
        primary key(origin,path,content)) strict, without rowid""")
    db.execute("create index if not exists archive_by_content on archive_source(content)")
    # Keep old IDs even when the product has been retired. Never join using a name or vintage parent.
    db.execute("""create table if not exists archive_position(
        item text not null check(length(item)>0), content integer not null references archive_content,
        position integer not null check(position>0), primary key(item,content,position)
        ) strict, without rowid""")


def save(db, origin, path, data, *, expected, positions=()):
    """Import already screened catalog material, preserving aliases and historical revisions."""
    if not origin or not path or hashlib.sha256(data).hexdigest() != expected:
        raise ValueError("source changed during migration")
    found = db.execute("select id from archive_content where sha256=?", (expected,)).fetchone()
    if found:
        key = found[0]
    else:
        packed = gzip.compress(data, compresslevel=3, mtime=0)
        small = len(packed) < len(data)
        key = db.execute(
            "insert into archive_content(sha256,size,gzip,body) values(?,?,?,?)",
            (expected, len(data), small, packed if small else data),
        ).lastrowid
    db.execute("insert or ignore into archive_source values(?,?,?)", (origin, path, key))
    db.executemany(
        "insert into archive_position values(?,?,?) on conflict do nothing",
        ((item, key, n) for item, n in positions),
    )
    return key


def sources(db, *, item=None, match="", limit=100):
    if not 1 <= limit <= 10000:
        raise ValueError("invalid limit")
    join = "join archive_position p on p.content=c.id and p.item=?" if item else ""
    params = [item] if item else []
    rows = db.execute(
        f"""select c.id,s.origin,s.path,c.size,c.sha256,{"p.position" if item else "null as position"}
        from archive_source s join archive_content c on c.id=s.content {join}
        where instr(s.origin||'/'||s.path,?)>0 order by s.origin,s.path,c.id,position limit ?""",
        (*params, match, limit + 1),
    )
    found = [dict(r) for r in rows]
    return {"historical": True, "more": len(found) > limit, "files": found[:limit]}


def read(db, key):
    row = db.execute("select sha256,size,gzip,body from archive_content where id=?", (key,)).fetchone()
    if not row:
        raise ValueError("unknown archive content")
    digest, size, packed, body = row
    data = gzip.decompress(body) if packed else body
    if len(data) != size or hashlib.sha256(data).hexdigest() != digest:
        raise ValueError(f"damaged archive content {key}")
    return data


def _row(data, position):
    if data.startswith(b"\x1f\x8b"):
        data = gzip.decompress(data)
    if data[:128].lstrip().startswith(b"["):
        # Walk the array without materializing hundreds of thousands of other profiles.
        decoder = json.JSONDecoder()
        with io.TextIOWrapper(io.BytesIO(data), encoding="utf-8") as stream:
            text = ""
            offset = 0
            for i in range(position):
                while True:
                    while offset < len(text) and text[offset] in " \n\r\t,":
                        offset += 1
                    if i == 0 and offset < len(text) and text[offset] == "[":
                        offset += 1
                        continue
                    try:
                        _value, end = decoder.raw_decode(text, offset)
                    except ValueError:
                        chunk = stream.read(1024 * 1024)
                        if not chunk:
                            raise ValueError("missing archive row")
                        text, offset = text[offset:] + chunk, 0
                    else:
                        if i + 1 == position:
                            return text[offset:end].encode()
                        offset = end
                        break
    for i, line in enumerate(io.BytesIO(data), 1):
        if i == position:
            json.loads(line)
            return line
    raise ValueError("missing archive row")


def restore(db, key, path, *, position=None):
    data = read(db, key)
    if position is not None:
        if not db.execute(
            "select 1 from archive_position where content=? and position=? limit 1", (key, position)
        ).fetchone():
            raise ValueError("unknown archive row")
        data = _row(data, position)
    # Use only a caller-specified new path. Archive member names are never file destinations.
    with os.fdopen(os.open(Path(path), os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb") as out:
        out.write(data)
    return {"id": key, "bytes": len(data)}


def verify(db):
    count = size = 0
    for key, expected, length, packed, body in db.execute(
        "select id,sha256,size,gzip,body from archive_content order by id"
    ):
        digest = hashlib.sha256()
        actual = 0
        stream = io.BytesIO(body)
        with gzip.GzipFile(fileobj=stream) if packed else stream as source:
            while chunk := source.read(1024 * 1024):
                digest.update(chunk)
                actual += len(chunk)
        if actual != length or digest.hexdigest() != expected:
            raise ValueError(f"damaged archive content {key}")
        size += actual
        count += 1
    if db.execute("""select 1 from archive_content c where not exists
        (select 1 from archive_source s where s.content=c.id) limit 1""").fetchone():
        raise ValueError("unreferenced archive content")
    return {
        "contents": count,
        "bytes": size,
        "files": db.execute("select count(*) from archive_source").fetchone()[0],
        "positions": db.execute("select count(*) from archive_position").fetchone()[0],
    }
