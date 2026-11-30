---
name: vercel-deploy
description: WslRun Vercel 배포 설정 및 GitHub 연동 절차 (프로젝트/팀/도메인/환경변수, 배포 트러블슈팅)
allowed-tools:
  - read
  - edit
  - grep
  - glob
  - exec
---

# Vercel 배포 가이드 (WslRun)

이 프로젝트의 Vercel 배포 현황과 설정/재배포 절차를 정리한다.

## 현재 배포 정보

- 프로젝트: `wsl-run` (팀: `frog-2dd7`)
- 프로덕션 도메인: `https://wsl-run.vercel.app`
- GitHub 저장소: `github.com/stkim-frog/WslRun` (private, master 브랜치)
- Root Directory: `web` (Next.js 16 앱)
- 첫 배포 커밋: `ace1538` (Ready), 이후 커밋도 자동 배포 연동됨

## 환경변수 (Production에만 등록됨)

| 변수 | 용도 |
|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | Supabase 프로젝트 URL |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | `sb_publishable_...` |
| `SUPABASE_SERVICE_ROLE_KEY` | `sb_secret_...` (서버 액션 전용) |
| `NEXT_PUBLIC_KAKAO_JS_KEY` | 카카오 JS SDK 키 |
| `NEXT_PUBLIC_SITE_URL` | `https://wsl-run.vercel.app` |

Preview 배포에도 필요하면 Vercel 대시보드에서 Preview 환경에 추가.

## 배포 절차

1. 코드 변경 → `git push origin master`
2. Vercel이 자동으로 빌드/배포 (커밋당 1회)
3. 상태 확인: Vercel 대시보드 또는 `vercel ls` (CLI 미설치 시 대시보드 사용)
4. 환경변수 변경 시 재배포 필요 (Deployments → Redeploy)

## 트러블슈팅 이력

- **커밋 이메일 불일치로 Blocked**: git author email이 GitHub 계정과 매칭 안 되면 배포 차단됨.
  - 해결: git email을 GitHub noreply로 설정
    `git config user.email "130258974+stkim-frog@users.noreply.github.com"` (프로젝트 로컬)
- **이메일 인증 코드 요구**: 최초 배포 시 Vercel이 계정 이메일로 6자리 코드 발송 → 입력 필요
- **환경변수 미등록**: `NEXT_PUBLIC_*` 변수는 빌드 타임에 인라인되므로 등록 후 반드시 재배포

## 카카오 연동 연결점

- 카카오 JS SDK 도메인에 `https://wsl-run.vercel.app` 등록 필요 (`/kakao-share` 스킬 참고)
- 새 도메인/프리뷰 URL이 생기면 카카오 콘솔 플랫폼 등록도 함께 갱신

## 검증 체크리스트

- [ ] `https://wsl-run.vercel.app` 200 응답, `/` 생성 폼 렌더링
- [ ] `/i/<id>` 상세 페이지에서 정원/참석 버튼 동작
- [ ] Supabase 연동 (초대장 생성 → 조회 → 응답) 프로덕션에서 확인
- [ ] 카카오톡 공유 버튼이 프로덕션 도메인에서 동작
