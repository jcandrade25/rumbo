#!/bin/bash
# Pictures of the app on the screen of a simulated car: bash scripts/simulator/car.sh out/car
# Build it first, as .github/workflows/app.yml does. Xcode 26 or 27; it opens no window.
set -u
cd "$(dirname "$0")/../.." || exit 2
OUT="${1:-build/car}"; mkdir -p "$OUT"
. scripts/simulator/common.sh

screen() { most 60 xcrun simctl io "$UDID" screenConfig --display=2 "$@"; }
# Plugs the car in and waits for its picture. What kind of screen it is goes in a file that iOS reads when the screen
# turns on and again some seconds later, so it stays until there is a picture. The steps are the ones that
# tddworks/baguette (Apache-2.0) found and wrote down.
connect_car() {
  local file="$HOME/Library/Developer/CoreSimulator/Devices/$UDID/data/Library/Application Support/Simulator/extended_display.plist"
  local session= try first width=720
  # iOS 26 takes the screen of an 800x480 car, two pixels to a point. iOS 27 only draws one of 720x480, one to one.
  [ "$XCODE" -lt 27 ] && width=800
  mkdir -p "$(dirname "$file")"
  plutil -create xml1 "$file"
  plutil -insert stark -bool true "$file"; plutil -insert hasTouchScreen -bool true "$file"
  plutil -insert width -integer "$width" "$file"; plutil -insert height -integer 480 "$file"
  [ "$XCODE" -lt 27 ] && plutil -insert scale -float 2 "$file"
  for try in 1 2 3; do
    if [ "$try" -gt 1 ]; then
      say "the car's screen is black; the car and CarPlay start again"
      kill "$session"; screen power off; sleep 5
    fi
    [ "$XCODE" -lt 27 ] && screen geometry 800x480@2
    screen power on
    build/car-session "$UDID" "$(xcode-select -p)" <&3 & session=$! # stays while the car is connected
    [ "$try" -gt 1 ] && { sleep 20; pkill -9 -f 'RuntimeRoot/.*/CarPlay.app/CarPlay'; }
    for _ in $(seq 30); do
      sleep 3; first=$(shot external start)
      [ "$(stat -f %z "$first" 2>/dev/null || echo 0)" -gt 100000 ] && rm -f "$file" && return # black is a small file
    done
  done
  fail "the car's screen stayed black"
}
tap() { echo "$1 $2" >&3; sleep "${3:-2}"; } # across and down, from 0 to 1, and how long to wait after it
icon() { grep -aoE "car-library: icon Rumbo at [0-9.]+ [0-9.]+" "$OUT/carplay.log" | tail -1 | awk '{print $5, $6}'; }
# Opens the app on the car from its icon. If it was in front there before, CarPlay opens it by itself.
open_in_car() {
  local where
  for _ in $(seq 8); do wrote "CAR connected" && return; sleep 1; done
  for _ in 1 2 3 4; do
    where=$(icon)
    if [ -n "$where" ]; then
      tap $where 6
      until_wrote "CAR connected" 12 && return
    fi
    tap 0.95 0.5 4 # another page of icons
  done
  shot external lost
  fail "the app did not open in the car"
}

xcrun clang -fobjc-arc -framework Foundation -o build/car-session scripts/simulator/car-session.m || exit 2
xcrun -sdk iphonesimulator clang -arch "$(uname -m)" -mios-simulator-version-min=26.0 -dynamiclib \
  -framework Foundation -o build/car-library.dylib scripts/simulator/car-library.m || exit 2
codesign -v build/car-library.dylib 2>/dev/null || codesign -f -s - build/car-library.dylib
rm -f build/touches; mkfifo build/touches; exec 3<>build/touches

new_iphone
appearance dark
most 60 xcrun simctl spawn "$UDID" launchctl setenv DYLD_INSERT_LIBRARIES "$PWD/build/car-library.dylib"
xcrun simctl spawn "$UDID" log stream --level info --style compact --predicate 'eventMessage CONTAINS "car-library" OR (process == "CarPlay" AND subsystem == "com.apple.CarPlayApp") OR process == "CarPlayTemplateUIHost" OR (process == "Rumbo" AND messageType >= 16)' > "$OUT/carplay.log" 2>&1 &
sleep 5
connect_car
say "the car is connected"
for _ in $(seq 20); do [ -n "$(icon)" ] && break; sleep 3; done
say "its icon is at $(icon)"
shot external icons

open_app map; until_wrote "MAP phone drawn" 60
open_in_car
until_wrote "MAP car drawn" 60 || miss; sleep 6; shot external map-night
appearance light; sleep 10; shot external map-day; appearance dark

# The rest of the app, each time from a fresh start: the stage, what it writes when it is there, and how long to wait.
moment() {
  local stage="$1" ready="$2" wait="$3"; shift 3
  open_app "$stage" "$@"
  open_in_car
  until_wrote "$ready" 90 || miss
  sleep "$wait"
}
moment places "CAR connected" 10; shot external places
moment fuel "CAR connected" 14; shot external near
moment search "CAR connected" 10; shot external search
moment choose "DEMO choosing" 8; shot external choose
for ahead in 0 700 2600; do
  moment drive "DEMO driving" 8 -RumboAhead $ahead; shot external drive-$ahead
  sleep 9; shot external drive-$ahead-later
done
appearance light; sleep 10; shot external drive-day; appearance dark
moment arrive ARRIVED 3; shot external arrived
sleep 14; shot external after # nobody touched it: it is back at the map
# What draws Apple's cards is a program apart: when it falls the car goes back to its icons.
fell=$(grep -ac "CarPlayTemplateUIHost.*Terminating app" "$OUT/carplay.log")
[ "$fell" = 0 ] || { say "CarPlay itself fell $fell times: look for \"Terminating app\" in carplay.log"; miss; }
done_all
