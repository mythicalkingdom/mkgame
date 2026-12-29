#!/bin/sh
# Build a game that uses mkgame.
#   build.sh GAMEDIR [desktop|run|windows|android|install]
#     desktop  GAMEDIR/build/desktop/NAME          (default)
#     run      build for the desktop and start it
#     windows  GAMEDIR/build/NAME-VERSION-win64.zip (and the same files in build/windows/NAME)
#     android  GAMEDIR/build/NAME-debug.apk
#     install  android, then install and start it on the connected phone or emulator
# A game folder holds game.conf, src/game.pas (unit "game" with procedure RunGame), and optionally
# assets/ (BMP, WAV ...) and icon.png.
# Paths can be overridden with FPC, FPC_ANDROID, FPC_ANDROID_UNITS, ANDROID_CROSS_BIN, ANDROID_HOME, NDK_ROOT,
# FPC_WIN64, WIN64_UNITS.
set -e
ENGINE=$(cd "$(dirname "$0")/.." && pwd)
[ -n "$1" ] && [ -f "$1/game.conf" ] || { echo "usage: $0 GAMEDIR [desktop|run|windows|android|install]   (GAMEDIR holds game.conf)"; exit 1; }
GAME=$(cd "$1" && pwd)
WHAT=${2:-desktop}

NAME=game
TITLE=Game
APP_ID=com.example.game
ORIENTATION=landscape
SCREEN=wide
VERSION=0.1
VERSION_CODE=1
. "$GAME/game.conf"

SDLPAS=$ENGINE/third_party/sdl3-pascal
B=$GAME/build
GEN=$B/gen
mkdir -p "$GEN"

DEFS=
case $SCREEN in wide) ;; classic) DEFS=-dMG_CLASSIC ;; *) echo "game.conf: SCREEN is wide (16:9) or classic (4:3)"; exit 1 ;; esac
case $ORIENTATION in landscape) ;; portrait) DEFS="$DEFS -dMG_PORTRAIT" ;; *) echo "game.conf: ORIENTATION is landscape or portrait"; exit 1 ;; esac

# the program around the game, for the desktop systems
launcher() {
  cat > "$GEN/launcher.pas" <<PAS
program launcher;
{\$mode objfpc}{\$H+}
uses
  {\$ifdef unix}cthreads,{\$endif}
  game;
begin
  RunGame;
end.
PAS
}

