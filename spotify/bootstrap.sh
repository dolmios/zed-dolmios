#!/bin/bash
#
# Builds the Spotify player's AppleScript helper into build/SpotifyCtl.app.
# The helper is a background-only app bundle (Info.plist sets LSBackgroundOnly), so its
# calls to Spotify never add a Dock icon the way plain osascript does.
#
# Usage:  ./bootstrap.sh     (needs swiftc from the Xcode command line tools)
#
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP="$DIR/build/SpotifyCtl.app/Contents"

mkdir -p "$APP/MacOS"
cp "$DIR/Info.plist" "$APP/Info.plist"
swiftc -O -o "$APP/MacOS/spotifyctl" "$DIR/spotifyctl.swift"
echo "OK built $APP/MacOS/spotifyctl"
