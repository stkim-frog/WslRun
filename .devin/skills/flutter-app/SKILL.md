---
name: flutter-app
description: WslRun Flutter 앱 빌드/실행/배포 절차 — dart-define, 실기기/에뮬레이터, release APK 생성 및 웹 서빙, 알려진 함정(INTERNET 권한, RPC/컬럼명)
allowed-tools:
  - read
  - edit
  - grep
  - glob
  - exec
---

# Flutter 앱 가이드 (WslRun)

`app/` — Flutter 앱 (추가하기/리스트 탭 + 초대장 상세). Supabase anon 키로 동작.

## 구조 (2026-12-01 리디자인 이후)

- `lib/main.dart` — `WslRunApp` + `MainShell`(하단 NavigationBar 2탭)만 담당
- `lib/screens/create_screen.dart` — 추가하기 탭 (생성 폼)
- `lib/screens/list_screen.dart` — 리스트 탭 (코드 입력 + DB 카드 목록)
- `lib/screens/detail_screen.dart` — 초대장 상세/응답 (`InvitationDetailScreen`)
- `lib/theme.dart` — 디자인 토큰(kYellow/kInk/kBg 등) + AppCard/InfoBullet/StatusBadge/버튼·필드 스타일
- `lib/util.dart` — `siteUrl`, `extractRef`, `formatEventAt`, `daysUntil`, `recordRecentInvitation`

## 실행 (dart-define 필수)

```bash
cd app
URL=$(grep NEXT_PUBLIC_SUPABASE_URL ../web/.env.local | cut -d= -f2-)
KEY=$(grep NEXT_PUBLIC_SUPABASE_ANON_KEY ../web/.env.local | cut -d= -f2-)

# 에뮬레이터
emulator -avd wslrun -no-window -no-audio &   # headless (디스플레이 없으면 -no-window 필수)
flutter run -d emulator-5554 \
  --dart-define=SUPABASE_URL=$URL \
  --dart-define=SUPABASE_ANON_KEY=$KEY

# 실기기 (USB 디버깅)
PATH=$HOME/Android/Sdk/platform-tools:$PATH flutter run ...
```

- Gradle은 JDK 24 필요: `JAVA_HOME=/home/rocky/jdk24 PATH=/home/rocky/jdk24/bin:$PATH`
- Supabase 값이 없으면 앱 시작 시 StateError — 반드시 dart-define 전달

## Release APK 빌드/배포

```bash
flutter build apk --release \
  --dart-define=SUPABASE_URL=$URL --dart-define=SUPABASE_ANON_KEY=$KEY
# → build/app/outputs/flutter-apk/app-release.apk (~54MB)
```

배포: `web/public/WslRun-v<N>.apk`로 복사 → master push → Vercel 자동 배포 →
`https://www.wslrun.duckdns.org/WslRun-v<N>.apk`에서 다운로드 가능.
버전 올릴 때 파일명도 바꿔 캐시 우회. TASK-007(스토어) 완료 시 정리 예정.

## 알려진 함정 (실제 발생 사례)

1. **release APK는 INTERNET 권한이 별도로 필요** — `android/app/src/main/AndroidManifest.xml`에
   `<uses-permission android:name="android.permission.INTERNET"/>` 명시됨 (Flutter 템플릿은 debug에만 넣음).
   없으면 debug는 정상, release만 네트워크 불가 → Supabase 로그에 요청 0건.
2. **리팩터링 시 원본 대조 필수** — RPC 파라미터/컬럼명을 추측하면 release에서만 발견되는 버그 발생:
   - `create_invitation(p_title, p_event_at, p_capacity, p_description?, p_place_name?, p_place_address?, p_place_lat?, p_place_lng?, p_place_image_url?)`
   - `respond_to_invitation(p_invitation uuid, p_name text, p_status text)` — `p_invitation_id`/`p_response` 아님
   - `response` 테이블 컬럼: `guest_name`, `status` — `name`/`response` 아님
   - 정본: `web/src/app/actions.ts` + `pg_get_function_arguments` / `information_schema.columns`
3. **IndexedStack 탭은 상태 유지** — 생성/응답 성공 후 명시적 초기화 필요 (create_screen `_submit`, detail `_submitResponse`, list `_open` 참조)
4. **release 검증**: 빌드 후 Supabase MCP `query_logs`(edge_logs)로 실제 요청 도달 확인 권장

## 검증 체크리스트

- [ ] `flutter analyze` 에러 0
- [ ] debug 실행: 탭 전환/생성/조회/응답/공유
- [ ] release APK: 설치 → 생성 + 응답 → Supabase `response`/`invitation` 테이블 확인
