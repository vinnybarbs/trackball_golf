#!/bin/bash
# Batocera port launcher for Trackball Golf.
# Lives at /userdata/roms/ports/TrackballGolf.sh with the game in
# /userdata/roms/ports/TrackballGolf/.
HERE="$(cd "$(dirname "$0")" && pwd)"
GAME_DIR="$HERE/TrackballGolf"

# Keep settings (trackball sensitivity etc.) with the other Batocera saves.
export XDG_DATA_HOME=/userdata/saves/ports/TrackballGolf
mkdir -p "$XDG_DATA_HOME"

cd "$GAME_DIR" || exit 1
chmod +x ./TrackballGolf.x86_64 2>/dev/null
exec ./TrackballGolf.x86_64 --fullscreen --rendering-driver opengl3 "$@"
