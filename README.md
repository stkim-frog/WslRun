# 안심 모바일 초대장 (WslRun)

오프라인 모임/파티 초대장을 만들고 카카오톡으로 공유하는 서비스.
참석 응답과 장소 사진은 종단간 암호화(E2EE)로 보호됩니다.

- **서비스**: https://thinkthenrun.com
- **스택**: Next.js 16 (Vercel) + Supabase (Postgres/Storage/RPC) + Flutter 앱 + 카카오톡 공유

## 저장소 구조

| 경로 | 내용 |
|---|---|
| `web/` | Next.js 웹앱 — 랜딩, 초대장 생성(`/create`), 상세/응답(`/i/[id]`), 목록/관리(`/list`), 개인정보(`/privacy`) |
| `app/` | Flutter 앱 — 홈/만들기/목록 탭, 카카오 네이티브 공유, 관리자 화면 |
| `store/` | Google Play 스토어 등록 자료 (AAB 가이드, 아이콘, 스크린샷, 문구) |
| `requests.rl` | 요구사항 그래프 DB (Relate) — REQ-xxx 이력 |
| `store_requests.py` | requests.rl 시드 스크립트 (초기 REQ-001~003) |
| `AGENTS.md` | AI 에이전트 작업 규칙 (카카오 전송 승인, 문서화 규칙 등) |
| `.devin/skills/` | 프로젝트 스킬 (kakao-share, vercel-deploy, supabase-setup, image-tools, project-capture) |

## 브랜치

- `dev` — 개발 브랜치 (작업은 여기서)
- `master` — 프로덕션. push 시 Vercel 자동 배포

## 로컬 실행

### 웹

```bash
cd web
cp .env.example .env.local   # 값 채우기 (Supabase/카카오 키)
npm install
npm run dev
```

필요한 env: `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`(서버 전용), `NEXT_PUBLIC_KAKAO_JS_KEY`, `NEXT_PUBLIC_SITE_URL`, `ADMIN_TOKEN`, `MASTER_PASSCODE`

### 앱

```bash
cd app
flutter pub get
JAVA_HOME=/path/to/jdk flutter run \
  --dart-define=SUPABASE_URL=<url> \
  --dart-define=SUPABASE_ANON_KEY=<key>
```

릴리스 APK/AAB는 `app/lib/util.dart`의 `SITE_URL` 기본값(`https://thinkthenrun.com`)을 사용.

## 배포

- **웹**: `dev → master` 머지 후 push → Vercel 자동 배포
- **APK**: `flutter build apk --release --split-per-abi` → Supabase `apk` 버킷 업로드 (`WslRun-v<N>-{arm64-v8a,armeabi-v7a}-release.apk`)
- **AAB (Play 스토어)**: `flutter build appbundle --release` — 업로드 키 서명(`app/android/key.properties`, gitignore)

## 문서

- 요구사항/결정/테스트: `requests.rl` + Obsidian `30_Projects/WslRun/` (Decision.md, Test_Logs.md, architect 문서)
- Play 스토어 준비: `store/PLAY_STORE.md`
