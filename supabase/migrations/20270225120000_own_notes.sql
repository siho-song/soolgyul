-- 내 피드: the member's own notes that friends can see, as soolgyul_friend_notes
-- answers a friend's (a shown record with a final card), so the member sees what
-- their friends see. Same shape; the "friend" is the member.
create function public.soolgyul_own_notes(
  p_user_id uuid,
  p_before timestamp with time zone,
  p_limit integer
) returns jsonb
language sql
stable
security definer
set search_path to ''
as $function$
  select coalesce(jsonb_agg(note order by note ->> 'recorded_at' desc, note ->> 'id' desc), '[]'::jsonb)
  from (
    select jsonb_build_object(
      'id', record.id,
      'friend_id', member.id,
      'friend_name', nullif(btrim(member.display_name), ''),
      'drink_id', record.alcohol_item_id,
      'recorded_at', record.created_at,
      'note', nullif(btrim(written.one_line_note), '')) as note
    from public.users member
    join public.drink_records record on record.user_id = member.id and record.is_public
    left join public.tasting_notes written on written.drink_record_id = record.id
    where member.id = p_user_id
      and member.account_status = 'active'
      and (p_before is null or record.created_at < p_before)
      and exists (
        select 1 from public.taste_cards card
        where card.drink_record_id = record.id and card.lifecycle = 'final')
    order by record.created_at desc, record.id desc
    limit p_limit
  ) page
$function$;

revoke all on function public.soolgyul_own_notes(uuid, timestamp with time zone, integer) from public, anon, authenticated;
grant execute on function public.soolgyul_own_notes(uuid, timestamp with time zone, integer) to service_role;
