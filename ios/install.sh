#!/bin/bash
# Memory Route를 새로 서명해 iPhone에 덮어 설치한다. 만료일이 지금부터 7일 뒤로 늘어난다.
# 사용법: ios/install.sh        (백업했는지 묻는다)
#         ios/install.sh --yes  (묻지 않는다)
set -euo pipefail

bundle=io.github.d0ngdongdong.memoryroute
project="$(cd "$(dirname "$0")" && pwd)/MemoryRoute.xcodeproj"
profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

fail() { printf '\n중단: %s\n' "$1" >&2; exit 1; }
json() { plutil -extract "$2" raw -o - "$1" 2>/dev/null || true; }
# 서명 파일에서 값 하나를 읽는다.
profile() { security cms -D -i "$1" 2>/dev/null | plutil -extract "$2" raw -o - - 2>/dev/null || true; }

case "${1:-}" in
  "" | --yes) ;;
  *) fail "모르는 옵션이에요: $1" ;;
esac
[ -d "$DEVELOPER_DIR" ] || fail "Xcode를 찾지 못했어요."

work="$(mktemp -d)"
mkdir "$work/old"
# 끝까지 못 가면 치워 둔 서명 파일을 되돌린다.
finish() {
  for file in "$work/old/"*.mobileprovision; do
    [ -e "$file" ] && mv -n "$file" "$profiles/"
  done
  rm -rf "$work"
}
trap finish EXIT
trap 'exit 130' INT TERM

echo "1/4 iPhone을 찾고 있어요"
xcrun devicectl list devices --timeout 15 --json-output "$work/devices.json" >/dev/null 2>&1 || true
count="$(json "$work/devices.json" result.devices)"
device="" name="" found=0
for ((i = 0; i < ${count:-0}; i++)); do
  at="result.devices.$i"
  [ "$(json "$work/devices.json" "$at.hardwareProperties.reality")" = physical ] || continue
  [ "$(json "$work/devices.json" "$at.hardwareProperties.deviceType")" = iPhone ] || continue
  [ "$(json "$work/devices.json" "$at.connectionProperties.tunnelState")" != unavailable ] || continue
  device="$(json "$work/devices.json" "$at.identifier")"
  name="$(json "$work/devices.json" "$at.hardwareProperties.marketingName")"
  found=$((found + 1))
done
[ "$found" -gt 0 ] || fail "연결된 iPhone이 없어요. 케이블을 연결하고 잠금을 푼 뒤 다시 실행해 주세요."
[ "$found" -eq 1 ] || fail "iPhone이 여러 대 연결돼 있어요. 설치할 한 대만 남겨 주세요."
echo "    $name"

if [ "${1:-}" != --yes ]; then
  echo "    덮어 설치해도 기록은 남지만, 만일을 위해 먼저 앱에서 백업해 주세요."
  answer=""
  read -r -p "    백업했나요? (y/n) " answer || true
  case "$answer" in y | Y | ㅛ) ;; *) fail "백업한 뒤 다시 실행해 주세요. 아무것도 바꾸지 않았어요." ;; esac
fi

echo "2/4 새로 서명해 빌드하고 있어요 (1~2분)"
# 남아 있는 서명 파일이 있으면 Xcode가 다시 써서 만료일이 늘지 않는다. 이 앱의 것만 치운다.
for file in "$profiles/"*.mobileprovision; do
  [ -e "$file" ] || continue
  id="$(profile "$file" Entitlements.application-identifier)"
  if [ "${id#*.}" = "$bundle" ]; then mv "$file" "$work/old/"; fi
done
# 이전 빌드에 이어서 하면 서명이 맞지 않을 수 있어 늘 빈 폴더에서 시작한다.
if ! xcodebuild build -project "$project" -scheme MemoryRoute -configuration Release \
  -destination generic/platform=iOS -derivedDataPath "$work/build" \
  -allowProvisioningUpdates >"$work/build.log" 2>&1; then
  grep -E 'error:' "$work/build.log" | sort -u | head -5 >&2 || true
  fail "빌드하지 못했어요. 인터넷 연결과 Xcode의 Apple 계정 로그인, Team 설정을 확인해 주세요. iPhone의 앱은 그대로예요."
fi

echo "3/4 서명과 만료일을 확인하고 있어요"
app="$work/build/Build/Products/Release-iphoneos/MemoryRoute.app"
codesign --verify --deep --strict "$app" 2>/dev/null || fail "앱 서명이 올바르지 않아 설치하지 않았어요. 다시 실행해 주세요."
expires="$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$(profile "$app/embedded.mobileprovision" ExpirationDate)" +%s 2>/dev/null)" ||
  fail "만료일을 읽지 못해 설치하지 않았어요."
[ $((expires - $(date +%s))) -gt $((6 * 86400)) ] || fail "만료일이 늘지 않아 설치하지 않았어요. 잠시 뒤 다시 실행해 주세요."
rm -f "$work/old/"*.mobileprovision

echo "4/4 iPhone에 덮어 설치하고 있어요"
if ! xcrun devicectl device install app --timeout 120 --device "$device" "$app" >"$work/install.log" 2>&1; then
  grep -i error "$work/install.log" | head -3 >&2 || true
  fail "설치하지 못했어요. 잠금을 풀고 케이블을 확인한 뒤 다시 실행해 주세요. 앱을 지우지는 마세요."
fi

printf '\n설치했어요. 새 만료일: %s\n' "$(date -r "$expires" '+%Y년 %-m월 %-d일 %H:%M')"
if ! xcrun devicectl device process launch --timeout 30 --device "$device" "$bundle" >"$work/launch.log" 2>&1; then
  echo "앱을 자동으로 열지는 못했어요. iPhone 잠금을 풀고 직접 열어 주세요."
  echo "'신뢰할 수 없는 개발자'라고 나오면 설정 → 일반 → VPN 및 기기 관리에서 신뢰를 눌러 주세요."
fi
