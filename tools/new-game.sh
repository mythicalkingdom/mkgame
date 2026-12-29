#!/bin/sh
# Start a new game:  new-game.sh GAMEDIR
# Makes game.conf, src/game.pas (a sprite you can steer) and .gitignore.  Existing files are never overwritten.
set -e
[ -n "$1" ] || { echo "usage: $0 GAMEDIR"; exit 1; }
mkdir -p "$1/src" "$1/assets"
NAME=$(basename "$(cd "$1" && pwd)" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9')
case $NAME in [a-z]*) ;; *) NAME=game$NAME ;; esac
[ -e "$1/game.conf" ] && { echo "$1/game.conf is already there"; exit 1; }
cat > "$1/game.conf" <<CONF
NAME=$NAME
TITLE="$NAME"
APP_ID=com.example.$NAME
ORIENTATION=landscape
SCREEN=wide
VERSION=0.1
VERSION_CODE=1
CONF
[ -e "$1/.gitignore" ] || echo "/build/" > "$1/.gitignore"
[ -e "$1/src/game.pas" ] || cat > "$1/src/game.pas" <<PAS
unit game;

{\$mode objfpc}{\$H+}

interface

procedure RunGame;

implementation

uses
  mgApp, mgGfx, mgInput, mgSprite;

type
  TPlay = class(TScene)
    Image: TImage;
    Player: TSprite;
    procedure Enter; override;
    destructor Destroy; override;
    procedure Update(Dt: Single); override;
    procedure Draw; override;
  end;

procedure TPlay.Enter;
begin
  Image := TImage.FromArt([
    '..kkkk..',
    '.kyyyyk.',
    'kykyykyk',
    'kyyyyyyk',
    'kykkkkyk',
    'kyyyyyyk',
    '.kyyyyk.',
    '..kkkk..']);
  Player := TSprite.Create(Image, ScreenW / 2, ScreenH / 2);
  Player.Scale := 4;
end;

destructor TPlay.Destroy;
begin
  Player.Free;
  Image.Free;
  inherited;
end;

procedure TPlay.Update(Dt: Single);
begin
  Player.VX := AxisX * 180;
  Player.VY := AxisY * 180;
  Player.Update(Dt);
end;

procedure TPlay.Draw;
begin
  Clear(\$FF203050);
  DrawText(8, 8, '$NAME', \$FFFFFFFF, 2);
  Player.Draw;
end;

procedure RunGame;
var
  Config: TGameConfig;
begin
  Config := DefaultConfig;
  Config.Title := '$NAME';
  Config.Name := '$NAME';
  RunApp(Config, TPlay.Create);
end;

end.
PAS
echo "made $1; build it with: $(cd "$(dirname "$0")" && pwd)/build.sh $1 run"
