#!/usr/bin/env bash
# Times the picture screens three ways (see picture_timing.gd): a first run
# with no saved pictures, then a new launch with them, each opening every
# screen twice, then the title screen's worst frame over TITLE seconds with
# the pictures saved and with none. Appends to LOG. Needs a gallery to browse
# at URL.
#   tools/shots/picture_timing.sh LOG LABEL URL
set -euo pipefail
cd "$(dirname "$0")/../.."
LOG=$1
LABEL=$2
URL=$3
GODOT=tools/godot/Godot_v4.7.2-stable_linux.x86_64
PROFILE=$PWD/build/creations/timing
rm -rf -- "$PROFILE"
mkdir -p "$PROFILE"
run() {
	DISPLAY=:0 XDG_DATA_HOME=$PROFILE timeout 900 "$GODOT" --windowed --path . res://tools/shots/picture_timing.tscn -- "$LOG" "$@" --gallery-url "$URL" 2>&1 | grep -E "TIMING|ERROR|SCRIPT" || true
}
run seed --seed
run "$LABEL first" --forget
run "$LABEL saved" --shots /srv/downloads/temp/debug/snapracers/picture-cards
run "$LABEL saved" --title "${TITLE:-10}"
run "$LABEL first" --forget --title "${TITLE:-10}"
rm -rf -- "$PROFILE"