case $WHAT in
desktop|run)
  OUT=$B/desktop
  mkdir -p "$OUT/units"
  # the linker wants the name libSDL3.so; without the -dev package only libSDL3.so.0 is installed
  SO=$(ls /usr/lib/*-linux-gnu/libSDL3.so.0 2>/dev/null | head -1)
  [ -n "$SO" ] || { echo "SDL3 not found: sudo apt install libsdl3-0"; exit 1; }
  ln -sf "$SO" "$OUT/units/libSDL3.so"
  launcher
  # -B: a changed SCREEN or ORIENTATION must reach units already compiled
  ${FPC:-fpc} -B $DEFS -O2 -XX -CX -ve0 -l- -Fu"$SDLPAS" -Fi"$SDLPAS" -Fu"$ENGINE/src" -Fu"$GAME/src" \
    -FU"$OUT/units" -FE"$OUT" -o"$NAME" -Fl"$OUT/units" "$GEN/launcher.pas"
  [ -d "$GAME/assets" ] && ln -sfn "$GAME/assets" "$OUT/assets"
  echo "built $OUT/$NAME"
  [ "$WHAT" = run ] && exec "$OUT/$NAME"
  exit 0
  ;;
windows)
  # cross-compiled from Linux: ppcrossx64 and the win64 RTL (both from fpcupdeluxe) and mingw-w64 binutils
  FPC_WIN64=${FPC_WIN64:-$HOME/fpcupdeluxe/fpc/bin/x86_64-linux/ppcrossx64}
  WIN64_UNITS=${WIN64_UNITS:-$HOME/fpcupdeluxe/fpcsrc/rtl/units/x86_64-win64}
  [ -x "$FPC_WIN64" ] && [ -d "$WIN64_UNITS" ] || { echo "no win64 cross compiler: build it in fpcupdeluxe (win64-x86_64)"; exit 1; }
  command -v x86_64-w64-mingw32-ld >/dev/null || { echo "sudo apt install binutils-mingw-w64-x86-64"; exit 1; }
  OUT=$B/windows/$NAME
  rm -rf "$B/windows"
  mkdir -p "$OUT" "$B/windows/units"
  launcher
  # -n: no Linux unit paths from fpc.cfg.  -WG: a window program, with no console behind it
  "$FPC_WIN64" -n -B $DEFS -Twin64 -Px86_64 -WG -O2 -XX -CX -Xs -ve0 -l- -XPx86_64-w64-mingw32- \
    -Fu"$WIN64_UNITS" -Fu"$SDLPAS" -Fi"$SDLPAS" -Fu"$ENGINE/src" -Fu"$GAME/src" \
    -FU"$B/windows/units" -FE"$OUT" -o"$NAME.exe" "$GEN/launcher.pas"
  cp "$ENGINE/third_party/sdl3-windows/SDL3.dll" "$OUT/"
  cp "$ENGINE/third_party/sdl3-windows/LICENSE.txt" "$OUT/SDL3-LICENSE.txt"
  cp "$ENGINE/third_party/terminus-font/OFL.txt" "$OUT/FONT-LICENSE.txt"
  [ -f "$GAME/LICENSE" ] && cp "$GAME/LICENSE" "$OUT/LICENSE.txt"
  [ -d "$GAME/assets" ] && cp -rL "$GAME/assets" "$OUT/assets"
  ZIP=$B/$NAME-$VERSION-win64.zip
  rm -f "$ZIP"
  (cd "$B/windows" && zip -q -r "$ZIP" "$NAME")
  echo "built $ZIP"
  exit 0
  ;;
android|install) ;;
*) echo "unknown target: $WHAT"; exit 1 ;;
esac

FPC_ANDROID=${FPC_ANDROID:-$HOME/fpcupdeluxe/fpc/bin/x86_64-linux/fpc}
UNITS=${FPC_ANDROID_UNITS:-$HOME/fpcupdeluxe/fpc/units}
CROSS=${ANDROID_CROSS_BIN:-$HOME/fpcupdeluxe/cross/bin/all-android}
ANDROID_HOME=${ANDROID_HOME:-$HOME/Android/Sdk}
NDK_ROOT=${NDK_ROOT:-$ANDROID_HOME/ndk/22.1.7171670}
NDKLIB=$NDK_ROOT/toolchains/llvm/prebuilt/linux-x86_64/sysroot/usr/lib
AAR=$(ls "$ENGINE"/third_party/sdl3-android/SDL3-*.aar)

# a fresh Gradle project from the engine's template (Gradle's own caches are kept)
P=$B/android
APP=$P/app
rm -rf "$APP/src" "$APP/libs" "$B/aar"
mkdir -p "$APP/src/main" "$APP/libs" "$B/aar"
cp -r "$ENGINE/android/gradlew" "$ENGINE/android/gradle" "$ENGINE/android/build.gradle.kts" "$ENGINE/android/gradle.properties" "$P/"
echo "sdk.dir=$ANDROID_HOME" > "$P/local.properties"

ICON=
if [ -f "$GAME/icon.png" ]; then
  mkdir -p "$APP/src/main/res/drawable-nodpi"
  cp "$GAME/icon.png" "$APP/src/main/res/drawable-nodpi/icon.png"
  ICON='android:icon="@drawable/icon"'
fi
case $ORIENTATION in portrait) ORIENT=sensorPortrait ;; *) ORIENT=sensorLandscape ;; esac
# text going into XML and then into a sed replacement
XTITLE=$(printf '%s' "$TITLE" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' -e 's/"/\&quot;/g' | sed -e 's/[\\&|]/\\&/g')
for F in settings.gradle.kts app/build.gradle.kts app/src/main/AndroidManifest.xml; do
  sed -e "s|@NAME@|$NAME|g" -e "s|@APP_ID@|$APP_ID|g" -e "s|@VERSION_CODE@|$VERSION_CODE|g" \
      -e "s|@VERSION@|$VERSION|g" -e "s|@ORIENTATION@|$ORIENT|g" -e "s|@ICON@|$ICON|g" \
      -e "s|@TITLE@|$XTITLE|g" "$ENGINE/android/$F" > "$P/$F"
done
[ -d "$GAME/assets" ] && cp -rL "$GAME/assets" "$APP/src/main/assets"

unzip -q "$AAR" -d "$B/aar"
cp "$B/aar/classes.jar" "$APP/libs/SDL3.jar"

cat > "$GEN/main.pas" <<'PAS'
library main;
{$mode objfpc}{$H+}
uses
  cthreads, SysUtils, SDL3, game;

function SDL_main(argc: LongInt; argv: PPAnsiChar): LongInt; cdecl;
begin
  Result := 0;
  try
    RunGame;
  except
    { an exception must not escape into Java }
    on E: Exception do
    begin
      SDL_Log('mkgame: %s', [PAnsiChar(AnsiString(E.Message))]);
      Result := 1;
    end;
  end;
end;

exports
  SDL_main;

begin
end.
PAS

for T in "aarch64 aarch64-linux-android arm64-v8a" "x86_64 x86_64-linux-android x86_64"; do
  set -- $T
  CPU=$1; TRIPLE=$2; ABI=$3
  OUT=$B/units-android-$CPU
  LIBS=$APP/src/main/jniLibs/$ABI
  U=$UNITS/$CPU-android
  mkdir -p "$OUT" "$LIBS"
  cp "$B/aar/prefab/modules/SDL3-shared/libs/android.$ABI/libSDL3.so" "$LIBS/"
  # 16 KB page alignment is required by Google Play
  "$FPC_ANDROID" -B $DEFS -Tandroid -P$CPU -O2 -XX -CX -Xs -ve0 -l- -FD"$CROSS/bin" \
    -Fu"$U/rtl" -Fu"$U/rtl-objpas" -Fu"$U/rtl-extra" -Fu"$U/fcl-base" \
    -Fu"$SDLPAS" -Fi"$SDLPAS" -Fu"$ENGINE/src" -Fu"$GAME/src" -FU"$OUT" -FE"$OUT" \
    -Fl"$LIBS" -Fl"$NDKLIB/$TRIPLE/29" -Fl"$NDKLIB/$TRIPLE" \
    -k-z -kmax-page-size=16384 "$GEN/main.pas"
  cp "$OUT/libmain.so" "$LIBS/"
done

(cd "$P" && ./gradlew -q assembleDebug)
cp "$APP/build/outputs/apk/debug/app-debug.apk" "$B/$NAME-debug.apk"
echo "built $B/$NAME-debug.apk"

if [ "$WHAT" = install ]; then
  ADB=$ANDROID_HOME/platform-tools/adb
  "$ADB" install -r "$B/$NAME-debug.apk"
  "$ADB" shell am start -n "$APP_ID/org.libsdl.app.SDLActivity"
fi
