{ The demo's menu.  Each entry shows the engine used for a different kind of game. }
unit game;

{$mode objfpc}{$H+}

interface

procedure RunGame;

implementation

uses
  SysUtils, mgApp, mgGfx, mgInput, uShooter, uMaze, uYard;

const
  Items: array[0..2] of string = ('STAR SWEEP', 'CRUMB RUN', 'YARD WORK');
  Hints: array[0..2] of string = ('formation shooter', 'maze chase', 'tilted view, scrolling');
  Line = 56;

{ the menu sits in the middle of any screen shape }
function Top: Integer;
begin
  Result := ScreenH div 2 - 56;
end;

function BarW: Integer;
begin
  if ScreenW < 432 then Result := ScreenW - 32 else Result := 400;
end;

type
  TMenu = class(TScene)
    Sel: Integer;
    constructor Create; override;
    procedure Start;
    procedure Update(Dt: Single); override;
    procedure Draw; override;
  end;

constructor TMenu.Create;
begin
  inherited;
  Touch := False;
end;

procedure TMenu.Start;
begin
  case Sel of
    0: PushScene(TShooter.Create);
    1: PushScene(TMaze.Create);
    2: PushScene(TYard.Create);
  end;
end;

procedure TMenu.Update(Dt: Single);
var
  I: Integer;
begin
  if Pressed(btUp) then Sel := (Sel + High(Items)) mod Length(Items);
  if Pressed(btDown) then Sel := (Sel + 1) mod Length(Items);
  if Pressed(btFire) or Pressed(btStart) then Start;
  if PointerPressed then
  begin
    I := Trunc((PointerY - Top + 12) / Line);
    if (PointerY >= Top - 12) and (I <= High(Items)) then
    begin
      Sel := I;
      Start;
    end;
  end;
end;

procedure TMenu.Draw;
var
  I: Integer;
  C: TColor;
begin
  Clear($FF18203A);
  DrawTextCentered(40, 'MKGAME DEMO', $FFF0C040, 4);
  for I := 0 to High(Items) do
  begin
    if I = Sel then
    begin
      FillRect((ScreenW - BarW) div 2, Top + I * Line - 10, BarW, 48, $FF3C64C8);
      C := $FFFFFFFF;
    end
    else
      C := $FFA8ACB8;
    DrawTextCentered(Top + I * Line - 4, Items[I], C, 2);
    if I = Sel then C := $FFD0D8F0 else C := $FF808898;
    DrawTextCentered(Top + I * Line + 20, Hints[I], C);
  end;
end;

procedure RunGame;
var
  Config: TGameConfig;
  Start: string;
  Menu: TMenu;
begin
  Config := DefaultConfig;
  Config.Title := 'mkgame demo';
  Config.Name := 'mkdemo';
  Config.SplashTitle := 'MKGAME';
  Config.SplashSub := 'demo';
  { for trying the other shapes without rebuilding: MKDEMO_SIZE=360x640 }
  Start := GetEnvironmentVariable('MKDEMO_SIZE');
  if Pos('x', Start) > 0 then
  begin
    Config.Width := StrToIntDef(Copy(Start, 1, Pos('x', Start) - 1), Config.Width);
    Config.Height := StrToIntDef(Copy(Start, Pos('x', Start) + 1, 9), Config.Height);
    Config.WindowScale := 1;
  end;
  Menu := TMenu.Create;
  { for testing: MKDEMO_START=1..3 opens that game at once }
  Start := GetEnvironmentVariable('MKDEMO_START');
  if Start <> '' then
  begin
    Menu.Sel := StrToIntDef(Start, 1) - 1;
    case Menu.Sel of
      0: RunApp(Config, TShooter.Create);
      1: RunApp(Config, TMaze.Create);
    else
      RunApp(Config, TYard.Create);
    end;
    Menu.Free;
  end
  else
    RunApp(Config, Menu);
end;

end.
