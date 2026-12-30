"""Render an already checked catalog mutation. No connection, privileges or network."""
import json

from tools.catalog.sensory.level_source_grades import DISPLAY, LEVELS


def _literal(value):
    raw = json.dumps(value, ensure_ascii=False, allow_nan=False, separators=(",", ":"))
    if "$batch$" in raw or "$data$" in raw or "\\u0000" in raw:
        raise ValueError("reserved SQL delimiter or NUL")
    return "$data$" + raw + "$data$::jsonb"


def update_sql(item, patch, profile, writable, guard, *, batch=None):
    # Only fixed catalog column names may become identifiers. All caller data,
    # including id, timestamps and guard values, stays inside JSON literals.
    if not patch or not patch.keys() <= writable:
        raise ValueError("unsupported catalog column")
    versions = {"version_item", "version_profile"}
    expected = {k: item[k] for k in guard.keys() - versions | patch.keys()}
    identity = {k: item[k] for k in ("id", "version_item")}
    if "version_profile" in guard or profile & (patch.keys() | guard.keys()):
        identity["version_profile"] = item["version_profile"]
    sql = [f"""do $batch$
declare
  target jsonb := {_literal(identity)};
  original jsonb := {_literal(expected)};
  current_row jsonb;
  result jsonb;
  i public.alcohol_items;
  t public.alcohol_tasting_profiles;
begin
  select * into strict i from public.alcohol_items where id=(target->>'id')::uuid for update;
  if i.updated_at is distinct from (target->>'version_item')::timestamptz then
    raise exception 'stale item %',i.id;
  end if;
  if target ? 'version_profile' then
    select * into strict t from public.alcohol_tasting_profiles where alcohol_item_id=i.id for update;
    if t.updated_at is distinct from (target->>'version_profile')::timestamptz then
      raise exception 'stale profile %',i.id;
    end if;
  end if;
  current_row := coalesce(to_jsonb(t),'{{}}'::jsonb) || to_jsonb(i) ||
    jsonb_build_object('category',(select category_key from public.alcohol_categories where id=i.alcohol_category_id),
                       'producer_key',(select producer_key from public.producers where id=i.producer_id));
  if exists (select 1 from jsonb_each(original) x where current_row->x.key is distinct from x.value) then
    raise exception 'stale catalog guard %',i.id;
  end if;
"""]
    # The profile trigger consumes these estimates when bottle readings arrive.
    # Check the derived result in the receipt without assigning the read-only column.
    writes = patch.keys() - {DISPLAY}
    if DISPLAY in patch:
        remaining = {k:v for k,v in item[DISPLAY].items() if k not in writes}
        if not batch or not writes.intersection(LEVELS) or remaining != patch[DISPLAY]:
            raise ValueError("invalid derived display estimates")
    for table, pk, fields in (("alcohol_items", "id", writes - profile),
                              ("alcohol_tasting_profiles", "alcohol_item_id", writes & profile)):
        if not fields:
            continue
        columns = sorted(fields)
        assignments = ", ".join(f"{k}=src.{k}" for k in columns)
        values = _literal({k: patch[k] for k in columns})
        sql.append(f"""  update public.{table} dest set {assignments}, updated_at=clock_timestamp()
    from jsonb_populate_record(null::public.{table}, {values}) src
    where dest.{pk}=i.id returning to_jsonb(dest) into strict result;
  if exists (select 1 from jsonb_each({values}) x where result->x.key is distinct from x.value) then
    raise exception 'catalog write mismatch %',i.id;
  end if;
""")
    if batch:
        sql.append(f"""  select * into strict i from public.alcohol_items where id=i.id;
  select * into t from public.alcohol_tasting_profiles where alcohol_item_id=i.id;
  current_row := coalesce(to_jsonb(t),'{{}}'::jsonb) || to_jsonb(i);
  select jsonb_object_agg(key,current_row->key) into result from jsonb_object_keys({_literal(patch)}) x(key);
  if result is distinct from {_literal(patch)} then
    raise exception 'catalog receipt mismatch %',i.id;
  end if;
  insert into catalog_data.receipts(batch,item_id,version_item,version_profile,stored)
    values ({_literal(batch)} #>> '{{}}', i.id, i.updated_at, t.updated_at, result);
""")
    return "".join(sql) + "end $batch$;\n"
