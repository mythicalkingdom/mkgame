# mkgame

A small 2D game layer for retro style games in Free Pascal, on SDL3, for Linux desktop, Windows and Android. Made to be
used as a git submodule: a game holds only its own code and a `game.conf`.

| unit | what |
|---|---|
| mgApp | window, fixed 60 Hz loop, splash screen, stack of scenes, pause box |
| mgGfx | images and frame sheets (from text art or BMP), rectangles, built-in 8x16 / 16x32 font, camera |
| mgSprite | sprites with animation, scale and hit box; lists with collisions, layers and depth sorting |
| mgTiles | tile maps with scrolling and walls; free movement and maze-corridor movement |
| mgInput | one set of buttons for keyboard, gamepad and touch; a pointer for menus |
| mgSound | generated effects, WAV effects, looping music |
| mgStore | asset paths; saved settings and high scores |

See the [programmer's guide](docs/programmers-guide.md) for how it works and a reference to every unit.

## Start a game

    mkgame/tools/new-game.sh mygame          # game.conf, src/game.pas, .gitignore
    mkgame/tools/build.sh mygame run         # desktop
    mkgame/tools/build.sh mygame windows     # mygame/build/mygame-0.1-win64.zip
    mkgame/tools/build.sh mygame android     # mygame/build/mygame-debug.apk
    mkgame/tools/build.sh mygame install     # the same, then install and start on a phone or emulator

A game folder:

    game.conf      NAME, TITLE, APP_ID, ORIENTATION, SCREEN, VERSION, VERSION_CODE
    src/game.pas   unit "game" with procedure RunGame (other units beside it)
    assets/        optional BMP (magenta is clear) and WAV files
    icon.png       optional Android icon

As a submodule, from inside a game's own repository:

    git submodule add <url of mkgame> mkgame
    mkgame/tools/build.sh . run

## Screen shapes

| game.conf | ORIENTATION=landscape | ORIENTATION=portrait |
|---|---|---|
| SCREEN=wide (16:9) | 640 x 360 | 360 x 640 |
| SCREEN=classic (4:3) | 640 x 480 | 480 x 640 |

The picture is scaled by a whole number, with black borders where the display has another shape. A display smaller
than the game shrinks it to fit. Lay things out from `ScreenW` and `ScreenH`.

## Writing a game

Derive scenes from `TScene` (`Enter`, `Update`, `Draw`, `Suspend`, `Back`) and start the first with `RunApp`. Move
between them with `GoScene`, `PushScene` and `PopScene`; the app frees them. Set `Touch := False` in the constructor
of a menu, so that taps are only pointer presses. On touch the left half is a stick; a maze game can set
`TouchPad := True` for a fixed four arrow pad instead. `examples/demo` shows a shooter, a maze chase and a scrolling,
depth-sorted yard.

## Needs

Desktop: FPC 3.2 and `libsdl3-0`. Android: FPC Android cross compilers (fpcupdeluxe), Android SDK, NDK r22b, JDK 17+.
Windows (cross-compiled from Linux): the win64 cross compiler
(fpcupdeluxe), `binutils-mingw-w64-x86-64` and `zip`. `tools/build.sh` lists the variables that override the paths.
macOS builds are not set up.

The desktop uses the system's SDL3 (3.2 on Debian 13) while Windows and Android use the bundled 3.4: avoid calls newer than 3.2.

## Tests

    tools/test.sh      # unit tests, then pictures of the example in every screen shape (needs a display)

## Third party

The font is converted from Terminus Font (SIL Open Font License, `third_party/terminus-font/OFL.txt`) by
`tools/make-font.py`. `third_party/sdl3-windows` holds SDL's official 64 bit `SDL3.dll` (3.4.18), shipped by
`tools/build.sh GAMEDIR windows`. `third_party/sdl3-pascal` is from SDL3-for-Pascal and `third_party/sdl3-android` is SDL's official Android
package, each under the zlib licence kept beside it. mkgame itself is GPL-3.0-or-later (see `LICENSE`).
