-- 모임 종료 후 처리 옵션 — 2026-12-15
-- 1) invitation.post_event_action / delete_after 컬럼 추가
--    post_event_action: 'keep'(유지, 기본) | 'hide'(종료 후 비공개=링크 잠금) | 'delete'(종료 후 자동 삭제)
--    delete_after: delete 선택 시 event_at + 유예일수. 그 외 NULL
-- 2) create_invitation_v6 — p_post_event_action / p_delete_grace_days 파라미터 추가
--    (v5는 하위호환 유지 — 앱/웹 구버전 폴백용)

alter table public.invitation
  add column if not exists post_event_action text default 'keep',
  add column if not exists delete_after timestamptz;

-- 컬럼 단위 grant 방식 — anon 읽기 권한 명시 (locked/bgm과 동일 패턴)
grant select (post_event_action, delete_after) on public.invitation to anon, authenticated;

create or replace function public.create_invitation_v6(
  p_title text,
  p_event_at timestamp with time zone,
  p_capacity integer,
  p_description text default null,
  p_place_name text default null,
  p_place_address text default null,
  p_place_lat double precision default null,
  p_place_lng double precision default null,
  p_place_image_url text default null,
  p_place_url text default null,
  p_place_image_enc_path text default null,
  p_response_pubkey text default null,
  p_bgm text default null,
  p_post_event_action text default 'keep',
  p_delete_grace_days integer default 7
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  vegs text[] := array['감자','당근','양파','마늘','배추','무','고추','피망','애호박','호박','오이','가지','양배추','브로콜리','콜리플라워','상추','깻잎','시금치','고사리','죽순','연근','우엉','도라지','숙주','부지깽이','쑥갓','청경채','양상추','아스파라거스','옥수수','고구마','밤','더덕','마늘쫑','쪽파','대파','생강','고춧가루','느타리','표고','팽이버섯','양송이버섯','새송이버섯'];
  v_slug text;
  v_tries int := 0;
  v_id uuid;
  v_admin_token text;
  v_action text;
  v_delete_after timestamptz;
begin
  if p_title is null or btrim(p_title) = '' or p_event_at is null or p_capacity is null or p_capacity <= 0 then
    return jsonb_build_object('ok', false, 'reason', 'invalid');
  end if;

  -- 종료 후 처리 — keep/hide/delete 외 값은 keep으로 정규화
  v_action := case
    when p_post_event_action in ('hide', 'delete') then p_post_event_action
    else 'keep'
  end;
  -- 자동 삭제 유예일 — 7/30 외 값은 7일로 정규화
  v_delete_after := case
    when v_action = 'delete' then
      p_event_at + make_interval(days => case when p_delete_grace_days = 30 then 30 else 7 end)
    else null
  end;

  loop
    v_slug := vegs[1 + floor(random() * array_length(vegs, 1))::int]
      || '-' || lpad(floor(random() * 1000)::int::text, 3, '0');
    begin
      insert into public.invitation (
        slug, title, description, event_at,
        place_name, place_address, place_lat, place_lng,
        place_image_url, place_url, place_image_enc_path,
        response_pubkey, capacity, bgm,
        post_event_action, delete_after
      ) values (
        v_slug, btrim(p_title),
        nullif(btrim(coalesce(p_description, '')), ''), p_event_at,
        nullif(btrim(coalesce(p_place_name, '')), ''),
        nullif(btrim(coalesce(p_place_address, '')), ''),
        p_place_lat, p_place_lng, p_place_image_url,
        nullif(btrim(coalesce(p_place_url, '')), ''),
        nullif(btrim(coalesce(p_place_image_enc_path, '')), ''),
        nullif(btrim(coalesce(p_response_pubkey, '')), ''), p_capacity,
        nullif(btrim(coalesce(p_bgm, '')), ''),
        v_action, v_delete_after
      ) returning id, admin_token into v_id, v_admin_token;
      exit;
    exception when unique_violation then
      v_tries := v_tries + 1;
      if v_tries > 20 then
        return jsonb_build_object('ok', false, 'reason', 'slug_conflict');
      end if;
    end;
  end loop;

  return jsonb_build_object('ok', true, 'id', v_id, 'slug', v_slug, 'admin_token', v_admin_token);
end;
$$;

grant execute on function public.create_invitation_v6(text, timestamp with time zone, integer, text, text, text, double precision, double precision, text, text, text, text, text, text, integer) to anon, authenticated;
