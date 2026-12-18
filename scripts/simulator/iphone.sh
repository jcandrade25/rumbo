#!/bin/bash
# Pictures of every screen of the app on a simulated iPhone: bash scripts/simulator/iphone.sh out/iphone
# Build it first, as .github/workflows/app.yml does.
set -u
cd "$(dirname "$0")/../.." || exit 2
OUT="${1:-build/iphone}"; mkdir -p "$OUT"
. scripts/simulator/common.sh

new_iphone
appearance dark
open_app map; until_wrote "MAP phone drawn" 90 || miss; sleep 8; shot internal map-night
appearance light; sleep 12; shot internal map-day
for stage in card fuel; do open_app $stage; until_wrote "MAP phone drawn" 60; sleep 12; shot internal $stage; done
# The cursor stops next to a mark: it snaps to it once and says what it is.
open_app snap; until_wrote "SNAP phone" 60 || miss; sleep 3; shot internal snap
[ "$(wrote_times 'SNAP phone')" = 1 ] || { say "the phone snapped $(wrote_times 'SNAP phone') times"; miss; }
appearance dark
for stage in places trips search settings; do open_app $stage; sleep 9; shot internal $stage; done
open_app choose; until_wrote "DEMO choosing" 90 || miss; sleep 9; shot internal choose
# A trip at several of its moments: just out, near the first turns, along the way.
for ahead in 0 700 1500 2600; do
  open_app drive -RumboAhead $ahead; until_wrote "DEMO driving" 90 || miss; sleep 10; shot internal drive-$ahead; sleep 9; shot internal drive-$ahead-later
done
appearance light; sleep 10; shot internal drive-day
appearance dark
# A trip of many hours, with its long numbers. It is a rehearsal, as the one of Ajustes.
open_app choose -RumboFar YES; until_wrote "DEMO choosing" 90 || miss; sleep 9; shot internal far-choose
open_app drive -RumboFar YES -rehearses YES; until_wrote "DEMO driving" 90 || miss; sleep 1; shot internal far-notice; sleep 9; shot internal far
# Off the route: the first time without a connection, and then with another route.
open_app astray; until_wrote LOST 120 || miss; sleep 1; shot internal astray-notice; sleep 5; shot internal astray
until_wrote REROUTED 60 || miss; sleep 5; shot internal rerouted
open_app island; until_wrote REFUSED 60 || miss; shot internal notice
open_app arrive; until_wrote ARRIVED 90 || miss; sleep 4; shot internal arrived
# Before there is a position, without the permission for it, and the first time of all, when iOS asks.
allow() {
  twice 120 xcrun simctl privacy "$UDID" "$1" location "$BUNDLE"
  open_app nowhere; until_wrote "MAP phone drawn" 60; sleep 6; shot internal "$2"
}
allow grant nowhere; allow revoke refused; allow reset first
done_all
