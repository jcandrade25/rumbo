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
      rm -f "$first"
    done
  done
  fail "the car's screen stayed black"
}
tap() { echo "$1 $2" >&3; sleep "${3:-2}"; } # across and down, from 0 to 1, and how long to wait after it
# Where something is on the car's screen now (car-library.m writes it): "icons" or "words", and which one.
place() { grep -m1 -E "^[0-9.]+ [0-9.]+ $2$" "/tmp/car-$1.txt" 2>/dev/null | awk '{print $1, $2}'; }
# Touches some words of Apple's cards once they are there, and waits: tap_on "Ir" 3
tap_on() {
  local where
  for _ in $(seq 20); do
    where=$(place words "$1")
    [ -n "$where" ] && { tap $where "${2:-2}"; return; }
    sleep 1
  done
  say "the car has nothing that says \"$1\""
  miss
}
# Opens the app on the car from its icon, if it is not in front there: CarPlay starts it by itself, but behind the icons.
open_in_car() {
  local where
  for _ in $(seq 8); do wrote "CAR connected" && break; sleep 1; done
  sleep 1; wrote "MAP car awake" && return
  for _ in 1 2 3 4; do
    where=$(place icons Rumbo)
    if [ -n "$where" ]; then
      tap $where 1
      until_wrote "MAP car awake" 15 && return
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
xcrun simctl spawn "$UDID" log stream --level info --style compact --predicate '(process == "CarPlay" AND subsystem == "com.apple.CarPlayApp") OR process == "CarPlayTemplateUIHost" OR (process == "Rumbo" AND messageType >= 16)' > "$OUT/carplay.log" 2>&1 &
sleep 5
connect_car
say "the car is connected"
for _ in $(seq 20); do [ -n "$(place icons Rumbo)" ] && break; sleep 3; done
say "its icon is at $(place icons Rumbo)"
shot external icons

# Each time from a fresh start: the stage, what the app writes when it is there, how long to wait then, and what to open
# it with. The car has its own look, apart from the one of the iPhone, so the day is asked for in Ajustes.
moment() {
  local stage="$1" ready="$2" wait="$3"; shift 3
  open_app "$stage" "$@"
  open_in_car
  until_wrote "$ready" 90 || miss
  sleep "$wait"
}
# At the bottom of the side, over the map, and on top of a list.
[ "$XCODE" -lt 27 ] && icons="0.066 0.89" pan="0.945 0.358" back="0.178 0.092" || icons="0.037 0.945" pan="0.969 0.677" back="0.098 0.046"
moment map "MAP car drawn" 6; shot external map-night
tap $pan 4; shot external pan; tap_on Listo 3; shot external pan-over
# With a finger: the map goes as far as it does, and two quick touches bring it nearer.
moment map "MAP car drawn" 6; echo "0.6 0.6 0.35 0.35 0.5" >&3; sleep 5; shot external finger-drags
moment map "MAP car drawn" 6; printf '0.5 0.5\n0.5 0.5\n' >&3; sleep 5; shot external finger-twice
moment map "MAP car drawn" 6 -look day; shot external map-day
moment places "MAP car drawn" 10; shot external places
moment fuel "MAP car drawn" 14; shot external near
# Mover open with the cursor next to a mark: it snaps to it, says what it is and offers Ir; Listo takes all that away.
moment snap "SNAP car" 4; shot external snap
[ -n "$(place words Ir)" ] || { say "the car has no Ir while snapped"; miss; }
tap_on Listo 3; shot external snap-over
[ -z "$(place words Ir)" ] || { say "Ir stayed after Listo"; miss; }
moment sea "MAP car" 20; shot external nothing-near
moment nowhere "MAP car" 10; shot external nowhere
moment search "MAP car drawn" 10; shot external search
moment choose "DEMO choosing" 8; shot external choose
for ahead in 0 700 2600; do
  moment drive "DEMO driving" 8 -RumboAhead $ahead; shot external drive-$ahead
  sleep 9; shot external drive-$ahead-later
done
moment drive "DEMO driving" 8 -RumboAhead 2600 -look day; shot external drive-day
# A trip of many hours, with its long numbers. It is a rehearsal, as the one of Ajustes.
moment choose "DEMO choosing" 8 -RumboFar YES; shot external far-choose
moment drive "DEMO driving" 8 -RumboFar YES -rehearses YES; shot external far
moment arrive ARRIVED 2; shot external arrived
sleep 14; shot external after # nobody touched it: it is back at the map

# Off the route: the first time without a connection, and then with another route.
moment astray LOST 1; shot external astray-notice 1 6; sleep 5; shot external astray
until_wrote REROUTED 60 || miss; sleep 5; shot external rerouted

# Something that went wrong. It leaves by itself after 6 s.
moment island REFUSED 1; shot external notice 1 6

# A trip ended by hand.
moment drive "DEMO driving" 4 -RumboAhead 700
tap_on Terminar 4; shot external ended
wrote "TRIP ends by hand" || miss

# A whole trip with nothing but touches: home from the list, the way there, another app in front for a while, a look at the
# way to some fuel, the arrival.
moment places "MAP car drawn" 10
tap_on "row 1" 1; until_wrote ROUTES 60 || miss; sleep 5; shot external trip-routes
tap_on Ir 1; until_wrote "TRIP starts" 20 || miss; sleep 8; shot external trip-starts
sleep 15; shot external trip-goes
tap $icons 8; shot external trip-behind
until_wrote "MAP car asleep" 5 || miss
tap $(place icons Rumbo) 8; shot external trip-back
tap_on Lugares 3; shot external trip-places
tap_on "row 1" 10; shot external trip-fuel
tap_on "row 1" 10; shot external trip-other
tap_on Cancelar 4; shot external trip-on
until_wrote ARRIVED 400 || miss; sleep 1; shot external trip-arrived 1 6
# The message of the arrival leaves by itself after 10 s, and on a slow Mac the picture alone may take that long.
if [ -n "$(place words Listo)" ]; then tap_on Listo 4; else say "the message of the arrival left before the touch"; fi
shot external trip-after

# The turn changes under a list, under the way to another place, and with another app in front: back at the map, the card has
# all the words of the new one.
for over in list routes icons; do
  moment drive "DEMO driving" 2 -RumboAhead $([ $over = routes ] && echo 2600 || echo 700)
  case $over in
    list) tap_on Lugares 1 ;;
    routes) tap_on Lugares 3; tap_on "row 1" 6; tap_on "row 1" 1; until_wrote ROUTES 30 || miss ;;
    icons) tap $icons 1 ;;
  esac
  before=$(wrote_times " TURN ")
  for _ in $(seq 90); do [ "$(wrote_times " TURN ")" -gt "$before" ] && break; sleep 1; done
  [ "$(wrote_times " TURN ")" -gt "$before" ] || { say "the turn did not change under the $over"; miss; }
  sleep 3
  case $over in
    list) tap $back 5 ;;
    routes) shot external turned-routes; tap_on Cancelar 5 ;;
    icons) tap $(place icons Rumbo) 5 ;;
  esac
  shot external turned-under-$over
done

# What draws Apple's cards is a program apart: when it falls the car goes back to its icons.
fell=$(grep -ac "CarPlayTemplateUIHost.*Terminating app" "$OUT/carplay.log")
[ "$fell" = 0 ] || { say "CarPlay itself fell $fell times: look for \"Terminating app\" in carplay.log"; miss; }
done_all
