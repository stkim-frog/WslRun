-- 응답 데이터 E2EE 마이그레이션 (2026-12-03, REQ-033)
-- 서버에는 암호문 + 공개 플래그(rsvp_status)만 저장. 이름/주소/이메일/전화번호 미저장.
-- 실행: Supabase SQL Editor

-- 1) 초대장에 응답 암호화 공개키 컬럼 (ECDH P-256 raw 65B, base64url)
alter table public.invitation
  add column if not exists response_pubkey text;

grant select (response_pubkey) on public.invitation to anon, authenticated;

-- 2) response 스키마 확장 — guest_name/status는 레거시용으로 nullable 전환
alter table public.response alter column guest_name drop not null;
alter table public.response alter column status drop not null;
alter table public.response add column if not exists ciphertext text;
alter table public.response add column if not exists rsvp_status text;
alter table public.response add column if not exists respondent_key text;

-- 신규 응답의 중복 방지 — 기기 로컬 랜덤 키 (개인정보 아님)
create unique index if not exists response_invitation_respondent_key
  on public.response (invitation_id, respondent_key)
  where respondent_key is not null;

-- 신규 컬럼 읽기 권한 (테이블 단위 grant가 없을 수 있어 명시)
grant select (ciphertext, rsvp_status, respondent_key, guest_name, status)
  on public.response to anon, authenticated;
grant insert (invitation_id, ciphertext, rsvp_status, respondent_key, invited_via)
  on public.response to anon, authenticated;
grant update (ciphertext, rsvp_status, respondent_key, invited_via)
  on public.response to anon, authenticated;

-- 3) E2EE 응답 RPC — 정원 체크는 rsvp_status='attend' 카운트로 원자 처리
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

  select capacity into v_capacity from public.invitation where id = p_invitation;
  if v_capacity is null then
    return jsonb_build_object('ok', false, 'reason', 'not_found');
  end if;

  if p_rsvp_status = 'attend' then
    -- 본인 기존 응답은 제외하고 잔여석 계산 (respondent_key 중복 클릭 방어)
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

-- 4) 앱용 생성 RPC — response_pubkey 파라미터 추가 (v3는 하위호환 유지)
create or replace function public.create_invitation_v4(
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
  p_response_pubkey text default null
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
        response_pubkey, capacity
      ) values (
        v_slug, btrim(p_title),
        nullif(btrim(coalesce(p_description, '')), ''), p_event_at,
        nullif(btrim(coalesce(p_place_name, '')), ''),
        nullif(btrim(coalesce(p_place_address, '')), ''),
        p_place_lat, p_place_lng, p_place_image_url,
        nullif(btrim(coalesce(p_place_url, '')), ''),
        nullif(btrim(coalesce(p_place_image_enc_path, '')), ''),
        nullif(btrim(coalesce(p_response_pubkey, '')), ''), p_capacity
      ) returning id into v_id;
      exit;
    exception when unique_violation then
      v_tries := v_tries + 1;
      if v_tries > 20 then
        return jsonb_build_object('ok', false, 'reason', 'slug_conflict');
      end if;
    end;
  end loop;

  return jsonb_build_object('ok', true, 'id', v_id, 'slug', v_slug);
end;
$$;

grant execute on function public.create_invitation_v4(text, timestamp with time zone, integer, text, text, text, double precision, double precision, text, text, text, text) to anon, authenticated;

-- 5) 기존 평문 응답 삭제 (2026-12-03 사용자 승인 — 테스트 4건뿐, 혼재 없이 전환)
delete from public.response where ciphertext is null;
