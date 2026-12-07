-- BGM(배경음악) 기능 — 2026-12-07
-- 1) invitation.bgm 컬럼 추가 + anon 읽기 권한 (컬럼 단위 grant 방식이라 명시 필요)
alter table public.invitation
  add column if not exists bgm text;

grant select (bgm) on public.invitation to anon, authenticated;

-- 2) create_invitation_v5 — p_bgm 파라미터 추가 (v4는 하위호환 유지)
create or replace function public.create_invitation_v5(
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
  p_bgm text default null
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
begin
  if p_title is null or btrim(p_title) = '' or p_event_at is null or p_capacity is null or p_capacity <= 0 then
    return jsonb_build_object('ok', false, 'reason', 'invalid');
  end if;

  loop
    v_slug := vegs[1 + floor(random() * array_length(vegs, 1))::int]
      || '-' || lpad(floor(random() * 1000)::int::text, 3, '0');
    begin
      insert into public.invitation (
        slug, title, description, event_at,
        place_name, place_address, place_lat, place_lng,
        place_image_url, place_url, place_image_enc_path,
        response_pubkey, capacity, bgm
      ) values (
        v_slug, btrim(p_title),
        nullif(btrim(coalesce(p_description, '')), ''), p_event_at,
        nullif(btrim(coalesce(p_place_name, '')), ''),
        nullif(btrim(coalesce(p_place_address, '')), ''),
        p_place_lat, p_place_lng, p_place_image_url,
        nullif(btrim(coalesce(p_place_url, '')), ''),
        nullif(btrim(coalesce(p_place_image_enc_path, '')), ''),
        nullif(btrim(coalesce(p_response_pubkey, '')), ''), p_capacity,
        nullif(btrim(coalesce(p_bgm, '')), '')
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

grant execute on function public.create_invitation_v5(text, timestamp with time zone, integer, text, text, text, double precision, double precision, text, text, text, text, text) to anon, authenticated;
