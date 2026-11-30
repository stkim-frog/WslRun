---
name: image-tools
description: 이미지 작업 가이드 — OG 이미지 생성(PIL), tesseract/Windows OCR 판독, 이미지 전처리 (Rocky Linux/WSL 환경)
allowed-tools:
  - read
  - edit
  - grep
  - glob
  - exec
---

# 이미지 작업 가이드 (WslRun)

이 환경(WSL2 Rocky Linux 9.9 + Windows)에서 이미지 생성·판독·전처리에 사용한 절차를 정리한다.

## 환경 특성

- OS: Rocky Linux 9.9 (RHEL 계열) — **`dnf` 사용, `apt` 없음**
- WSL2에서 `/mnt/c` 경유 Windows 파일 접근 가능
- Python 3.12 (`python3`) — pip는 `python3 -m pip install --user` 사용 (python3.9와 site-packages 분리 주의)

## 1. OG/썸네일 이미지 생성 (Pillow)

```bash
python3 -m pip install --user pillow
```

- 한글 폰트: `/usr/share/fonts/google-noto-cjk/NotoSansCJK-Bold.ttc` (Noto Sans CJK)
- OG 표준 크기: **1200x630** (카카오/OG 권장)
- WslRun 기본 OG 이미지: `web/public/og-default.png` — 카카오 옐로우 `#FEE500` 배경 + 흰 카드 + "오프라인 모임 초대장" 텍스트
- 생성 예시는 git 히스토리(`ef8c335` 커밋) 참조

## 2. OCR — tesseract (Rocky Linux)

```bash
sudo dnf install -y tesseract tesseract-langpack-kor tesseract-langpack-eng
```

- 언어: `kor`, `kor_vert`, `eng` (`tesseract --list-langs`)
- 기본 사용: `tesseract <이미지> stdout -l kor+eng`
- **복잡한 스크린샷은 전처리 필요**: PIL로 3배 업스케일 + 그레이스케일/이진화 후 영역별 크롭 OCR
- psm 모드: `--psm 6`(균일 블록), `--psm 11`(흩어진 텍스트), `--psm 12`(희소 텍스트)

## 3. OCR — Windows 내장 (PowerShell WinRT)

PowerShell에서 `Windows.Media.Ocr.OcrEngine` 사용 가능 (ko/en-US 지원).

- **주의1**: `.ps1` 파일에 한글 경로 포함 시 UTF-8 BOM 없이 저장하면 PS5.1이 ANSI로 읽어 경로가 깨짐 → 한글 파일명은 `C:\Users\kstk0\` 등 영문 경로로 복사 후 사용
- **주의2**: WinRT await는 `AsTask` 제네릭 오버로드 필요:

```powershell
$asTaskGeneric = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
  $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
  $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
})[0]
function Await($op, $resultType) {
  $m = $asTaskGeneric.MakeGenericMethod($resultType)
  $t = $m.Invoke($null, @($op)); $t.Wait() | Out-Null; $t.Result
}
```

- 실행: `powershell.exe -NoProfile -ExecutionPolicy Bypass -File <ps1>` (WSL에서 Windows PowerShell 호출)

## 4. 이미지 읽기 제한

- Devin read 도구는 이미지를 제공하지만 **현재 모델은 이미지 내용을 인식 못함** → OCR 필요
- 스크린샷/에러 화면 판독 시 tesseract(로컬) → Windows OCR 순으로 시도

## 5. 카카오 OG 이미지 요구사항 (실무)

- 권장 크기 1200x630, JPEG/PNG, 5MB 이하
- `og:image`는 절대 URL 필수 — Supabase Storage public URL 또는 사이트 정적 파일
- 카카오는 링크 미리보기 **캐시** — OG 변경 후 재공유 필요
- `og:type`, `og:url`, `og:site_name`, `og:image:alt` 병기 권장 (`web/src/app/i/[id]/page.tsx` generateMetadata 참고)

## 관련 문서

- 옵시디언: `30_Projects/WslRun/01_Prompts&Skills/Image_Tools.md`
- 관련 스킬: `/kakao-share` (OG 카드), `/supabase-setup` (Storage 이미지)
