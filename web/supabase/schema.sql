-- WslRun (카카오톡 초대장) Supabase 스키마
-- Supabase 대시보드 > SQL Editor에서 실행하거나 `supabase db push`로 적용

create table if not exists public.invitation (
  id uuid primary key default gen_random_uuid(),
  slug text unique,
  title text not null,
  description text,
  event_at timestamptz not null,
  place_name text,
  place_address text,
  place_lat double precision,
  place_lng double precision,
  place_image_url text,
  place_url text, -- 음식점 홈페이지 링크 (선택)
  capacity int not null check (capacity > 0),
  admin_token text not null default encode(gen_random_bytes(16), 'hex'),
  share_count int not null default 0, -- 공유 버튼/링크 복사 클릭 수 (리스트 정렬 기준)
  rec_count int not null default 0,   -- 추천 모임으로 노출된 횟수 (앱 리스트 추천 섹션)
  locked boolean not null default false, -- 링크 잠금(일시 비활성화) — 2026-12-03 폐쇄형 전환
  created_at timestamptz not null default now()
);

create table if not exists public.response (
  id uuid primary key default gen_random_uuid(),
  invitation_id uuid not null references public.invitation(id) on delete cascade,
  guest_name text, -- 레거시 평문 응답용 (E2EE 응답은 null, 이름은 ciphertext 안)
  status text check (status in ('attend', 'decline', 'maybe')), -- 레거시 평문 상태
  ciphertext text,             -- E2EE 응답 암호문 (별명+상세상태, ECIES)
  rsvp_status text check (rsvp_status in ('attend', 'decline', 'maybe')), -- 공개 플래그 (정원 체크용)
  respondent_key text,         -- 기기 로컬 랜덤 dedup 키 (개인정보 아님)
  invited_via text, -- 유입 경로: 공유/추천 링크의 ref slug, 'app', 또는 null(direct)
  created_at timestamptz not null default now(),
  unique (invitation_id, guest_name)
);

create index if not exists response_invitation_idx on public.response (invitation_id);

-- E2EE 응답 중복 방지 — respondent_key 기준 upsert (이름 없이도 1인 1응답)
create unique index if not exists response_invitation_respondent_key
  on public.response (invitation_id, respondent_key)
  where respondent_key is not null;

-- RLS: 초대장/응답은 공개 읽기, 쓰기는 서버(서비스 롤)에서만
alter table public.invitation enable row level security;
alter table public.response enable row level security;

create policy "invitation_public_read" on public.invitation
  for select using (true);

-- admin_token 비공개 (2026-12-02): anon/authenticated는 admin_token 제외 컬럼만 SELECT 가능.
-- 테이블 단위 grant는 컬럼 단위 회수가 안 되므로 revoke 후 컬럼 목록을 재부여한다.
-- service_role은 영향 없음. 적용 전 앱이 select * 를 쓰면 안 됨 — detail_screen은 명시 컬럼 조회.
revoke select on public.invitation from anon, authenticated;
grant select (
  id, slug, title, description, event_at,
  place_name, place_address, place_lat, place_lng,
  place_image_url, place_image_enc_path, response_pubkey, place_url, capacity,
  share_count, rec_count, locked, created_at
) on public.invitation to anon, authenticated;

create policy "response_public_read" on public.response
  for select using (true);

create policy "response_public_insert" on public.response
  for insert with check (true);

