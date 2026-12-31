"""Render validated service fields only. A committed DEV receipt and a fresh read must agree."""

import hashlib
import json
import re
from uuid import UUID

from tools.catalog.catalog_snapshot import ROWS, develop_reader
from tools.catalog.field_contract import PROFILE, WRITABLE, same_value
from tools.catalog.intake_sql import update_sql
from tools.catalog.manage import review, store
from tools.catalog.field_rules import check
from tools.catalog.reconciliation import revision
from tools.catalog.sensory.level_source_grades import DISPLAY
from tools.catalog.support import canonical_json as encode


# Compare the published media inventory in one read. Equal storage metadata is a
# review lead only. No object contents, credential or URL is returned.
PHOTO_GROUPS = """
with media as (
    select a.alcohol_item_id::text as item, a.media_path,
           nullif(trim(both '"' from o.metadata->>'eTag'),'') as tag,
           (o.metadata->>'size')::bigint as bytes
    from public.catalog_media_assets a left join storage.objects o
      on o.bucket_id='alcohol-product-images' and o.name=a.media_path
    where a.publish_status='published'
), shared as (
    select array_agg(item order by item) as members from media
    where tag is not null and bytes>0 group by tag,bytes having count(*)>1
)
select count(*) as total, count(*) filter(where tag is not null and bytes>0) as checked,
       md5(string_agg(item||'|'||media_path,chr(10) order by item collate "C")) as stamp,
       (select coalesce(json_agg(members order by members),'[]'::json) from shared) as groups
from media"""


def photo_groups(db, read=develop_reader):
    """Reject a stale media directory before pairing remote pictures with local products."""
    paths = [f"{item}|{path}" for item, path in db.execute("""
        select item,json_extract(data,'$.media_path') from reference
        where kind='media' and json_extract(data,'$.publish_status')='published' order by item
    """)]
    (result,) = read(PHOTO_GROUPS)
    if (not paths or result["total"] != len(paths) or result["checked"] != len(paths)
            or result["stamp"] != hashlib.md5("\n".join(paths).encode()).hexdigest()):
        raise ValueError("incomplete or changed develop photo inventory")
    return result["groups"]


def pending(db, batch):
    if not re.fullmatch("[0-9a-f]{64}", batch):
        raise ValueError("invalid delivery id")
    row = db.execute("select * from delivery where batch=? and receipt is null", (batch,)).fetchone()
    if not row:
        raise ValueError("no pending delivery")
    uid = str(UUID(row["item"]))
    patch, original = json.loads(row["patch"]), json.loads(row["original"])
    current = store.flat(store.product(db, uid))
    if not same_value(current, original | patch):
        raise ValueError("product changed after approval")
    return uid, original, patch


def unavailable_details(db, patch):
    """A recognized local detail may not be assignable on the service yet."""
    from tools.catalog.normalization.sensory_service_vocabulary import load_service_vocabulary

    details = load_service_vocabulary().details
    missing = set()
    for field in check.TAG_FIELDS:
        for key in details.intersection(patch.get(field) or ()):
            row = db.execute(
                """select data from reference where kind='term' and
                   json_extract(data,'$.term_type')='sensory_descriptor' and json_extract(data,'$.term_key')=?""",
                (key,),
            ).fetchone()
            term = json.loads(row[0]) if row else {}
            if not term.get("is_active") or field.removesuffix("_tags") not in term.get("applicable_sections", []):
                missing.add(key)
    return sorted(missing)


