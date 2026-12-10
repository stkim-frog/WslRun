# Gather — Google Play 스토어 등록 가이드

## 준비물 상태 (2026-12-04)

| 항목 | 상태 |
|---|---|
| 업로드 키스토어 | ✅ `~/wslrun-upload.keystore` (alias `upload`, RSA 2048, 30년) — **백업 필수!** |
| key.properties | ✅ `app/android/key.properties` (gitignore 처리됨) |
| 릴리스 서명 | ✅ `build.gradle.kts` — key.properties 있으면 release 키로 서명 |
| 패키지명 | `com.wslrun.wslrun_app` |
| 앱 아이콘 | ✅ 브랜드 아이콘으로 교체 (노란 배경+다크 카드 '초대장') — `store/app-icon-512.png` |
| 피처 그래픽 | ✅ `store/feature-graphic-1024x500.png` |
| 개인정보처리방침 | ✅ https://thinkthenrun.com/privacy |
| AAB | ✅ `app/build/app/outputs/bundle/release/app-release.aab` (62.2MB, 업로드 키 서명 확인) |
| 스크린샷 | ✅ `store/screenshots/` 3종 (01-home, 02-create, 03-list, 1080x2640) |

## 사용자 작업 (Play Console)

1. https://play.google.com/console — 계정 생성 ($25 일회성)
2. **앱 만들기**: 이름 `Gather`, 기본 언어 한국어, 무료/유료 → **무료**, 앱/게임 → 앱
3. **앱 서명**: Play App Signing 사용(권장) — 업로드 키 인증서 SHA-1을 카카오 콘솔 네이티브 키 해시에 추가 등록 필요
4. **스토어 등록정보**: `store/listing.md` 초안 참고
5. **콘텐츠 등급**: 설문 작성 (모두 '아니오' 계열)
6. **데이터 보안**: `store/data-safety.md` 참고
7. **AAB 업로드** → 내부 테스트 트랙으로 먼저 배포 권장

## 카카오 콘솔 추가 작업 (서명 변경 시)

- 업로드 키 SHA-1: `57:E1:FD:96:3E:40:EB:FD:5B:8F:D6:E1:35:BB:A6:8F:19:97:A3:80`
- 키 해시(base64): `V+H9lj5A6/1bj9bhNbumjxmXo4A=`
- Play App Signing 적용 후에는 **Play Console > 설정 > 앱 무결성 > 앱 서명 키 인증서**의 SHA-1도 별도 키 해시로 등록 필요
- 네이티브 앱 키(Android) 플랫폼에 패키지명 `com.wslrun.wslrun_app` + 각 키 해시 등록

## 주의

- 기존 sideload APK(디버그 키 서명)와 새 릴리스 키 서명이 다름 → 기존 설치자는 **삭제 후 재설치** 필요
- 키스토어/비밀번호 분실 시 앱 업데이트 영구 불가 — 반드시 오프라인 백업

## 언어별 현지화 (ASO) — 2026-12-10 추가

- Play Console > 스토어 등록정보 > **언어 추가**로 Korean/English 각 리스팅 분리 가능
- 한국어 앱 이름: `Gather - 모임 초대장` / 영문 앱 이름: `Gather` — `store/listing.md` 하단 '언어별 스토어 현지화' 섹션 참고
- 기기 언어에 따라 스토어 노출 앱 이름이 바뀌므로, 한국 시장 검색 노출(모임 초대장/청첩장 키워드)과 글로벌 브랜드(Gather)를 동시에 확보
