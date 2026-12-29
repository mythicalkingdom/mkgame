{ Tile maps: drawing with a camera, walls, and the two common ways of moving among them. }
unit mgTiles;

{$mode objfpc}{$H+}
{$modeswitch advancedrecords}

interface

uses
  Math, mgGfx, mgSprite;

type
  TDir = (dNone, dLeft, dRight, dUp, dDown);

  TTileMap = class
  private
    FCells: array of string;
    FImage: array[Char] of TImage;
    FFrame: array[Char] of Integer;
  public
    Cols, Rows, Size: Integer;
    Solid: set of Char;
    Outside: Char;             { what lies beyond the edges }
    constructor Create(const Lines: array of string; TileSize: Integer);
    procedure SetImage(Ch: Char; Image: TImage; Frame: Integer = 0);   { not owned }
    function At(C, R: Integer): Char;
    procedure SetAt(C, R: Integer; Ch: Char);
    function IsSolid(C, R: Integer): Boolean;
    function CountOf(Ch: Char): Integer;
    { finds a marker such as a start position, and puts Fill there }
    function Take(Ch, Fill: Char; out C, R: Integer): Boolean;
    function CellOf(V: Single): Integer;
    function CentreOf(Cell: Integer): Single;
    function BoxHits(X, Y, HalfW, HalfH: Single): Boolean;
    { free movement by the sprite's velocity, stopping at walls; True when it was stopped }
    function MoveSprite(S: TSprite; Dt: Single): Boolean;
    { keep the camera centred on a point without showing beyond the map }
    procedure Follow(X, Y: Single);
    procedure Draw;
  end;

  { Movement along the corridors of a maze: turns happen at cell centres.  The sprite must start
    on a cell centre. }
  TGridMover = record
    Dir, Want: TDir;           { where it is going, and where it would like to go }
    procedure Reset;
    procedure Step(Map: TTileMap; S: TSprite; Speed, Dt: Single);
  end;

const
  DirX: array[TDir] of Integer = (0, -1, 1, 0, 0);
  DirY: array[TDir] of Integer = (0, 0, 0, -1, 1);
  Opposite: array[TDir] of TDir = (dNone, dRight, dLeft, dDown, dUp);

implementation

constructor TTileMap.Create(const Lines: array of string; TileSize: Integer);
var
  I: Integer;
begin
  Size := TileSize;
  Rows := Length(Lines);
  SetLength(FCells, Rows);
  for I := 0 to Rows - 1 do
  begin
    FCells[I] := Lines[I];
    Cols := Max(Cols, Length(Lines[I]));
  end;
  for I := 0 to Rows - 1 do
    while Length(FCells[I]) < Cols do FCells[I] := FCells[I] + ' ';
  Solid := ['#'];
  Outside := '#';
end;

procedure TTileMap.SetImage(Ch: Char; Image: TImage; Frame: Integer);
begin
  FImage[Ch] := Image;
  FFrame[Ch] := Frame;
end;

function TTileMap.At(C, R: Integer): Char;
begin
  if (C < 0) or (R < 0) or (C >= Cols) or (R >= Rows) then Exit(Outside);
  Result := FCells[R][C + 1];
end;

procedure TTileMap.SetAt(C, R: Integer; Ch: Char);
begin
  if (C >= 0) and (R >= 0) and (C < Cols) and (R < Rows) then FCells[R][C + 1] := Ch;
end;

function TTileMap.IsSolid(C, R: Integer): Boolean;
begin
  Result := At(C, R) in Solid;
end;

function TTileMap.CountOf(Ch: Char): Integer;
var
  C, R: Integer;
begin
  Result := 0;
  for R := 0 to Rows - 1 do
    for C := 0 to Cols - 1 do
      if At(C, R) = Ch then Inc(Result);
end;

function TTileMap.Take(Ch, Fill: Char; out C, R: Integer): Boolean;
var
  X, Y: Integer;
begin
  C := 0; R := 0;
  for Y := 0 to Rows - 1 do
    for X := 0 to Cols - 1 do
      if At(X, Y) = Ch then
      begin
        C := X; R := Y;
        SetAt(X, Y, Fill);
        Exit(True);
      end;
  Result := False;
end;

function TTileMap.CellOf(V: Single): Integer;
begin
  Result := Floor(V / Size);
end;

function TTileMap.CentreOf(Cell: Integer): Single;
begin
  Result := Cell * Size + Size / 2;
end;

function TTileMap.BoxHits(X, Y, HalfW, HalfH: Single): Boolean;
const
  Eps = 0.001;   { touching a wall is not being in it }
var
  C, R: Integer;
begin
  for R := CellOf(Y - HalfH + Eps) to CellOf(Y + HalfH - Eps) do
    for C := CellOf(X - HalfW + Eps) to CellOf(X + HalfW - Eps) do
      if IsSolid(C, R) then Exit(True);
  Result := False;
end;

function TTileMap.MoveSprite(S: TSprite; Dt: Single): Boolean;
var
  Stopped: Boolean;

  { one axis at a time, so that a sprite slides along a wall; small steps, so that it
    cannot jump through one }
  procedure Axis(var V: Single; Dist: Single);
  var
    Stp, Old: Single;
  begin
    while Dist <> 0 do
    begin
      Stp := EnsureRange(Dist, -1, 1);
      Old := V;
      V := V + Stp;
      if BoxHits(S.X, S.Y, S.HalfW, S.HalfH) then
      begin
        V := Old;
        Stopped := True;
        Exit;
      end;
      Dist := Dist - Stp;
    end;
  end;

begin
  Stopped := False;
  Axis(S.X, S.VX * Dt);
  Axis(S.Y, S.VY * Dt);
  Result := Stopped;
end;

procedure TTileMap.Follow(X, Y: Single);
begin
  CamX := Round(EnsureRange(X - ScreenW / 2, 0, Max(0, Cols * Size - ScreenW)));
  CamY := Round(EnsureRange(Y - ScreenH / 2, 0, Max(0, Rows * Size - ScreenH)));
end;

procedure TTileMap.Draw;
var
  C, R: Integer;
  Ch: Char;
begin
  for R := Max(0, CellOf(CamY)) to Min(Rows - 1, CellOf(CamY + ScreenH)) do
    for C := Max(0, CellOf(CamX)) to Min(Cols - 1, CellOf(CamX + ScreenW)) do
    begin
      Ch := At(C, R);
      if FImage[Ch] <> nil then
        FImage[Ch].Draw(C * Size - CamX, R * Size - CamY, FFrame[Ch]);
    end;
end;

procedure TGridMover.Reset;
begin
  Dir := dNone;
  Want := dNone;
end;

procedure TGridMover.Step(Map: TTileMap; S: TSprite; Speed, Dt: Single);
const
  Eps = 0.01;
var
  Left, Gap: Single;
  C, R: Integer;

  { distance to the next cell centre ahead }
  function Ahead(V: Single; Sign: Integer): Single;
  var
    N: Single;
  begin
    N := (V - Map.Size / 2) / Map.Size;
    if Sign > 0 then Result := Map.CentreOf(Floor(N + Eps / Map.Size) + 1) - V
    else Result := V - Map.CentreOf(Ceil(N - Eps / Map.Size) - 1);
  end;

begin
  Left := Speed * Dt;
  { turning back needs no junction }
  if (Want <> dNone) and (Want = Opposite[Dir]) then Dir := Want;
  while Left > 0 do
  begin
    C := Map.CellOf(S.X);
    R := Map.CellOf(S.Y);
    if (Abs(S.X - Map.CentreOf(C)) < Eps) and (Abs(S.Y - Map.CentreOf(R)) < Eps) then
    begin
      S.X := Map.CentreOf(C);
      S.Y := Map.CentreOf(R);
      if (Want <> dNone) and not Map.IsSolid(C + DirX[Want], R + DirY[Want]) then Dir := Want;
      if Map.IsSolid(C + DirX[Dir], R + DirY[Dir]) then Dir := dNone;
    end;
    if Dir = dNone then Break;
    if DirX[Dir] <> 0 then Gap := Ahead(S.X, DirX[Dir]) else Gap := Ahead(S.Y, DirY[Dir]);
    Gap := Min(Gap, Left);
    S.X := S.X + DirX[Dir] * Gap;
    S.Y := S.Y + DirY[Dir] * Gap;
    Left := Left - Gap;
  end;
end;

end.
