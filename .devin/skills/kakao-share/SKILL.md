---
name: kakao-share
description: 카카오 디벨로퍼스 앱 설정 및 WslRun 카카오톡 공유 연동 절차 (JS SDK 도메인 등록, 키 발급, 환경변수, 검증)
allowed-tools:
  - read
  - edit
  - grep
  - glob
  - exec
---

# 카카오톡 공유 연동 가이드 (WslRun)

이 프로젝트의 카카오 연동 현황과 설정/재설정 절차를 정리한다.

## 현재 카카오 앱 정보

- 콘솔: https://developers.kakao.com/console/app/1672688
- 앱 이름: "오프라인 초대장" (카테고리: 행사/이벤트)
- JavaScript 키: `fee8f00cd6d3b3f09762301e1a287575` → `web/.env.local`의 `NEXT_PUBLIC_KAKAO_JS_KEY`
- 네이티브 앱 키: `41c3720895e745c69a83577661ff5a9c` → Flutter 앱(`app/`)용, 아직 미연동
- 등록된 플랫폼 도메인:
  - JavaScript SDK: `http://localhost:3000`, `https://wsl-run.vercel.app`, `https://wslrun.duckdns.org`, `https://www.wslrun.duckdns.org`
  - 대표 도메인: `https://wslrun.duckdns.org` (duckdns)
- **제품 링크 관리**(앱 설정 > 제품 링크 관리): `https://wslrun.duckdns.org` 등록됨(기본) — `sendScrap`/링크 공유에 필수. `www.` 서브도메인은 등록 폼에서 "유효하지 않은 URL"로 거부됨

## 환경변수 (web/.env.local)

```bash
NEXT_PUBLIC_SUPABASE_URL=https://txvvygyldvbmgltdmmci.supabase.co
NEXT_PUBLIC_SUPABASE_ANON_KEY=sb_publishable_...
SUPABASE_SERVICE_ROLE_KEY=sb_secret_...
NEXT_PUBLIC_KAKAO_JS_KEY=<JS 키>
NEXT_PUBLIC_SITE_URL=https://wsl-run.vercel.app
```

Vercel 환경변수는 Production에만 등록되어 있음. Preview 배포에도 필요하면 추가.

## 웹 공유 구현 위치

- `web/src/app/i/[id]/share-button.tsx` — Kakao JS SDK 로드 + `Kakao.Share.sendScrap({ requestUrl })` 호출 (feed 템플릿은 사진만 표시되는 문제가 있어 스크랩 방식 사용, 2026-12-01)
- JS 키 미설정 시 링크 복사 폴백으로 동작
- `web/src/app/i/[id]/page.tsx` — OG 메타태그(generateMetadata)로 카톡 미리보기 카드 생성

## 도메인 추가 절차 (ego 브라우저 자동화 시 주의점)

1. https://developers.kakao.com → 앱 선택 → **앱 설정 > 플랫폼 키 > JavaScript 키 설정**
2. "입력 필드 추가" 버튼은 `textContent`가 비어 있고 `aria-label="입력 필드 추가"`로만 식별됨
   - `page.click`/`getByRole` 실패 시: `scrollIntoView({block:'center'})` 후 `page.mouse` 좌표 클릭 사용
3. 입력 후 "저장" 버튼 클릭 → 플랫폼 키 목록으로 복귀하면 성공
4. 도메인은 `https://` 포함 전체 URL 형식 (localhost는 `http://localhost:3000` 형식)

## 검증 체크리스트

- [ ] `https://wsl-run.vercel.app/i/<id>` 페이지에서 "카카오톡으로 공유하기" 버튼 표시
- [ ] 카카오톡 앱(모바일) 인앱 브라우저에서 공유 버튼 탭 → 친구 선택 UI 동작
- [ ] 공유된 링크의 OG 미리보기(제목/장소 사진)에 초대장 정보 표시
- [ ] 새 도메인 추가 시 카카오 콘솔 플랫폼 등록 + Vercel env 확인

## Flutter 앱 연동 (미착수)

- 네이티브 앱 키로 `kakao_flutter_sdk` 연동 예정
- 대안: 공유는 웹 링크(`https://wsl-run.vercel.app/i/<id>`)를 `share_plus`로 전달
- 카카오 로그인/친구 목록은 2차 백로그(REQ-013) — 친구 목록 API 사용 시 카카오 동의 항목 추가 필요

## 카카오 스크랩 호환 규칙 (2026-12-02 실측)

공유 URL은 반드시 **apex 도메인 + 쿼리스트링 없는 경로**여야 OG 스크랩이 성공한다:

- `https://wslrun.duckdns.org/i/<slug>` → 정상 스크랩 (제목+og:image 확인)
- `https://www.wslrun.duckdns.org/i/<slug>` → **실패** (제품 링크 apex 등록이 www 서브도메인을 커버하지 않음 — 등록 폼도 www 거부)
- `?query`/`#fragment` 포함 URL → **모두 스크랩 실패** (#ref=도 실패 확인) → 유입 추적은 **`/r/` 경로** 사용: `/i/<slug>/r/<ref>` + next.config rewrite로 `/i/:id?ref=:ref` 내부 변환
- 스크랩 실패 시 카카오는 제품 링크 루트(`https://wslrun.duckdns.org` = 만들기 페이지)로 링크 자체가 폴백 → "초대장 만들기" 카드/링크로 보이는 원인
- 진단: `POST https://kapi.kakao.com/v2/api/kakaolink/talk/template/scrap` (KA 헤더 + KakaoAK JS키 + link_ver=4.0)로 template_args의 ${SCRAP_TITLE}/${IMAGE_COUNT} 확인 가능 — 단 호출 빈도 제한 있음

## 공유 API 에러 코드

- **4002**: 공유 URL 도메인이 제품 링크 관리 미등록 / 메시지 템플릿 ID(UUID) 오류 / SDK 구버전 → 콘솔 `config/product-link`에서 웹 도메인 등록
- **5001**: 파라미터 오류, 이미지 URL 외부 접근 불가, 쿠키 제한(시크릿모드/확장프로그램/CSRF 토큰) → 시크릿 창에서 재시도, 쿠키 설정 확인
- 도메인 등록 팁: 제품 링크 관리 입력란은 `page.fill`(실제 입력 이벤트) 사용 — synthetic input 이벤트만으론 React 상태 미반영. `www.` 접두 서브도메인은 검증 실패할 수 있으니 apex 등록 후 서브도메인 커버 여부 확인

## OG 링크 미리보기 디버깅 (2026-12-01 TASK-008 교훈)

- **진단 도구**: https://developers.kakao.com/tool/debugger/sharing — URL 입력 시 OG 스크랩 결과 + 공유 미리보기 + 캐시 초기화 가능 (로그인 필요). REST API 키: 콘솔 `config/platform-key`
- **og:image는 Supabase Storage 직접 URL만 사용** — Vercel `/api/img` 프록시(content-length 누락)와 `www.` 도메인 모두 카카오 이미지 fetch 실패. 기본 이미지도 `place-images/og-default.png` 사용
- 카카오 이미지 규격: 최소 200×200, 5MB 이하, 링크 미리보기는 2:1 크롭
- OG는 URL별 캐시 — 스크랩 실패도 캐시됨. 수정 후 `/tool/debugger/sharing`에서 캐시 초기화 필요할 수 있음
- 앱 업로드 이미지는 `image_picker` 선택 시점에 압축(1600px/q85) + 매직 바이트로 JPEG/PNG 판별해 contentType 지정 — octet-stream 저장 금지
