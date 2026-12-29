#!/bin/sh
# Unit tests, then a build of the example and a picture of each of its screens (needs a display).
set -e
ENGINE=$(cd "$(dirname "$0")/.." && pwd)
OUT=$ENGINE/build/tests
mkdir -p "$OUT/units"
SDLPAS=$ENGINE/third_party/sdl3-pascal
SO=$(ls /usr/lib/*-linux-gnu/libSDL3.so.0 | head -1)
ln -sf "$SO" "$OUT/units/libSDL3.so"
${FPC:-fpc} -Criot -gl -ve0 -l- -Fu"$SDLPAS" -Fi"$SDLPAS" -Fu"$ENGINE/src" -FU"$OUT/units" -FE"$OUT" \
  -Fl"$OUT/units" "$ENGINE/tests/tests.lpr"
"$OUT/tests"

"$ENGINE/tools/build.sh" "$ENGINE/examples/demo"
BIN=$ENGINE/examples/demo/build/desktop/mkdemo
MG_SHOT="$OUT/menu.bmp" MG_NOSPLASH=1 timeout 20 "$BIN"
MG_SHOT="$OUT/splash.bmp" MG_SHOT_MS=1000 timeout 20 "$BIN"
for N in 1 2 3; do
  MKDEMO_START=$N MG_NOSPLASH=1 MG_SHOT="$OUT/game$N.bmp" MG_SHOT_MS=2500 timeout 20 "$BIN"
done
# every screen shape
for SIZE in 640x360 640x480 360x640 480x640; do
  for N in 1 2 3; do
    MKDEMO_SIZE=$SIZE MKDEMO_START=$N MG_NOSPLASH=1 MG_SHOT="$OUT/$SIZE-$N.bmp" timeout 20 "$BIN"
  done
  MKDEMO_SIZE=$SIZE MG_NOSPLASH=1 MG_SHOT="$OUT/$SIZE-0.bmp" timeout 20 "$BIN"
done
ls "$OUT"/*.bmp
