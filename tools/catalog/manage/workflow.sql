-- This database never ships. A result can exist without approval or a service write.
create table catalog_meta (
    singleton integer primary key check(singleton=1),
    version integer not null, source text not null check(json_valid(source)), imported_at text default current_timestamp
) strict;
create table reference (
    kind text check(kind in ('category','maker','media','identity','term','help','producer_style','alias','unlisted')), id text,
    item text references item(id), data text not null check(json_type(data)='object'), primary key(kind,id)
) strict, without rowid;
create index reference_by_item on reference(item) where item is not null;
create table dictionary (path text primary key, body text not null check(json_valid(body))) strict;
create view dictionary_terms as
  select d.path as book,j.path as location,j.value as term
  from dictionary d,json_tree(d.body) j where j.key='key' and j.type='text';

-- Keep the original review fields, evidence pointers and exclusions even after resolution.
create table term_review (
    basis text primary key, route text not null, detail text not null check(json_valid(detail)),
    decision text check(json_valid(decision) or decision is null)
) strict;
-- DEV may gain a scan-created bottle between releases. Preserve its ID for reconciliation.
create table incoming (
    id text primary key, kind text not null check(kind in ('new','changed','missing')),
    observed text check(observed is null or json_valid(observed))
) strict;
create table inspection (
    item text primary key references item(id),
    identity_hold integer not null check(identity_hold in (0,1)),
    scope_changed integer not null check(scope_changed in (0,1)),
    detail text not null check(json_valid(detail)),
    dev_digest text
) strict;
create table review (
    item text primary key references item(id), revision integer not null default 1,
    status text not null check(status in ('대기','진행 중','보류','반영 대기','재확인','해소')),
    owner text not null, memo text not null, next_check text not null,
    reasons text not null check(json_type(reasons)='array'),
    check(status<>'보류' or length(trim(next_check))>0)
) strict;
create table event (
    seq integer primary key, item text references item(id), kind text not null,
    at text not null default current_timestamp, detail text not null check(json_valid(detail))
) strict;
create index event_kind on event(kind);
create index events_by_item on event(item,seq);
create trigger keep_event before update on event begin select raise(abort,'immutable history'); end;
create trigger retain_event before delete on event begin select raise(abort,'immutable history'); end;

create table field_work (
    item text references item(id), field text, route text not null
        check(route in ('missing','alongside','held','review_result','check_evidence','excluded_price',
                        'display_only','review','proposed','reconcile')),
    primary key(item, field)
) strict, without rowid;
create index work_by_route on field_work(route,field);
create table assignment (
    job text primary key, status text not null check(status in ('active','closed','cancelled')),
    packet text not null check(json_type(packet)='array'), created text not null default current_timestamp
) strict;
create table claim (
    item text, field text, job text not null references assignment(job),
    primary key(item,field),foreign key(item,field) references field_work(item,field)
) strict, without rowid;
create table finding (
    id integer primary key, job text not null, item text not null references item(id), field text not null,
    identity text not null, reading text not null check(json_valid(reading)),
    status text not null check(status in ('held','review','rejected','applied')),
    unique(job,item,field)
) strict;
create index by_result on finding(item,status);
create table delivery (
    batch text primary key, item text not null references item(id), patch text not null check(json_valid(patch)),
    original text not null check(json_valid(original)), created text not null default current_timestamp,
    receipt text check(json_type(receipt)='object')
) strict;
create unique index one_pending on delivery(item) where receipt is null;

create view blocked as
    select id as item from item where publish_status='staging'
    union select item from inspection where identity_hold or scope_changed
    union select id from incoming
    union select item from review where status<>'해소'
    union select item from field_work where route='reconcile'
    union select item from delivery where receipt is null;
create view available as
    select w.item,w.field from field_work w left join claim c using(item,field)
    where w.route='missing' and c.item is null and w.item not in (select item from blocked);
