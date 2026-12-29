{ Crumb Run: eat every crumb while two beetles hunt you. }
unit uMaze;

{$mode objfpc}{$H+}

interface

uses
  mgApp, mgGfx, mgInput, mgSprite, mgSound, mgTiles;

type
  TMaze = class(TScene)
  private
    Map: TTileMap;
    WallImg, CrumbImg, MouseImg, BeetleImg: TImage;
    Player: TSprite;
    Mover: TGridMover;
    Foes: array[0..1] of record S: TSprite; M: TGridMover; end;
    Sprites: TSpriteList;
    Nibble, Lost, Won: TSound;
    StartC, StartR, Score: Integer;
    Over: string;
    procedure Steer(I: Integer);
  public
    constructor Create; override;
    procedure Enter; override;
    destructor Destroy; override;
    procedure Update(Dt: Single); override;
    procedure Draw; override;
    procedure Suspend; override;
  end;

implementation

uses
  SysUtils;

const
  T = 16;

{ A lattice of corridors as big as the screen allows, up to 29 x 29 cells.
  # wall  . crumb  P player  E enemy }
function MakeLevel: TStringArray;
var
  Cols, Rows, C, R: Integer;

  { an odd number of cells, so that there is a corridor along each side }
  function Fit(Pixels: Integer): Integer;
  begin
    Result := Pixels div T;
    if Result > 29 then Result := 29;
    if not Odd(Result) then Dec(Result);
  end;

begin
  Cols := Fit(ScreenW);
  Rows := Fit(ScreenH - 32);   { room for the score }
  Result := nil;
  SetLength(Result, Rows);
  for R := 0 to Rows - 1 do
  begin
    Result[R] := StringOfChar('.', Cols);
    for C := 0 to Cols - 1 do
      if (R = 0) or (R = Rows - 1) or (C = 0) or (C = Cols - 1) or
         (not Odd(R) and (C mod 4 <> 1) and (C <> Cols - 2)) then
        Result[R][C + 1] := '#';
  end;
  Result[1][2] := 'E';
  Result[1][Cols - 1] := 'E';
  R := Rows - 4;              { an odd row near the bottom: a corridor }
  Result[R][Cols div 2 + 1] := 'P';
end;

constructor TMaze.Create;
begin
  inherited;
end;

procedure TMaze.Enter;
var
  I, C, R: Integer;
begin
  WallImg := TImage.FromArt([
    'bbbbbbbbbbbbbbbb',
    'bkkkkkkkkkkkkkkb',
    'bkbbbbbbbbbbbbkb',
    'bkbkkkkkkkkkkbkb',
    'bkbkkkkkkkkkkbkb',
    'bkbkkkkkkkkkkbkb',
    'bkbkkkkkkkkkkbkb',
    'bkbkkkkkkkkkkbkb',
    'bkbkkkkkkkkkkbkb',
    'bkbkkkkkkkkkkbkb',
    'bkbkkkkkkkkkkbkb',
    'bkbkkkkkkkkkkbkb',
    'bkbkkkkkkkkkkbkb',
    'bkbbbbbbbbbbbbkb',
    'bkkkkkkkkkkkkkkb',
    'bbbbbbbbbbbbbbbb']);
  CrumbImg := TImage.FromArt([
    '................', '................', '................', '................',
    '................', '................', '.......yy.......', '......yyyy......',
    '......yyoy......', '.......oo.......', '................', '................',
    '................', '................', '................', '................']);
  MouseImg := TImage.FromArt([
    '............',
    '.ss......ss.',
    'slls....slls',
    '.ssllllllss.',
    '..llllllll..',
    '..lkllllkl..',
    '..llllllll..',
    '...lllmll...',
    '....llll....',
    '.....ss.....',
    '......ss....',
    '.......ss...']);
  BeetleImg := TImage.FromArt([
    '.k........k.',
    '..k......k..',
    '...kkkkkk...',
    'k.rrrkkrrr.k',
    '.krwrkkrwrk.',
    '..rrrkkrrr..',
    'kkrrrkkrrrkk',
    '..rrrkkrrr..',
    '.krrrkkrrrk.',
    'k..rrkkrr..k',
    '....rkkr....',
    '............']);
  Nibble := TSound.Tone(500, 700, 35, wvSquare, 0.06);
  Lost := TSound.Tone(400, 60, 500, wvTriangle, 0.3);
  Won := TSound.Tone(400, 900, 500, wvSquare, 0.1);

  Map := TTileMap.Create(MakeLevel, T);
  Map.SetImage('#', WallImg);
  Map.SetImage('.', CrumbImg);
  Sprites := TSpriteList.Create;
  Map.Take('P', ' ', StartC, StartR);
  Player := Sprites.Add(TSprite.Create(MouseImg, Map.CentreOf(StartC), Map.CentreOf(StartR)));
  Player.HalfW := 4; Player.HalfH := 4;
  Mover.Reset;
  for I := 0 to 1 do
  begin
    Map.Take('E', ' ', C, R);
    Foes[I].S := Sprites.Add(TSprite.Create(BeetleImg, Map.CentreOf(C), Map.CentreOf(R)));
    Foes[I].S.HalfW := 4; Foes[I].S.HalfH := 4;
    Foes[I].M.Reset;
  end;
end;

destructor TMaze.Destroy;
begin
  Sprites.Free;
  Map.Free;
  WallImg.Free; CrumbImg.Free; MouseImg.Free; BeetleImg.Free;
  Nibble.Free; Lost.Free; Won.Free;
  inherited;
end;

{ At each cell a beetle picks a way on, never turning back unless it must.  The first mostly
  heads for the player, the second mostly wanders. }
procedure TMaze.Steer(I: Integer);
var
  D, Best: TDir;
  C, R: Integer;
  Cost, BestCost: Single;
begin
  C := Map.CellOf(Foes[I].S.X);
  R := Map.CellOf(Foes[I].S.Y);
  Best := dNone;
  BestCost := 1e9;
  for D := dLeft to dDown do
  begin
    if Map.IsSolid(C + DirX[D], R + DirY[D]) or (D = Opposite[Foes[I].M.Dir]) then Continue;
    Cost := Abs(Map.CentreOf(C + DirX[D]) - Player.X) + Abs(Map.CentreOf(R + DirY[D]) - Player.Y)
      + Random(40 + I * 400);
    if Cost < BestCost then
    begin
      Best := D;
      BestCost := Cost;
    end;
  end;
  if Best = dNone then Best := Opposite[Foes[I].M.Dir];
  Foes[I].M.Want := Best;
end;

procedure TMaze.Update(Dt: Single);
var
  I, C, R: Integer;
begin
  if Pressed(btStart) then PushScene(TPauseScene.Create);
  if Over <> '' then
  begin
    if Pressed(btFire) then GoScene(TMaze.Create);
    Exit;
  end;

  { the last direction asked for is remembered until the turn can be made }
  if Held(btLeft) then Mover.Want := dLeft;
  if Held(btRight) then Mover.Want := dRight;
  if Held(btUp) then Mover.Want := dUp;
  if Held(btDown) then Mover.Want := dDown;
  Mover.Step(Map, Player, 80, Dt);
  if Mover.Dir = dLeft then Player.FlipX := True;
  if Mover.Dir = dRight then Player.FlipX := False;

  C := Map.CellOf(Player.X);
  R := Map.CellOf(Player.Y);
  if Map.At(C, R) = '.' then
  begin
    Map.SetAt(C, R, ' ');
    Inc(Score, 10);
    Nibble.Play;
    if Map.CountOf('.') = 0 then
    begin
      Over := 'ALL CLEAR';
      Won.Play;
    end;
  end;

  for I := 0 to 1 do
  begin
    Steer(I);
    Foes[I].M.Step(Map, Foes[I].S, 60, Dt);
    if Foes[I].S.Overlaps(Player) then
    begin
      Over := 'CAUGHT';
      Lost.Play;
    end;
  end;
end;

procedure TMaze.Draw;
var
  S: string;
begin
  Clear($FF000000);
  { the maze sits in the middle of whatever screen there is }
  CamX := -((ScreenW - Map.Cols * T) div 2);
  CamY := -((ScreenH - Map.Rows * T) div 2);
  Map.Draw;
  Sprites.Draw;
  Str(Score, S);
  DrawText(8, ScreenH - 16, S);
  if Over <> '' then
  begin
    FillRect((ScreenW - 340) div 2, ScreenH div 2 - 60, 340, 112, $E0000000);
    DrawTextCentered(ScreenH div 2 - 52, Over, $FFF0C040, 4);
    DrawTextCentered(ScreenH div 2 + 24, 'fire to play again', $FFFFFFFF, 2);
  end;
end;

procedure TMaze.Suspend;
begin
  if Over = '' then PushScene(TPauseScene.Create);
end;

end.
