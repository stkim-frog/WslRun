# WslRun — Agent Rules

이 파일은 Devin CLI 에이전트가 이 프로젝트에서 항상 따라야 할 규칙입니다.

## 카카오톡 전송 승인 규칙 (필수)

- **카카오톡 메시지/공유 전송 전 반드시 사용자에게 승인 요청**한다.
- 승인 요청 시 전송 대상(나에게/특정 친구), 내용(초대장 링크/메시지), 채널(카카오 공유 picker 등)을 명시한다.
- **사용자가 명시적으로 승인한 후에만** 카카오톡 전송을 실행한다.
- 승인 없이 공유 버튼 클릭, sharer picker 조작, 메시지 발송 등 일체의 전송 행위를 하지 않는다.
- 사용자가 "보내줘/전송해줘"라고 요청한 경우에도, 실행 직전에 최종 확인을 받는다.

## 프로젝트 구조

- `web/` — Next.js 16 웹앱 (생성/조회/응답/카카오 공유/관리자)
- `app/` — Flutter 앱 (조회/참석, Supabase 연동은 `--dart-define` 필요)
- `requests.rl` — 요구사항 그래프 DB (Relate)
- `.devin/skills/` — 프로젝트 스킬 (kakao-share, vercel-deploy, supabase-setup, image-tools, project-capture)

## 문서화 규칙

- 요구사항/결정/테스트 변경 시 `requests.rl`과 Obsidian `Decision.md`/`Test_Logs.md`에 이중 기록한다.
- **기능 추가/변경 시 Obsidian 아키텍처 문서도 함께 갱신한다** (사용자 요청 — 기능 명세를 문서에 자동 반영). 변경 성격에 따라 해당 문서만 갱신:
  - `00_Agent_Context/architect/04_FD.md` — 기능 명세 (화면/API/데이터 흐름 변경 시 필수)
  - `01_PRD.md` — 요구사항/범위 추가·변경 시 (신규 REQ 행 추가)
  - `02_AD.md` — 아키텍처/인프라/기술 결정 변경 시 (스택, env, RPC, 카카오 설정)
  - `03_UIUX.md` — 웹 UI/레이아웃/컴포넌트 명세 변경 시
  - `05_App_UX_Design.md` — Flutter 앱 화면/인터랙션 명세 변경 시
- 문서 내 "2026-12-01 구현 반영" 표기 관례를 따르고, stale 내용(구버전 RPC명·컬럼명·도메인)은 함께 정정한다.
- Obsidian 경로: `30_Projects/WslRun/` (vault: `Vault_Root`)

## 기술 규칙

- Supabase 쓰기는 `service_role` 서버 액션(`web/src/app/actions.ts`) 경유만 허용 — 클라이언트에 secret 키 노출 금지
- 정원 체크는 RPC `respond_to_invitation`만 사용 (직접 insert 금지)
- Next.js 16: `web/AGENTS.md`의 breaking changes 주의사항 준수, `node_modules/next/dist/docs/` 참조
- 카카오 JS SDK 도메인/키 변경 시 `/kakao-share` 스킬 절차 따름
- Vercel 배포는 master push로 자동 트리거 — 커밋 이메일은 GitHub noreply(`130258974+stkim-frog@users.noreply.github.com`) 사용
- **push는 master에만** — dev 브랜치 push 금지 (Hobby 플랜 일일 배포 한도 절약). 커밋은 dev에서 하고 `git push origin dev:master`로 master에만 반영, dev 로컬 브랜치는 fast-forward로 유지

## 스킬 참조

- 카카오 연동: `/kakao-share`
- 배포: `/vercel-deploy`
- DB/스키마: `/supabase-setup`
- 이미지/OCR: `/image-tools`
- 화면 캡처: `/project-capture`
