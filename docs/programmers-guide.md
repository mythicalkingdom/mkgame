# mkgame programmer's guide

- [Part 1: how it works](#part-1-how-it-works)
- [Part 2: reference](#part-2-reference)
  - [mgApp](#mgapp): app, loop, scenes
  - [mgGfx](#mggfx): images, shapes, text, camera
  - [mgSprite](#mgsprite): sprites and sprite lists
  - [mgTiles](#mgtiles): tile maps and maze movement
  - [mgInput](#mginput): buttons, axes, pointer, touch
  - [mgSound](#mgsound): effects and music
  - [mgStore](#mgstore): assets and saved numbers
  - [Build tools](#build-tools)

---

# Part 1: how it works

## What mkgame is

mkgame is a small layer over SDL3 for 2D retro style games in Free Pascal. One source tree builds for
Linux desktop, Windows (cross-compiled from Linux) and Android. A game repository holds only its own code,
a `game.conf` and optional assets, and usually carries mkgame as a git submodule.

```
 your game            game.pas (RunGame) + your scenes
 ------------------------------------------------------------
 mkgame    mgApp      window, fixed-step loop, scene stack
           mgSprite   mgTiles
           mgGfx      mgInput      mgSound      mgStore
 ------------------------------------------------------------
 third party          SDL3-for-Pascal headers, SDL3 library
```

A game normally never calls SDL itself.

## A first game

```
mkgame/tools/new-game.sh mygame
mkgame/tools/build.sh mygame run
```

A game is a Pascal unit called `game` that exports `RunGame`. The build script supplies the program (or,
on Android, the library) around it. This complete example steers a square about and counts button presses:

```pascal
unit game;

{$mode objfpc}{$H+}

interface

procedure RunGame;

implementation

uses
  SysUtils, mgApp, mgGfx, mgInput, mgSprite, mgSound, mgStore;

type
  TPlay = class(TScene)
    Image: TImage;
    Player: TSprite;
    Blip: TSound;
    Presses: Integer;
    procedure Enter; override;
    destructor Destroy; override;
    procedure Update(Dt: Single); override;
    procedure Draw; override;
    procedure Suspend; override;
  end;

procedure TPlay.Enter;
begin
  { create images here, not in the constructor: the renderer exists by now }
  Image := TImage.FromArt([
    'kkkkkkkk',
    'kyyyyyyk',
    'kykyykyk',
    'kyyyyyyk',
    'kykkkkyk',
    'kyyyyyyk',
    'kyyyyyyk',
    'kkkkkkkk']);
  Player := TSprite.Create(Image, ScreenW / 2, ScreenH / 2);
  Player.Scale := 4;
  Blip := TSound.Tone(500, 900, 60);
  Presses := StoreInt('presses', 0);
end;

destructor TPlay.Destroy;
begin
  Player.Free;
  Image.Free;
  Blip.Free;
  inherited;
end;

procedure TPlay.Update(Dt: Single);
begin
  if Pressed(btStart) then PushScene(TPauseScene.Create);
  if Pressed(btFire) then
  begin
    Inc(Presses);
    SetStoreInt('presses', Presses);
    Blip.Play;
  end;
  Player.VX := AxisX * 180;     { pixels per second }
  Player.VY := AxisY * 180;
  Player.Update(Dt);
end;

procedure TPlay.Draw;
begin
  Clear($FF203050);
  DrawText(8, 8, 'PRESSES ' + IntToStr(Presses), $FFFFFFFF, 2);
  Player.Draw;
end;

procedure TPlay.Suspend;
begin
  PushScene(TPauseScene.Create);
end;

procedure RunGame;
var
  Config: TGameConfig;
begin
  Config := DefaultConfig;
  Config.Title := 'first';
  Config.Name := 'first';       { folder for saved settings }
  RunApp(Config, TPlay.Create);
end;

end.
```

## The main loop

`RunApp` opens the window, shows the splash screen, then repeats until the game quits:

1. Read SDL events. Pointer positions are converted to game coordinates. Losing focus or going to the
   background calls `Suspend` on the top scene.
2. Apply any requested scene changes.
3. For each 1/60 s of time that has passed: take an input snapshot, handle Back, call the top scene's
   `Update`, keep music playing, apply scene changes.
4. Draw the visible scenes, then the touch controls, and present the frame.

Two things follow from this:

- **`Dt` is always 1/60.** The game runs at the same speed on any display. If the game stalls, at most
  0.25 s is caught up.
- **Put logic in `Update` and only drawing in `Draw`.** `Draw` runs once per frame, which may be more or
  less often than `Update`. `Pressed` is only reliable in `Update`.

## Scenes

A scene is one screen: title, level, pause box, game over. The app keeps them in a stack.

| call | effect |
|---|---|
| `GoScene(S)` | free all scenes, then show `S` |
| `PushScene(S)` | show `S` on top; the one below stays alive |
| `PopScene` | free the top scene |

- Only the top scene gets `Update`. A scene with `Overlay = True` also lets the one below be drawn.
- Changes are queued and take effect after the current step, so a scene may safely replace itself.
- The app owns every scene you hand it and frees it. Never free one yourself once handed over.
- `Enter` is called once, when the scene is added. It is not called again when a scene above is popped.

Restarting a level is `GoScene(TLevel.Create)`.

## Coordinates, screen and camera

The game draws on a screen of fixed size, `ScreenW` by `ScreenH`, with (0, 0) at the top left and y
increasing downwards. The size comes from `game.conf`:

| | `ORIENTATION=landscape` | `ORIENTATION=portrait` |
|---|---|---|
| `SCREEN=wide` | 640 x 360 | 360 x 640 |
| `SCREEN=classic` | 640 x 480 | 480 x 640 |

The picture is scaled to the display by a whole number, with black borders, or shrunk to fit a smaller
display. Lay things out from `ScreenW` and `ScreenH` so that every shape works.

For scrolling worlds, `CamX` and `CamY` are subtracted when **sprites and tile maps** are drawn.
`FillRect`, `FrameRect`, `DrawText` and `TImage.Draw` ignore the camera, which suits a score display.

The camera is reset to (0, 0) whenever any scene is added, including a pause box. Set it in `Draw`
(for example with `Map.Follow`), not only in `Update`.

## Ownership

| object | who frees it |
|---|---|
| a scene passed to `RunApp`, `GoScene`, `PushScene` | the app |
| a sprite added to a `TSpriteList` | the list (`Sweep`, `Clear`, `Free`) |
| a `TImage`, `TSound`, `TTileMap`, `TSpriteList` you create | you, in the scene's destructor |
| an image used by a sprite or tile map | you; they only refer to it |
| a sound passed to `PlayMusic` | you; freeing it stops the music |

Images need the renderer and `StoreInt` needs the opened store. Both exist from `Enter` onwards, not
before `RunApp`.

## Moving things

There are three ways to move a sprite. Use **one** of them for a given sprite.

| method | for | walls |
|---|---|---|
| `TSprite.Update` / `TSpriteList.Update` | shooters, particles | none |
| `TTileMap.MoveSprite` | free movement on a map | stops and slides |
| `TGridMover.Step` | maze corridors | follows corridors |

`TSprite.Update` also advances `Age` and the animation. The other two do not, so if such a sprite needs
either, advance `Age` (and set `Frame`) yourself.

## The example game

`examples/demo` is a menu and three games. Read it alongside this guide.

| file | shows |
|---|---|
| `game.pas` | menu with buttons and pointer, custom splash, layout for any screen shape |
| `ushooter.pas` | sprite list, subclassed sprites, collisions, animation, high score |
| `umaze.pas` | tile map, `TGridMover`, simple enemy steering, centring a small map |
| `uyard.pas` | scrolling map, `MoveSprite`, depth sorting, size by distance |

---

# Part 2: reference

## mgApp

Window, fixed 60 Hz loop, splash screen and scene stack.

### TGameConfig

| field | type | default | meaning |
|---|---|---|---|
| `Title` | string | `'game'` | window title |
| `Org`, `Name` | string | `'mkgame'`, `'game'` | folder for saved settings. Set `Name`, or games share a file |
| `Width`, `Height` | Integer | from `game.conf` | game screen size; taller than wide means portrait |
| `WindowScale` | Integer | 2 (portrait 1) | desktop window size at start, times the game size |
| `IntegerScale` | Boolean | True | whole number scaling; False fills more of the display |
| `SplashTitle` | string | `''` (uses `Title`) | large splash text |
| `SplashSub` | string | `''` | small splash text |
| `SplashSeconds` | Single | 2 | 0 means no splash |

### Procedures and functions

| declaration | description |
|---|---|
| `function DefaultConfig: TGameConfig` | a filled-in config; start from this |
| `procedure RunApp(const Config: TGameConfig; First: TScene)` | run the game; returns when it quits |
| `procedure GoScene(Scene: TScene)` | replace all scenes |
| `procedure PushScene(Scene: TScene)` | add on top |
| `procedure PopScene` | remove the top scene; the game quits if none is left |
| `procedure QuitGame` | leave the loop after the current step |

The splash fades in and out, and Fire, Start or a tap skips it.

### TScene

The base class of every screen.

| member | description |
|---|---|
| `Overlay: Boolean` | the scene below is still drawn. Default False |
| `Touch: Boolean` | show and use touch stick and fire button. Default True; set False for menus |
| `TouchAlt: Boolean` | add a second touch button (`btAlt`). Default False |
| `constructor Create; virtual` | call `inherited`, which sets `Touch := True` |
| `procedure Enter; virtual` | once, when first shown; load things here |
| `procedure Update(Dt: Single); virtual` | one game step |
| `procedure Draw; virtual` | draw the scene |
| `procedure Suspend; virtual` | window lost focus or app went to the background |
| `function Back: Boolean; virtual` | Back or Escape. Return True if handled. False (default) closes this scene, or quits from the last one |

Set `Touch := False` in the constructor, after `inherited`.

If `Back` returns False, the scene's `Update` still runs for that step before the scene is removed.

A scene that was queued but never shown is freed without `Enter` having run, so destructors must cope
with fields that are still nil. `Free` does.

### TPauseScene

A ready made pause box: `PushScene(TPauseScene.Create)`. It is an overlay that darkens the screen and
shows PAUSED. Fire, Start, a tap or Back closes it.

### Environment variables

| variable | effect |
|---|---|
| `MG_NOSPLASH` | any value: skip the splash |
| `MG_SHOT=file.bmp` | save the screen to this file, then quit |
| `MG_SHOT_MS` | when to do that, in milliseconds after start. Default 1500 |

## mgGfx

### Types and variables

| declaration | description |
|---|---|
| `TColor = LongWord` | `$AARRGGBB`. Alpha `$FF` is solid, `$00` invisible |
| `Renderer: PSDL_Renderer` | the SDL renderer, for anything mkgame does not wrap |
| `ScreenW, ScreenH: Integer` | game screen size |
| `CamX, CamY: Single` | camera position |
| `ArtColor: array[Char] of TColor` | the colours used by `TImage.FromArt` |

Built-in `ArtColor` letters:

| letter | colour | value | letter | colour | value |
|---|---|---|---|---|---|
| `k` | black | `$FF181820` | `c` | cyan | `$FF50C8D8` |
| `w` | white | `$FFF4F4F4` | `m` | magenta | `$FFB050B0` |
| `r` | red | `$FFC8503C` | `n` | brown | `$FF80502C` |
| `g` | green | `$FF4CA050` | `s` | skin | `$FFF0C0A0` |
| `b` | blue | `$FF3C64C8` | `d` | dark grey | `$FF505460` |
| `y` | yellow | `$FFF0C040` | `l` | light grey | `$FFA8ACB8` |
| `o` | orange | `$FFE88030` | | | |

Any other character, including `.` and space, is clear. To add or change a colour, assign it before
creating the image: `ArtColor['p'] := $FFFF80C0;`

### TImage

A picture, or a sheet of equally sized frames numbered from 0, left to right then top to bottom.

| member | description |
|---|---|
| `W, H: Integer` | size of one frame |
| `Count: Integer` | number of frames |
| `constructor FromArt(const Rows: array of string; FrameH: Integer = 0)` | make from text, one string per pixel row. `FrameH > 0` cuts it into frames stacked downwards |
| `constructor Load(const Name: string; FrameW: Integer = 0; FrameH: Integer = 0)` | load a BMP from `assets/`. Magenta (255, 0, 255) is clear. 0 means the whole width or height. Raises an exception on failure |
| `procedure Draw(X, Y: Single; Frame: Integer = 0; FlipX: Boolean = False; Angle: Single = 0; Scale: Single = 1)` | draw with top left at screen position X, Y. `Angle` is in degrees clockwise about the centre |

`FromArt` takes its width from the first row and needs at least one row. Shorter rows are padded with
clear pixels and longer ones are cut. `Draw` rounds to whole pixels and does not check that `Frame` is
in range.

### Drawing procedures

| declaration | description |
|---|---|
| `procedure Clear(C: TColor)` | fill the screen. A translucent colour blends over what is there |
| `procedure FillRect(X, Y, W, H: Single; C: TColor)` | filled rectangle |
| `procedure FrameRect(X, Y, W, H: Single; C: TColor)` | outline |
| `procedure DrawText(X, Y: Single; const S: string; C: TColor = $FFFFFFFF; Scale: Integer = 1)` | built-in font; each character is `8*Scale` by `16*Scale` |
| `procedure DrawTextCentered(Y: Single; const S: string; C: TColor = $FFFFFFFF; Scale: Integer = 1)` | the same, centred across the screen |
| `procedure SaveScreen(const FileName: string)` | save what has been drawn as a BMP |
| `procedure FreeFonts` | called by mgApp |

The font covers ASCII 32 to 126; other bytes show as `?`, and there are no line breaks. Use `Scale` 1 or
more. Even scales use a finer 16x32 drawing of the font.

## mgSprite

### TSprite

| field | description |
|---|---|
| `X, Y: Single` | **centre**, in world coordinates |
| `VX, VY: Single` | velocity, pixels per second |
| `HalfW, HalfH: Single` | half size of the collision box; set from the image |
| `Image: TImage` | picture, not owned; may be nil (invisible) |
| `Frame: Integer` | frame being shown |
| `FirstFrame, FrameCount: Integer` | animation range; `FrameCount` starts as `Image.Count` |
| `FPS: Single` | animation speed; 0 (default) means not animated |
| `Scale, Angle: Single` | drawing size (default 1) and rotation in degrees |
| `FlipX, Visible: Boolean` | mirror; show (default True) |
| `Alive: Boolean` | set False to have the list free it at the next `Sweep` |
| `Layer: Integer` | higher layers are drawn later |
| `Tag: Integer` | your own "what kind of thing is this" |
| `Age: Single` | seconds of `Update` so far |

| method | description |
|---|---|
| `constructor Create(AImage: TImage; AX, AY: Single; ATag: Integer = 0); virtual` | make a sprite |
| `procedure Update(Dt: Single); virtual` | advance age, position and animation |
| `procedure Draw; virtual` | draw, centred on X, Y, minus the camera |
| `function Overlaps(Other: TSprite): Boolean` | do the collision boxes overlap? Touching edges do not count |
| `function FootY: Single` | bottom edge of the drawn image, used for depth sorting |

`Scale` does not change the collision box. If you enlarge a sprite, enlarge `HalfW` and `HalfH` too:

```pascal
S.Scale := 2;
S.HalfW := S.HalfW * 2;
S.HalfH := S.HalfH * 2;
```

For your own data or behaviour, derive a class and override `Update` or `Draw`.

### TSpriteList

Owns sprites and handles them together.

| member | description |
|---|---|
| `DepthSort: Boolean` | within a layer, draw sprites lower on the screen over higher ones |
| `constructor Create` / `destructor Destroy` | `Destroy` frees the sprites too |
| `function Add(S: TSprite): TSprite` | take ownership; returns `S` |
| `function Count: Integer` | all sprites, including dead ones not yet swept |
| `function CountTag(Tag: Integer): Integer` | living sprites with this tag |
| `function Hit(S: TSprite; Tag: Integer): TSprite` | first living sprite with this tag that overlaps `S`, other than `S`; or nil. `S` need not be in the list |
| `procedure Update(Dt: Single)` | update the living; sprites added meanwhile start next time |
| `procedure Draw` | draw in layer (and depth) order; equals keep the order added |
| `procedure Sweep` | free the dead |
| `procedure Clear` | free all |
| `property Items[I: Integer]: TSprite` | default property, so `List[I]` works |

The usual step is `Update`, then collisions (set `Alive := False`), then `Sweep`. After `Sweep`, drop any
variables that pointed at dead sprites, and do not rely on indices staying the same.

## mgTiles

### TDir and direction tables

`TDir = (dNone, dLeft, dRight, dUp, dDown)`

| constant | description |
|---|---|
| `DirX, DirY: array[TDir] of Integer` | cell step for a direction |
| `Opposite: array[TDir] of TDir` | the reverse direction |

### TTileMap

A grid of characters. Each character can have an image and can be solid.

| member | description |
|---|---|
| `Cols, Rows: Integer` | size in cells |
| `Size: Integer` | cell size in pixels |
| `Solid: set of Char` | walls. Default `['#']` |
| `Outside: Char` | what lies beyond the edges. Default `'#'` |
| `constructor Create(const Lines: array of string; TileSize: Integer)` | one string per row; short rows are padded with spaces |
| `procedure SetImage(Ch: Char; Image: TImage; Frame: Integer = 0)` | picture for a character (not owned). Without one nothing is drawn |
| `function At(C, R: Integer): Char` | cell content, or `Outside` |
| `procedure SetAt(C, R: Integer; Ch: Char)` | change a cell; ignored outside the map |
| `function IsSolid(C, R: Integer): Boolean` | is the cell in `Solid`? |
| `function CountOf(Ch: Char): Integer` | how many cells hold `Ch` (searches the whole map) |
| `function Take(Ch, Fill: Char; out C, R: Integer): Boolean` | find the first `Ch`, row by row, and replace it with `Fill`. For start markers |
| `function CellOf(V: Single): Integer` | pixel coordinate to column or row |
| `function CentreOf(Cell: Integer): Single` | column or row to the pixel at its middle |
| `function BoxHits(X, Y, HalfW, HalfH: Single): Boolean` | does a box centred at X, Y enter a solid cell? |
| `function MoveSprite(S: TSprite; Dt: Single): Boolean` | move by the sprite's velocity, one axis at a time in steps of at most 1 pixel; True if a wall stopped it. Velocity is not changed |
| `procedure Follow(X, Y: Single)` | centre the camera on a point, kept within the map |
| `procedure Draw` | draw the visible cells, minus the camera |

Tile images are not scaled, so make them `Size` by `Size`. `Follow` puts a map smaller than the screen at
the top left; to centre it, set the camera yourself:

```pascal
CamX := -((ScreenW - Map.Cols * Map.Size) div 2);
CamY := -((ScreenH - Map.Rows * Map.Size) div 2);
```

### TGridMover

A record that moves a sprite along maze corridors.

| member | description |
|---|---|
| `Dir: TDir` | where it is going; `dNone` when stopped |
| `Want: TDir` | where it would like to go |
| `procedure Reset` | set both to `dNone` |
| `procedure Step(Map: TTileMap; S: TSprite; Speed, Dt: Single)` | move at `Speed` pixels per second |

Set `Want` from input or AI and call `Step` each update. A turn happens at the next cell centre where it
is possible, reversing happens at once, and the sprite stops when the way ahead is solid. `VX` and `VY`
are not used. **The sprite must start on a cell centre**, using `Map.CentreOf`.

## mgInput

Keyboard, gamepad and touch all feed one set of buttons.

### Buttons

`TButton = (btLeft, btRight, btUp, btDown, btFire, btAlt, btStart, btBack)` and `TButtons = set of TButton`.

| button | keyboard | gamepad | touch |
|---|---|---|---|
| `btLeft` `btRight` `btUp` `btDown` | arrows, WASD | left stick, d-pad | stick or arrow pad |
| `btFire` | Space, Z, left Ctrl | south | right half |
| `btAlt` | X, left Alt | east | upper right, when `TouchAlt` |
| `btStart` | Enter, P | start | none |
| `btBack` | Escape, Android Back | back | none |

| declaration | description |
|---|---|
| `function Held(B: TButton): Boolean` | down in this step |
| `function Pressed(B: TButton): Boolean` | went down in this step |

A tap shorter than a step is not lost.

### Axes and pointer

| variable | description |
|---|---|
| `AxisX, AxisY: Single` | -1 to 1. Analogue from stick or finger; keys and d-pad give a full push |
| `PointerX, PointerY: Single` | last mouse or finger position, in screen coordinates (add `CamX`, `CamY` for world) |
| `PointerDown: Boolean` | mouse button or any finger is down |
| `PointerPressed: Boolean` | went down in this step |

Pushes smaller than 0.35 on a stick are ignored. A diagonal can give 1 on both axes.

### Touch settings

On a touch screen the left half is a stick that starts where the finger lands and the right half is
Fire. The controls are only drawn once a finger has touched the screen.

| variable | description |
|---|---|
| `TouchControls: Boolean` | set by the app from the scene's `Touch` on every step; change the scene field instead |
| `TouchAlt: Boolean` | likewise, from the scene's `TouchAlt` |
| `TouchPad: Boolean` | a fixed four arrow pad at the lower left instead of the stick |
| `PadLift: Integer` | space below the pad. Default 8 |
| `TouchSeen: Boolean` | a finger has been used |

`TouchPad` and `PadLift` are global, not per scene. A scene that sets them should put them back in its
destructor.

`InputReset`, `InputDone`, `InputEvent`, `InputStep` and `DrawTouchControls` are called by mgApp.

## mgSound

Mono effects and one looping music track. Up to 8 effects sound at once; after that voices are reused in
turn. With no audio device the game runs silently.

`TWave = (wvSquare, wvTriangle, wvNoise)`

### TSound

| member | description |
|---|---|
| `constructor Tone(Hz0, Hz1, Millis: Integer; Wave: TWave = wvSquare; Volume: Single = 0.1)` | a tone sliding from `Hz0` to `Hz1`, fading out. For noise, low pitches rumble and high ones hiss |
| `constructor Load(const Name: string)` | a WAV file from `assets/`; raises an exception on failure |
| `procedure Play` | play once |

### Procedures and variables

| declaration | description |
|---|---|
| `Muted: Boolean` | stops new effects and new music data |
| `procedure PlayMusic(Sound: TSound)` | loop this sound until `StopMusic`; not owned |
| `procedure StopMusic` | stop at once |

Setting `Muted` does not cut off music already queued, which can be more than a full loop. To silence
music at once, also call `StopMusic`, and `PlayMusic` again on unmuting.

`SoundInit`, `SoundStep` and `SoundDone` are called by mgApp.

## mgStore

| declaration | description |
|---|---|
| `function AssetPath(const Name: string): string` | path of an asset, to hand to SDL |
| `procedure OpenStore(const Org, App: string)` | called by mgApp with `Config.Org` and `Config.Name` |
| `function StoreInt(const Key: string; Default: Integer): Integer` | read a saved number, or `Default` |
| `procedure SetStoreInt(const Key: string; Value: Integer)` | save a number; written to disk at once |

Numbers are kept as `key=value` lines in `settings.ini` in SDL's preference folder. A damaged file is
ignored and write errors are silent. Only integers are supported.

On desktop, assets are read from `assets/` beside the program; on Android, from the APK.

## Build tools

### A game folder

```
game.conf       settings, read as a shell script
src/game.pas    unit "game" with procedure RunGame; other units beside it
assets/         optional BMP and WAV files
icon.png        optional Android icon
LICENSE         optional; included in the Windows package
```

### game.conf

| key | default | meaning |
|---|---|---|
| `NAME` | `game` | program and package file name |
| `TITLE` | `Game` | Android app label. The desktop window title is `Config.Title` |
| `APP_ID` | `com.example.game` | Android application id |
| `ORIENTATION` | `landscape` | `landscape` or `portrait` |
| `SCREEN` | `wide` | `wide` (16:9) or `classic` (4:3) |
| `VERSION` | `0.1` | version name; used in the Windows zip name |
| `VERSION_CODE` | `1` | Android version code |

`SCREEN` and `ORIENTATION` reach the code as the defines `MG_CLASSIC` and `MG_PORTRAIT`.

### build.sh

`tools/build.sh GAMEDIR [target]`

| target | result |
|---|---|
| `desktop` (default) | `GAMEDIR/build/desktop/NAME` |
| `run` | build, then start |
| `windows` | `GAMEDIR/build/NAME-VERSION-win64.zip` |
| `android` | `GAMEDIR/build/NAME-debug.apk` (arm64-v8a and x86_64) |
| `install` | build the APK, install it and start it on a connected device or emulator |

| target | needs |
|---|---|
| desktop | FPC 3.2, `libsdl3-0` |
| windows | win64 cross compiler and RTL (fpcupdeluxe), `binutils-mingw-w64-x86-64`, `zip` |
| android | FPC Android cross compilers (fpcupdeluxe), Android SDK, NDK r22b, JDK 17+ |

Paths can be overridden with `FPC`, `FPC_WIN64`, `WIN64_UNITS`, `FPC_ANDROID`, `FPC_ANDROID_UNITS`,
`ANDROID_CROSS_BIN`, `ANDROID_HOME` and `NDK_ROOT`.

The desktop uses the system's SDL (3.2 on Debian 13) while Windows and Android ship 3.4, so avoid SDL
calls newer than 3.2.

### Other scripts

| script | purpose |
|---|---|
| `tools/new-game.sh GAMEDIR` | make `game.conf`, a starter `src/game.pas`, `assets/` and `.gitignore`; stops if `game.conf` exists |
| `tools/test.sh` | unit tests (tiles, maze movement, sprite lists), then screenshots of the demo; needs a display |
| `tools/make-font.py` | regenerate `src/mgfontdata.inc` from the Terminus console fonts |