-- 정원 체크 + 응답 upsert를 하나의 트랜잭션으로 처리 (race condition 방지)
create or replace function public.respond_to_invitation(
  p_invitation uuid,
  p_name text,
  p_status text
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_capacity int;
  v_attend int;
  v_name text := btrim(p_name);
begin
  if v_name = '' then
    return jsonb_build_object('ok', false, 'reason', 'empty_name');
  end if;
  if p_status not in ('attend', 'decline', 'maybe') then
    return jsonb_build_object('ok', false, 'reason', 'bad_status');
  end if;

  -- 초대장별 advisory lock으로 동시 요청 직렬화
  perform pg_advisory_xact_lock(hashtext(p_invitation::text));

  select capacity into v_capacity from public.invitation where id = p_invitation;
  if v_capacity is null then
    return jsonb_build_object('ok', false, 'reason', 'not_found');
  end if;

  if p_status = 'attend' then
    select count(*) into v_attend
    from public.response
    where invitation_id = p_invitation
      and status = 'attend'
      and guest_name <> v_name;
    if v_attend >= v_capacity then
      return jsonb_build_object('ok', false, 'reason', 'full', 'capacity', v_capacity);
    end if;
  end if;

  insert into public.response (invitation_id, guest_name, status)
  values (p_invitation, v_name, p_status)
  on conflict (invitation_id, guest_name)
  do update set status = excluded.status, created_at = now();

  return jsonb_build_object('ok', true);
end;
$$;

-- invited_via 추적 버전 (TASK-006 A1) — p_invited_via 추가, 기존 함수는 하위호환으로 유지
create or replace function public.respond_to_invitation_v2(
  p_invitation uuid,
  p_name text,
  p_status text,
  p_invited_via text default null
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_capacity int;
  v_attend int;
  v_name text := btrim(p_name);
begin
  if v_name = '' then
    return jsonb_build_object('ok', false, 'reason', 'empty_name');
  end if;
  if p_status not in ('attend', 'decline', 'maybe') then
    return jsonb_build_object('ok', false, 'reason', 'bad_status');
  end if;

  perform pg_advisory_xact_lock(hashtext(p_invitation::text));

  select capacity into v_capacity from public.invitation where id = p_invitation;
  if v_capacity is null then
    return jsonb_build_object('ok', false, 'reason', 'not_found');
  end if;

  if p_status = 'attend' then
    select count(*) into v_attend
    from public.response
    where invitation_id = p_invitation
      and status = 'attend'
      and guest_name <> v_name;
    if v_attend >= v_capacity then
      return jsonb_build_object('ok', false, 'reason', 'full', 'capacity', v_capacity);
    end if;
  end if;

  insert into public.response (invitation_id, guest_name, status, invited_via)
  values (p_invitation, v_name, p_status, nullif(btrim(coalesce(p_invited_via, '')), ''))
  on conflict (invitation_id, guest_name)
  do update set status = excluded.status, invited_via = excluded.invited_via, created_at = now();

  return jsonb_build_object('ok', true);
end;
$$;

grant execute on function public.respond_to_invitation_v2(uuid, text, text, text) to anon, authenticated;

-- 공유 카운트 증가 (TASK-006 리스트 정렬용)
create or replace function public.increment_share_count(p_invitation uuid)
returns void
language sql
security definer
set search_path = public
as $$
  update public.invitation set share_count = share_count + 1 where id = p_invitation;
$$;

grant execute on function public.increment_share_count(uuid) to anon, authenticated;

-- 추천 노출 카운트 증가 (앱 리스트 추천 섹션, TASK-006)
create or replace function public.bump_rec_count(p_ids uuid[])
returns void
language sql
security definer
set search_path = public
as $$
  update public.invitation set rec_count = rec_count + 1 where id = any(p_ids);
$$;

grant execute on function public.bump_rec_count(uuid[]) to anon, authenticated;

-- place_url 지원 버전 (음식점 홈페이지 링크) — 기존 create_invitation은 하위호환 유지
create or replace function public.create_invitation_v2(
  p_title text,
  p_event_at timestamp with time zone,
  p_capacity integer,
  p_description text default null,
  p_place_name text default null,
  p_place_address text default null,
  p_place_lat double precision default null,
  p_place_lng double precision default null,
  p_place_image_url text default null,
  p_place_url text default null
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
        place_image_url, place_url, capacity
      ) values (
        v_slug, btrim(p_title),
        nullif(btrim(coalesce(p_description, '')), ''), p_event_at,
        nullif(btrim(coalesce(p_place_name, '')), ''),
        nullif(btrim(coalesce(p_place_address, '')), ''),
        p_place_lat, p_place_lng, p_place_image_url,
        nullif(btrim(coalesce(p_place_url, '')), ''), p_capacity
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

grant execute on function public.create_invitation_v2(text, timestamp with time zone, integer, text, text, text, double precision, double precision, text, text) to anon, authenticated;

-- 장소 사진 버킷 (public)
insert into storage.buckets (id, name, public)
values ('place-images', 'place-images', true)
on conflict (id) do nothing;

create policy "place_images_public_read" on storage.objects
  for select using (bucket_id = 'place-images');

create policy "place_images_public_insert" on storage.objects
  for insert with check (bucket_id = 'place-images');
-- E2EE 장소 사진 마이그레이션 (2026-12-03)
-- Supabase SQL Editor에서 실행. schema.sql에도 동일 내용 반영됨.
--
-- 구조:
--   place_image_url      = 공개 미리보기 이미지 (워터마크, 저해상도) — OG/카톡/목록용
--   place_image_enc_path = place-images-enc(private) 버킷 내 암호문 경로
--   암호화 키는 URL fragment(#k=) 또는 생성자 기기에만 저장 — 서버는 절대 모름

-- 1) 암호문 컬럼
alter table public.invitation
  add column if not exists place_image_enc_path text;

-- 2) 암호문 전용 private 버킷
insert into storage.buckets (id, name, public)
values ('place-images-enc', 'place-images-enc', false)
on conflict (id) do nothing;

-- 업로드(암호문)/서명 URL 발급용 — 암호문은 키 없이 무의미하므로 anon 허용
drop policy if exists "place_images_enc_select" on storage.objects;
create policy "place_images_enc_select" on storage.objects
  for select using (bucket_id = 'place-images-enc');

drop policy if exists "place_images_enc_insert" on storage.objects;
create policy "place_images_enc_insert" on storage.objects
  for insert with check (bucket_id = 'place-images-enc');

-- 3) 앱용 RPC — 암호문 경로 파라미터 추가 (v2는 구버전 앱 호환으로 유지)
create or replace function public.create_invitation_v3(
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
  p_place_image_enc_path text default null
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
        place_image_url, place_url, place_image_enc_path, capacity
      ) values (
        v_slug, btrim(p_title),
        nullif(btrim(coalesce(p_description, '')), ''), p_event_at,
        nullif(btrim(coalesce(p_place_name, '')), ''),
        nullif(btrim(coalesce(p_place_address, '')), ''),
        p_place_lat, p_place_lng, p_place_image_url,
        nullif(btrim(coalesce(p_place_url, '')), ''),
        nullif(btrim(coalesce(p_place_image_enc_path, '')), ''), p_capacity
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

grant execute on function public.create_invitation_v3(text, timestamp with time zone, integer, text, text, text, double precision, double precision, text, text, text) to anon, authenticated;

-- ============================================================
-- 응답 데이터 E2EE (2026-12-03, REQ-033)
-- 서버에는 암호문 + 공개 플래그(rsvp_status)만 저장.
-- 이름/주소/이메일/전화번호 컬럼 없음 — 별명·상세상태는 ciphertext 안.
-- ============================================================

-- 초대장에 응답 암호화 공개키 (ECDH P-256 raw 65B, base64url)
alter table public.invitation
  add column if not exists response_pubkey text;

grant select (response_pubkey) on public.invitation to anon, authenticated;

-- 신규 response 컬럼 (기존 DB는 migration_resp_e2ee.sql로 동일 적용)
alter table public.response alter column guest_name drop not null;
alter table public.response alter column status drop not null;
alter table public.response add column if not exists ciphertext text;
alter table public.response add column if not exists rsvp_status text;
alter table public.response add column if not exists respondent_key text;

grant select (ciphertext, rsvp_status, respondent_key, guest_name, status)
  on public.response to anon, authenticated;
grant insert (invitation_id, ciphertext, rsvp_status, respondent_key, invited_via)
  on public.response to anon, authenticated;
grant update (ciphertext, rsvp_status, respondent_key, invited_via)
  on public.response to anon, authenticated;

-- E2EE 응답 RPC — 정원 체크는 rsvp_status='attend' 카운트로 원자 처리.
-- respondent_key로 기기별 중복 응답 방지 (이름 없이도 1인 1응답 upsert).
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

-- 앱용 생성 RPC — response_pubkey 파라미터 추가 (v3는 하위호환 유지)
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
