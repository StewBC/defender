#!/usr/bin/env bash
#-----------------------------------------------------------------------------
# defender-web/build.sh
# Self-contained POSIX build for the native Defender WebAssembly port.
#
# Fetches Emscripten into an external cache when it is not already available.
# Honors DEFENDER_EMSDK (existing checkout), DEFENDER_EMSDK_VERSION (pin) and
# DEFENDER_TOOLS (cache directory).
#-----------------------------------------------------------------------------
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/.." && pwd)"
src="$repo/defender-NeXT/src"
dist="$here/dist"

cache="${DEFENDER_TOOLS:-${XDG_CACHE_HOME:-$HOME/.cache}/defender-toolchain}"
emsdk="${DEFENDER_EMSDK:-$cache/emsdk}"
version="${DEFENDER_EMSDK_VERSION:-7.0.0}"
emcc="$emsdk/upstream/emscripten/emcc"

if [ ! -x "$emcc" ]; then
    echo "Emscripten not found; fetching SDK $version into $emsdk"
    mkdir -p "$cache"
    if [ ! -d "$emsdk/.git" ]; then
        git clone --depth 1 https://github.com/emscripten-core/emsdk.git "$emsdk"
    fi
    (
        cd "$emsdk"
        ./emsdk install "$version"
        ./emsdk activate "$version"
    )
fi

# shellcheck disable=SC1090
source "$emsdk/emsdk_env.sh" >/dev/null 2>&1 || true

rm -rf "$dist"
mkdir -p "$dist/assets"

cp "$repo/web/assets/defender-logo.png" "$dist/assets/defender-logo.png"
cp "$repo/web/assets/favicon.png" "$dist/assets/favicon.png"
cp "$repo/web/assets/favicon-180.png" "$dist/assets/favicon-180.png"
cp "$repo/web/assets/favicon.ico" "$dist/assets/favicon.ico"

sources=(
    "$src/blit.c"
    "$src/demo.c"
    "$src/entry.c"
    "$src/front.c"
    "$src/hud.c"
    "$src/intro.c"
    "$src/match.c"
    "$src/player.c"
    "$src/scanner.c"
    "$src/scores.c"
    "$src/text.c"
    "$src/world.c"
    "$here/src/web_gfx.c"
    "$here/src/web_main.c"
    "$here/src/web_audio.c"
    "$here/src/web_wave.c"
)

echo "Building Defender WebAssembly -> $dist"
"$emcc" \
    -O2 -std=gnu11 -DMAXPATHLEN=4096 \
    -I "$src" -I "$here/include" -I "$here/src" \
    -sALLOW_MEMORY_GROWTH=1 \
    -sINITIAL_MEMORY=67108864 \
    -sSTACK_SIZE=1048576 \
    -sFORCE_FILESYSTEM=1 \
    -sEXPORTED_RUNTIME_METHODS=FS \
    -sENVIRONMENT=web \
    -sEXIT_RUNTIME=0 \
    --preload-file "$src/sounds@sounds" \
    --shell-file "$here/shell.html" \
    -o "$dist/index.html" \
    "${sources[@]}"

echo "Built $dist"
ls -lh "$dist"
