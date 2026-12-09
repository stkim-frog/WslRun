-- 공지사항(공지) 기능 — 2026-12-10
-- 초대장 생성 후 변경사항을 공지하고 수신자 확인 여부를 추적한다.
-- notices: 공지 본문 / notice_reads: 공지별 확인 기록
-- 쓰기/읽음 처리는 service_role 서버 액션·API 경유. notices 본문은 초대장 페이지에
-- 공개 표시되므로 앱 목록 뱃지용 컬럼 한정 SELECT만 anon에 허용.
-- notice_reads(개인 reader_key)는 anon 접근 불가.

create table if not exists public.notices (
  id uuid primary key default gen_random_uuid(),
  invitation_id uuid not null references public.invitation(id) on delete cascade,
  title text,
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists notices_invitation_idx
  on public.notices (invitation_id, created_at desc);

create table if not exists public.notice_reads (
  notice_id uuid not null references public.notices(id) on delete cascade,
  reader_key text not null,          -- 응답자 respondent_key 또는 기기 임시 키
  is_respondent boolean not null default false, -- 참석 응답자 여부 (참석자 확인 집계용)
  read_at timestamptz not null default now(),
  primary key (notice_id, reader_key)
);

create index if not exists notice_reads_notice_idx
  on public.notice_reads (notice_id);

alter table public.notices enable row level security;
alter table public.notice_reads enable row level security;

-- 앱 목록 화면의 공지 뱃지/미리보기를 위해 본문 컬럼만 anon SELECT 허용.
-- (공지는 어차피 초대장 상세 페이지에 공개 표시되는 내용)
grant select (id, invitation_id, title, body, created_at, updated_at)
  on public.notices to anon, authenticated;

-- notice_reads는 reader_key(기기/응답자 식별자)를 포함하므로 anon grant 없음.
-- service_role은 RLS를 우회하므로 정책 없이 서버 액션/API에서만 접근.

-- ── 후속: 공지 사진 첨부 + anon 읽기 정책 (2026-12-10) ──────────
-- notices.image_url: 공지 첨부 사진 (R2 pub-*.jpg 공개 URL)
alter table public.notices add column if not exists image_url text;

-- 앱 목록 뱃지가 anon으로 notices를 직접 조회 — RLS 정책 필요
-- (컬럼 grant만으로는 RLS가 행을 차단함)
-- create policy는 if not exists 미지원 — 중복 실행 대비 drop 후 생성
drop policy if exists notices_anon_read on public.notices;
create policy notices_anon_read on public.notices
  for select to anon, authenticated using (true);

-- image_url 컬럼도 anon SELECT에 포함 (앱 목록 미리보기/향후 활용)
grant select (id, invitation_id, title, body, image_url, created_at, updated_at)
  on public.notices to anon, authenticated;
