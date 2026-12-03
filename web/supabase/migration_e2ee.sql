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

-- 컬럼 단위 GRANT 방식 테이블 — 신규 컬럼은 자동 권한 부여 안 됨
grant select (place_image_enc_path) on public.invitation to anon, authenticated;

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
