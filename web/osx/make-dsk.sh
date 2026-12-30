#!/bin/sh
# Build web/osx/Defender-OSX.dmg on macOS from the committed PPC 10.4 app.
# The image is a raw HFS+ volume named Defender containing Defender.app.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
image="$here/Defender-OSX.dmg"
app="$here/Defender.app"
mountpoint="/Volumes/Defender"

if [ ! -d "$app" ]; then
    echo "missing $app" >&2
    exit 1
fi

hdiutil detach "$mountpoint" >/dev/null 2>&1 || true
rm -f "$image"
# -layout NONE creates a flat sector image with no partition map. The .dmg
# extension is deliberate: DiskImages recognises the raw HFS+ contents, so
# Mac OS X 10.4 users can mount the image by double-clicking it.
hdiutil create -size 12m -fs HFS+ -volname Defender -layout NONE "$image"
hdiutil attach -nobrowse "$image"
cp -Rp "$app" "$mountpoint/"
cat > "$mountpoint/ReadMe.txt" <<'EOF'
Defender for Mac OS X 10.4 (PowerPC compatibility build)
Double-click Defender.app in this disk to start the game.

Press 1 or 2 to start during the introduction.
Up / Down arrows climb and dive, Left Command thrusts, Left Shift fires,
Left Control reverses, Left Option detonates a smart bomb, and Z jumps into hyperspace.
Use Up / Down arrows to choose initials and Left Shift to confirm each letter.
Close the game window to quit.
EOF
hdiutil detach "$mountpoint"
ls -l "$image"
