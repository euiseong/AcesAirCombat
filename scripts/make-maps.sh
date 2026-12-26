#!/bin/bash
# Makes the maps in Resources/Maps again from the measurements. Only needed after a change to Sources/MapMaker or to the
# regions. Fetches about 520 MB into .build/terrain the first time. See Resources/Maps/SOURCES.md for the terms.
# Usage: scripts/make-maps.sh [region ...]   (after scripts/build.sh)
set -euo pipefail
cd "$(dirname "$0")/.."
data=.build/terrain
python3 scripts/fetch-terrain.py "$data"

regions=("$@")
if [ ${#regions[@]} -eq 0 ]; then
    regions=(normandy ardennes ruhr harz rabaul marianas okinawa leyte kanto yalu suwon hanoi thanhHoa)
fi
# Each takes one core most of the time and up to 2 GB.
printf '%s\n' "${regions[@]}" | xargs -P 3 -I{} .build/release/MapMaker "$data" Resources/Maps {}
