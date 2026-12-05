#!/usr/bin/env bash
# Boots an iPhone and an iPad simulator, launches Max in the synthetic demo
# world on each main screen, and captures light + dark screenshots.
# Usage: ios-screenshots.sh <path to Max.app> <output dir>
set -uo pipefail

APP="$1"
OUT="$2"
BUNDLE_ID="app.max.iphone"
SCREENS=(home library duo rate rate-ten profile player player-fail player-menu)
mkdir -p "$OUT"

pick_device() {
  # $1 = preferred names separated by '|', $2 = family prefix ("iPhone" / "iPad")
  xcrun simctl list devices available -j | /usr/bin/python3 -c '
import json, sys
prefs = sys.argv[1].split("|")
family = sys.argv[2]
data = json.load(sys.stdin)["devices"]
def ver(rt):
    tail = rt.split("iOS-")[-1]
    return [int(p) for p in tail.split("-") if p.isdigit()]
cands = []
for rt, devs in data.items():
    if "iOS" not in rt:
        continue
    for d in devs:
        if d.get("isAvailable") and d["name"].startswith(family):
            cands.append((ver(rt), d["name"], d["udid"]))
cands.sort(key=lambda c: c[0], reverse=True)
for p in prefs:
    for c in cands:
        if c[1] == p:
            print(c[2] + "\t" + c[1]); sys.exit(0)
for c in cands:
    if family == "iPad" and "Pro" in c[1] and "13" in c[1]:
        print(c[2] + "\t" + c[1]); sys.exit(0)
if cands:
    print(cands[0][2] + "\t" + cands[0][1])
' "$1" "$2"
}

capture_device() {
  local udid="$1" label="$2"
  echo "::group::$label ($udid)"
  xcrun simctl boot "$udid" 2>/dev/null || true
  xcrun simctl bootstatus "$udid" -b
  xcrun simctl status_bar "$udid" override --time "9:41" --batteryState charged \
    --batteryLevel 100 --cellularBars 4 --wifiBars 3 2>/dev/null || true
  xcrun simctl install "$udid" "$APP"
  # Warm-up launch: the first launch on a fresh simulator is slow.
  xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE_ID" -MaxDemoMode YES -MaxScreen home >/dev/null
  sleep 12
  for appearance in light dark; do
    xcrun simctl ui "$udid" appearance "$appearance"
    for screen in "${SCREENS[@]}"; do
      xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE_ID" \
        -MaxDemoMode YES -MaxScreen "$screen" >/dev/null
      sleep 7
      xcrun simctl io "$udid" screenshot --type=png "$OUT/${label}-${screen}-${appearance}.png" >/dev/null
      echo "captured ${label}-${screen}-${appearance}"
    done
  done
  # Arabic (RTL) pass on two screens, light only.
  xcrun simctl ui "$udid" appearance light
  for screen in home player player-fail rate-ten; do
    xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE_ID" \
      -MaxDemoMode YES -MaxScreen "$screen" -AppleLanguages "(ar)" -AppleLocale ar_SA >/dev/null
    sleep 7
    xcrun simctl io "$udid" screenshot --type=png "$OUT/${label}-${screen}-ar.png" >/dev/null
    echo "captured ${label}-${screen}-ar"
  done
  xcrun simctl terminate "$udid" "$BUNDLE_ID" 2>/dev/null || true
  xcrun simctl shutdown "$udid" 2>/dev/null || true
  echo "::endgroup::"
}

IFS=$'\t' read -r PHONE PHONE_NAME < <(pick_device "iPhone 17 Pro|iPhone 17|iPhone 16 Pro" "iPhone")
IFS=$'\t' read -r PAD PAD_NAME < <(pick_device "iPad Pro 13-inch (M5)|iPad Pro 13-inch (M4)" "iPad")
echo "iPhone: ${PHONE_NAME:-none} ${PHONE:-}"
echo "iPad:   ${PAD_NAME:-none} ${PAD:-}"

[ -n "${PHONE:-}" ] && capture_device "$PHONE" "iphone"
[ -n "${PAD:-}" ] && capture_device "$PAD" "ipad"

ls -la "$OUT"
count=$(ls "$OUT"/*.png 2>/dev/null | wc -l | tr -d ' ')
echo "screenshots: $count"
[ "$count" -gt 0 ]
