#!/usr/bin/env bash
# WslRun APK 배포 — Supabase Storage `apk` 버킷 업로드 + 최신 2버전만 유지
#
# 사용법:
#   ./scripts/deploy-apk.sh <version> [abi ...]
#   ./scripts/deploy-apk.sh 121                  # arm64-v8a + armeabi-v7a
#   ./scripts/deploy-apk.sh 121 arm64-v8a        # arm64만
#
# 사전 조건: app/에서 split-per-abi release 빌드 완료
#   JAVA_HOME=/home/rocky/jdk24 flutter build apk --release --split-per-abi \
#     --dart-define=SUPABASE_URL=$URL --dart-define=SUPABASE_ANON_KEY=$KEY
set -euo pipefail

VERSION="${1:?usage: deploy-apk.sh <version> [abi ...]}"
shift
ABIS=("$@")
[ ${#ABIS[@]} -eq 0 ] && ABIS=(arm64-v8a armeabi-v7a)

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="$ROOT/web/.env.local"
[ -f "$ENV_FILE" ] || { echo "env 파일 없음: $ENV_FILE"; exit 1; }

URL=$(grep NEXT_PUBLIC_SUPABASE_URL "$ENV_FILE" | cut -d= -f2-)
SKEY=$(grep SUPABASE_SERVICE_ROLE_KEY "$ENV_FILE" | cut -d= -f2-)
[ -n "$URL" ] && [ -n "$SKEY" ] || { echo "env 값 누락 (SUPABASE_URL / SERVICE_ROLE)"; exit 1; }

# 1) 업로드
for abi in "${ABIS[@]}"; do
  src="$ROOT/app/build/app/outputs/flutter-apk/app-$abi-release.apk"
  [ -f "$src" ] || { echo "APK 없음: $src"; exit 1; }
  name="WslRun-v$VERSION-$abi-release.apk"
  code=$(curl -s -o /dev/null -w "%{http_code}" -X POST \
    "$URL/storage/v1/object/apk/$name" \
    -H "apikey: $SKEY" -H "Authorization: Bearer $SKEY" \
    -H "Content-Type: application/vnd.android.package-archive" \
    -H "x-upsert: true" \
    --data-binary "@$src")
  echo "upload $name -> HTTP $code"
  [ "$code" = "200" ] || exit 1

  # R2 미러 — 버전별 + latest 별칭 (img.thinkthenrun.com/apk/...) 다운로드 페이지용
  if command -v node >/dev/null 2>&1 && [ -d "$ROOT/web/node_modules/aws4fetch" ]; then
    (cd "$ROOT/web" && node scripts/r2-put.mjs "apk/$name" "$src" \
      "application/vnd.android.package-archive" \
      && node scripts/r2-put.mjs "apk/latest-$abi-release.apk" "$src" \
      "application/vnd.android.package-archive") \
      || echo "warn: R2 미러 업로드 실패 (Supabase는 정상)"
  fi
done

# 2) 최신 2버전만 유지 — 나머지 삭제
python3 - "$URL" "$SKEY" "$VERSION" <<'PY'
import json, re, sys, urllib.request

url, key, latest = sys.argv[1], sys.argv[2], int(sys.argv[3])
# POST(list)는 JSON 본문이므로 Content-Type 필요, DELETE는 본문이 없어
# Content-Type: application/json을 붙이면 Supabase가 400 반환 — 헤더 분리
HJ = {"apikey": key, "Authorization": f"Bearer {key}",
      "Content-Type": "application/json"}
H = {"apikey": key, "Authorization": f"Bearer {key}"}

body = json.dumps({"prefix": "", "limit": 1000, "offset": 0,
                   "sortBy": {"column": "name", "order": "asc"}}).encode()
req = urllib.request.Request(f"{url}/storage/v1/object/list/apk", data=body, headers=HJ)
objs = json.loads(urllib.request.urlopen(req, timeout=30).read())
names = [o["name"] for o in objs if o.get("id")]

vers = sorted({int(m.group(1)) for n in names
               if (m := re.match(r"WslRun-v(\d+)-", n))})
keep_vers = set(vers[-2:])
print(f"버전 목록: {vers}")
print(f"유지 버전: {sorted(keep_vers)}")

deleted = failed = 0
for n in names:
    m = re.match(r"WslRun-v(\d+)-", n)
    if m and int(m.group(1)) in keep_vers:
        continue
    req = urllib.request.Request(
        f"{url}/storage/v1/object/apk/{urllib.request.quote(n)}",
        method="DELETE", headers=H)
    try:
        urllib.request.urlopen(req, timeout=30)
        deleted += 1
    except Exception as e:
        failed += 1
        print("FAIL", n, e)
print(f"prune: {deleted}개 삭제, {failed}개 실패")
PY

echo "완료: v$VERSION (${ABIS[*]})"
