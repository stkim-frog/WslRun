---
name: supabase-setup
description: WslRun Supabase 설정 및 연동 절차 (프로젝트/키/스키마/RPC/스토리지/권한, 검증 방법)
allowed-tools:
  - read
  - edit
  - grep
  - glob
  - exec
---

# Supabase 설정 가이드 (WslRun)

이 프로젝트의 Supabase 백엔드 현황과 스키마/권한 관리 절차를 정리한다.

## 프로젝트 정보

- 프로젝트 URL: `https://txvvygyldvbmgltdmmci.supabase.co`
- 프로젝트 ref: `txvvygyldvbmgltdmmci`
- 대시보드: https://supabase.com/dashboard/project/txvvygyldvbmgltdmmci
- SQL Editor: https://supabase.com/dashboard/project/txvvygyldvbmgltdmmci/sql
- 스키마 파일: `web/supabase/schema.sql` (수동 실행 방식 — Supabase CLI 마이그레이션 미사용)

## 키

- Publishable(anon): `sb_publishable_...` → `NEXT_PUBLIC_SUPABASE_ANON_KEY`, `web/src/lib/supabase.ts`
- Secret(service_role): `sb_secret_...` → `SUPABASE_SERVICE_ROLE_KEY` (서버 액션 전용, 클라이언트 노출 금지)
- 키 확인: 대시보드 → Project Settings → API Keys

## 스키마 구조

- `invitation`: id, title, datetime, place_name/address/lat/lng, place_image_url, capacity, message, thumbnail_url, created_at
- `response`: id, invitation_id, guest_name, status(attend/decline/maybe), created_at, UNIQUE(invitation_id, guest_name)
- RPC `respond_to_invitation`: advisory lock + 정원 체크로 race condition 방지 — 정원 초과 시 `{"ok":false,"reason":"full"}`
- RLS: anon은 invitation select만, 쓰기는 service_role만 (서버 액션 경유)
- Storage: 장소 사진 버킷 (public)

## 권한(GRANT) 이슈 해결 이력

- 증상: 테이블은 생성됐으나 API 호출 시 42501 권한 오류
- 원인: Supabase 신형 프로젝트는 `GRANT`가 자동 부여되지 않음
- 해결 SQL (SQL Editor에서 실행):
  ```sql
  grant all on all tables in schema public to service_role, anon, authenticated;
  grant usage on schema public to anon, authenticated, service_role;
  notify pgrst, 'reload schema';
  ```
- 스키마 재실행 시 policy 중복 에러(42710) 발생 가능 — `create policy`는 `if not exists` 미지원이므로 수동 재실행 주의

## 환경변수 (web/.env.local)

```bash
NEXT_PUBLIC_SUPABASE_URL=https://txvvygyldvbmgltdmmci.supabase.co
NEXT_PUBLIC_SUPABASE_ANON_KEY=sb_publishable_...
SUPABASE_SERVICE_ROLE_KEY=sb_secret_...
```

Vercel에도 동일 3종 + 카카오 키 + SITE_URL 등록됨(Production). `/vercel-deploy` 스킬 참고.

## 검증 방법

```bash
# 1) 연결/권한 확인
curl -s "$SUPABASE_URL/rest/v1/invitation?select=id&limit=1" \
  -H "apikey: $ANON_KEY" -H "Authorization: Bearer $ANON_KEY"

# 2) 정원 제한 RPC 테스트 (web/src/app/actions.ts의 respondToInvitation과 동일 경로)
curl -s "$SUPABASE_URL/rest/v1/rpc/respond_to_invitation" \
  -H "apikey: $SERVICE_KEY" -H "Authorization: Bearer $SERVICE_KEY" \
  -H "Content-Type: application/json" \
  -d '{"p_invitation":"<id>","p_name":"테스터","p_status":"attend"}'
```

검증 이력: 정원 2인 모임에 3번째 참석 → `full` 차단 ✅, 불참 변경 시 자리 반환 ✅, anon 읽기/service 쓰기 ✅

## 주의사항

- `SUPABASE_SERVICE_ROLE_KEY`는 절대 클라이언트 번들/커밋 금지 — 서버 액션(`actions.ts`)에서만 사용
- 무료 티어는 7일 비활성 시 프로젝트 일시 중지됨
- Flutter 앱 연동 시 `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...` (anon 키만 사용)

## 미검증 항목

- TST-006: 장소 사진 업로드(Storage) + 관리자 초기화(`?t=` 토큰) 실동작 — PENDING
