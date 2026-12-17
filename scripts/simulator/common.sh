# Shared by iphone.sh and car.sh, which read it from the folder of the project. bash 3.2, the one a Mac has.

APP=build/Build/Products/Debug-iphonesimulator/Rumbo.app
[ -d "$APP" ] || { echo "No app in $APP: build it first" >&2; exit 2; }
BUNDLE=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")
XCODE=$(xcodebuild -version | sed -nE '1s/^Xcode ([0-9]+).*/\1/p')
UDID=; DATA=

say() { echo "$(date +%H:%M:%S) $*"; }
fail() { say "FAIL: $*"; exit 1; }
MISSED=0
miss() { MISSED=$((MISSED + 1)); } # a screen that did not get where it had to; the others still get their pictures
done_all() {
  ls "$HOME/Library/Logs/DiagnosticReports"/Rumbo* >/dev/null 2>&1 && { say "the app fell: its report is with the pictures"; miss; }
  [ "$MISSED" = 0 ] || fail "$MISSED things went wrong"
  say "OK"
}
# A command that hangs takes the whole run with it, pictures included, so every one has a limit in seconds.
most() {
  python3 -c '
import subprocess, sys
command = subprocess.Popen(sys.argv[2:])
try:
    sys.exit(command.wait(int(sys.argv[1])))
except subprocess.TimeoutExpired:
    command.kill()
    print("no answer in", sys.argv[1], "s:", *sys.argv[2:6], file=sys.stderr)
    sys.exit(142)' "$@"
}
twice() { most "$@" || most "$@"; } # a slow Mac may not answer the first time

if [ "$XCODE" -ge 27 ]; then
  # The IPA of the iPhone is built with Xcode 26, and iOS treats an app by the SDK it was built with.
  for file in "$APP/Rumbo" "$APP"/*.dylib; do
    [ -f "$file" ] || continue
    xcrun vtool -set-build-version iossim 26.0 26.5 -replace -output "$file.new" "$file" && mv "$file.new" "$file" && chmod +x "$file"
    codesign -f -s - "$file"
  done
  codesign -f -s - --preserve-metadata=entitlements "$APP"
fi

# The newest iPhone Pro that the newest iOS of this Mac runs, made from scratch, with the app in it.
new_iphone() {
  local found=
  for _ in 1 2 3; do
    found=$(most 120 xcrun simctl list runtimes -j | python3 -c '
import json, re, sys
pros = [([int(n) for n in r["version"].split(".")], int(m[1]), r["version"], d["identifier"])
        for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and r["platform"] == "iOS"
        for d in r["supportedDeviceTypes"] for m in [re.fullmatch(r"iPhone (\d+) Pro", d["name"])] if m]
print(*max(pros)[2:])' 2>/dev/null) && break
    sleep 10
  done
  [ -n "$found" ] || { most 60 xcrun simctl list runtimes; fail "this Mac has no iPhone Pro to simulate"; }
  UDID=$(twice 120 xcrun simctl create Trial "${found#* }") || fail "the iPhone could not be made"
  # In Spanish from its first start, and with it the words that Apple puts in the car.
  local settings="$HOME/Library/Developer/CoreSimulator/Devices/$UDID/data/Library/Preferences/.GlobalPreferences.plist"
  mkdir -p "$(dirname "$settings")"
  plutil -create binary1 "$settings"; plutil -insert AppleLanguages -json '["es-CO"]' "$settings"; plutil -insert AppleLocale -string es_CO "$settings"
  caffeinate -dimsu -t 3400 >/dev/null 2>&1 &
  most 420 xcrun simctl boot "$UDID"; most 420 xcrun simctl bootstatus "$UDID" -b | tail -1
  twice 420 xcrun simctl install "$UDID" "$APP" || fail "the app did not install"
  twice 120 xcrun simctl privacy "$UDID" grant location "$BUNDLE"
  most 60 xcrun simctl status_bar "$UDID" override --batteryState discharging --batteryLevel 100 --cellularBars 4 --wifiBars 3
  # The keyboard would show its lesson on sliding instead of its keys.
  most 60 xcrun simctl spawn "$UDID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
  DATA=$(twice 60 xcrun simctl get_app_container "$UDID" "$BUNDLE" data)
  say "the iPhone is on: iOS ${found/ com.apple.CoreSimulator.SimDeviceType./, }, Xcode $XCODE"
}

# What the app has written since it was opened (App/Diagnostics.swift).
wrote() { grep -q -- "$1" "$DATA/Documents/diagnostics.log" 2>/dev/null; }
wrote_times() { grep -c -- "$1" "$DATA/Documents/diagnostics.log" 2>/dev/null; }
# Waits until it writes something, for some seconds.
until_wrote() {
  for _ in $(seq "$2"); do wrote "$1" && return; sleep 1; done
  say "the app never wrote \"$1\""
  return 1
}
# Opens the app in one of its stages (App/Demo.swift). Closed with `terminate`, CarPlay would open it again by itself and
# without its stage; that may still happen, so it is checked.
open_app() {
  local stage="$1"; shift
  for _ in 1 2 3; do
    [ -f "$DATA/Documents/diagnostics.log" ] && cat "$DATA/Documents/diagnostics.log" >> "$OUT/diagnostics.log" && rm -f "$DATA/Documents/diagnostics.log"
    twice 120 xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" -RumboDemo "$stage" "$@" || fail "the app did not open"
    until_wrote "STAGE $stage" 20 && return
  done
  fail "the app never got to $stage"
}
appearance() { most 60 xcrun simctl ui "$UDID" appearance "$1"; }

shot() { # external (the car) or internal (the iPhone), a name, how many tries and how long for each; prints the file
  local file; file="$OUT/$(date +%H%M%S)-$2.png"
  for _ in $(seq "${3:-6}"); do # a busy Mac misses some, and then it does not answer at all
    most "${4:-20}" xcrun simctl io "$UDID" screenshot --display="$1" "$file" >/dev/null 2>&1 && break
    rm -f "$file"
  done
  echo "$file"
}

finish() { # runs at the end, however it ends
  kill $(jobs -p) 2>/dev/null
  [ -n "$DATA" ] && cat "$DATA/Documents/diagnostics.log" >> "$OUT/diagnostics.log" 2>/dev/null
  cp "$HOME/Library/Logs/DiagnosticReports"/Rumbo* "$OUT"/ 2>/dev/null
  [ -n "$UDID" ] || return
  most 90 xcrun simctl shutdown "$UDID" >/dev/null 2>&1; most 90 xcrun simctl delete "$UDID" >/dev/null 2>&1
}
trap finish EXIT
