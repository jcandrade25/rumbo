#!/bin/bash
# Pictures of every screen of the app on a simulated iPhone: bash scripts/simulator/screens.sh out/iphone
# Build it first, as .github/workflows/app.yml does.
set -u
cd "$(dirname "$0")/../.." || exit 2
OUT="${1:-build/iphone}"; mkdir -p "$OUT"
. scripts/simulator/common.sh
MISSED=0
miss() { MISSED=$((MISSED + 1)); }

new_iphone
appearance dark
open_app map; until_wrote "MAP phone drawn" 90 || miss; sleep 8; shot internal map-night
appearance light; sleep 12; shot internal map-day
for stage in card fuel; do open_app $stage; until_wrote "MAP phone drawn" 60; sleep 12; shot internal $stage; done
appearance dark
for stage in places trips search settings; do open_app $stage; sleep 9; shot internal $stage; done
open_app choose; until_wrote "DEMO choosing" 90 || miss; sleep 9; shot internal choose
# A trip at several of its moments: just out, near the first turns, along the way.
for ahead in 0 700 1500 2600; do
  open_app drive -RumboAhead $ahead; until_wrote "DEMO driving" 90 || miss; sleep 10; shot internal drive-$ahead; sleep 9; shot internal drive-$ahead-later
done
appearance light; sleep 10; shot internal drive-day
appearance dark
open_app arrive; until_wrote ARRIVED 90 || miss; sleep 4; shot internal arrived
[ "$MISSED" = 0 ] || fail "$MISSED screens did not get where they had to"
say "OK"
