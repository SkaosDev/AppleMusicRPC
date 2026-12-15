#!/bin/bash
# Builds MusicRPC.app into build/. With --install, also copies it to ~/Applications and starts it.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

APP="build/MusicRPC.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN_DIR/MusicRPC" "$APP/Contents/MacOS/MusicRPC"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Ad hoc signature: enough to run on this Mac.
codesign --force --sign - "$APP"
echo "Construit : $APP"

if [[ "${1:-}" == "--install" ]]; then
    DEST="$HOME/Applications"
    mkdir -p "$DEST"
    pkill -x MusicRPC 2>/dev/null && sleep 1 || true
    rm -rf "$DEST/MusicRPC.app"
    cp -R "$APP" "$DEST/"
    open "$DEST/MusicRPC.app"
    echo "Installé et lancé : $DEST/MusicRPC.app"
fi
