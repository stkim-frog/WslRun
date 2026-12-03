-- 폐쇄형 전환 + 링크 잠금 마이그레이션 (2026-12-03, REQ-034/035)
-- Supabase SQL Editor에서 실행

-- 1) 링크 잠금 — 일시 비활성화(데이터 보존, 재활성화 가능). 영구 삭제와 분리.
alter table public.invitation
  add column if not exists locked boolean not null default false;

grant select (locked) on public.invitation to anon, authenticated;

-- 2) respond_to_invitation_v3 — 잠긴 초대장 응답 차단
create or replace function public.respond_to_invitation_v3(
  p_invitation uuid,
  p_ciphertext text,
  p_rsvp_status text,
  p_respondent_key text,
  p_invited_via text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_capacity int;
  v_taken int;
  v_locked boolean;
  v_key text := nullif(btrim(coalesce(p_respondent_key, '')), '');
begin
  if p_ciphertext is null or btrim(p_ciphertext) = '' then
    return jsonb_build_object('ok', false, 'reason', 'empty');
  end if;
  if p_rsvp_status not in ('attend', 'decline', 'maybe') then
    return jsonb_build_object('ok', false, 'reason', 'bad_status');
  end if;
  if v_key is null then
    return jsonb_build_object('ok', false, 'reason', 'bad_key');
  end if;

  perform pg_advisory_xact_lock(hashtext(p_invitation::text));

  select capacity, locked into v_capacity, v_locked
  from public.invitation where id = p_invitation;
  if v_capacity is null then
    return jsonb_build_object('ok', false, 'reason', 'not_found');
  end if;
  if v_locked then
    return jsonb_build_object('ok', false, 'reason', 'locked');
  end if;

  if p_rsvp_status = 'attend' then
    select count(*) into v_taken
    from public.response
    where invitation_id = p_invitation
      and coalesce(rsvp_status, status) = 'attend'
      and (respondent_key is null or respondent_key <> v_key);
    if v_taken >= v_capacity then
      return jsonb_build_object('ok', false, 'reason', 'full', 'capacity', v_capacity);
    end if;
  end if;

  insert into public.response
    (invitation_id, ciphertext, rsvp_status, respondent_key, invited_via)
  values
    (p_invitation, p_ciphertext, p_rsvp_status, v_key,
     nullif(btrim(coalesce(p_invited_via, '')), ''))
  on conflict (invitation_id, respondent_key) where respondent_key is not null
  do update set
    ciphertext = excluded.ciphertext,
    rsvp_status = excluded.rsvp_status,
    invited_via = excluded.invited_via,
    created_at = now();

  return jsonb_build_object('ok', true);
end;
$$;

grant execute on function public.respond_to_invitation_v3(uuid, text, text, text, text)
  to anon, authenticated;