def render(db, batch):
    store.check_books(db)
    uid, item, patch = pending(db, batch)
    if missing := unavailable_details(db, patch):
        raise ValueError(f"missing service sensory terms: {missing}")
    if db.execute("select 1 from review where item=? and status<>'해소'", (uid,)).fetchone():
        raise ValueError("reopened review")
    if db.execute(
        "select 1 from inspection where item=? and (identity_hold or scope_changed)", (uid,)
    ).fetchone():
        raise ValueError("reopened identity review")
    if not db.execute(
        """select 1 from event where item=? and kind='accepted' and
             json_extract(detail,'$.batch')=? and json_extract(detail,'$.patch')=?""",
        (uid, batch, encode(patch)),
    ).fetchone():
        raise ValueError("missing approval for delivery")
    issues, _ = review.inspect(db, store.product(db, uid), check.Vocab.load(), original=item)
    if issues:
        raise ValueError("unresolved quality checks: " + " / ".join(issues))
    if db.execute("select 1 from incoming where id=?", (uid,)).fetchone():
        raise ValueError("check development drift and receipts before retrying")
    profile = PROFILE | {DISPLAY}
    item.update(version_item=item["updated_at"], version_profile=item["updated_profile"])
    guard = {
        "category",
        "producer_id",
        "producer_key",
        "style_key",
        "wine_item_id",
        "vintage_year",
        "publish_status",
        "version_item",
        "country_code",
        "name_en",
        "name_ko",
        "abv_percent",
        "abv_min_percent",
        "abv_max_percent",
    }
    if item["has_profile"]:
        guard.add("version_profile")
    sql = update_sql(item, patch, profile, WRITABLE | {DISPLAY}, dict.fromkeys(guard), batch=batch)
    return "begin;\nset local lock_timeout='5s';\n" + sql + "commit;\n"


def confirm(db, batch, read=develop_reader):
    uid, original, patch = pending(db, batch)
    result = read(f"""select r.batch,r.item_id as id,r.version_item,r.version_profile,r.stored,s.line
        from catalog_data.receipts r join ({ROWS}) s on s.id=r.item_id
        where r.batch='{batch}' and r.item_id='{uid}'::uuid""")
    if len(result) != 1:
        raise ValueError("no unique committed receipt; delivery remains pending")
    receipt = result[0].copy()
    line = receipt.pop("line")
    actual = json.loads(line)
    if receipt["batch"] != batch or receipt["id"] != uid or not same_value(receipt["stored"], patch):
        raise ValueError("wrong delivery receipt")
    expected = original | patch
    profile = PROFILE | {DISPLAY}
    for version, key, changed in (
        ("version_item", "updated_at", patch.keys() - profile),
        ("version_profile", "updated_profile", patch.keys() & profile),
    ):
        new, old = revision(receipt, version), revision(original, version)
        if (
            new != revision(actual, version)
            or (changed and not (old and new and old < new))
            or (not changed and new != old)
        ):
            raise ValueError("unverified development revision")
        expected[key] = actual[key]
    if not same_value(expected, actual):
        raise ValueError("development readback mismatch")
    db.execute(
        "update item set updated_at=?,updated_profile=? where id=?",
        (actual["updated_at"], actual["updated_profile"], uid),
    )
    db.execute("update delivery set receipt=? where batch=?", (encode(receipt), batch))
    db.execute(
        "update inspection set dev_digest=? where item=?", (hashlib.md5(line.encode()).hexdigest(), uid)
    )
    db.execute("delete from incoming where id=?", (uid,))
    review.log(db, uid, "dev_confirmed", dict(batch=batch))
    return dict(status="confirmed", batch=batch, id=uid)


def compare(db, read=develop_reader):
    """Keep changed rows out of the queue until reconciled. Never replace local edits or infer deletions."""
    from tools.catalog.catalog_snapshot import STAMP, develop_lines

    previous = dict(db.execute("select item,dev_digest from inspection order by item"))
    if not previous or not all(previous.values()):
        raise ValueError("missing DEV baseline")
    stamp = hashlib.md5("".join(previous.values()).encode()).hexdigest()
    expected = [{"n": len(previous), "stamp": stamp}]
    changes = {}
    if read(STAMP) != expected:
        for line in develop_lines(read):
            uid = json.loads(line)["id"]
            before = previous.pop(uid, None)
            if hashlib.md5(line.encode()).hexdigest() != before:
                changes[uid] = ("changed" if before else "new", line)
        changes.update((uid, ("missing", None)) for uid in previous)
    old = {uid: (kind, line) for uid, kind, line in db.execute("select id,kind,observed from incoming")}
    if old != changes:
        for uid in old.keys() | changes.keys():
            if old.get(uid) != changes.get(uid):
                review.log(
                    db, None, "dev_difference", dict(id=uid, kind=changes.get(uid, ("resolved",))[0])
                )
        db.execute("delete from incoming")
        db.executemany("insert into incoming values(?,?,?)", ((k, *v) for k, v in changes.items()))
    return dict(db.execute("select kind,count(*) from incoming group by kind"))
