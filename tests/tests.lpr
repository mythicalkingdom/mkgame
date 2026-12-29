{ Checks of the parts that need no window: tile maps, maze movement, sprite lists. }
program tests;

{$mode objfpc}{$H+}

uses
  SysUtils, mgTiles, mgSprite;

var
  Failed: Integer = 0;

procedure Check(Ok: Boolean; const What: string);
begin
  if Ok then Exit;
  Inc(Failed);
  WriteLn('FAIL  ', What);
end;

function Near_(A, B: Single): Boolean;
begin
  Result := Abs(A - B) < 0.05;
end;

var
  M: TTileMap;
  S: TSprite;
  G: TGridMover;
  L: TSpriteList;
  I, C, R: Integer;
begin
  M := TTileMap.Create(['#####', '#P..#', '###.#', '#####'], 16);
  Check((M.Cols = 5) and (M.Rows = 4), 'map size');
  Check(M.IsSolid(-1, 0) and M.IsSolid(9, 9), 'outside is solid');
  Check(M.Take('P', ' ', C, R) and (C = 1) and (R = 1), 'take a marker');
  Check(M.At(1, 1) = ' ', 'marker replaced');
  Check(M.CountOf('.') = 3, 'count');

  { free movement stops at a wall, even with a huge step }
  S := TSprite.Create(nil, 24, 24);
  S.HalfW := 6; S.HalfH := 6;
  S.VX := 100000;
  Check(M.MoveSprite(S, 1), 'movement reports the wall');
  Check((S.X <= 58) and (S.X > 56), 'no tunnelling: ' + FloatToStr(S.X));
  Check(Near_(S.Y, 24), 'other axis untouched');

  { maze movement: along the corridor, stop at its end, turn only at a cell centre }
  S.X := 24; S.Y := 24;
  G.Reset;
  G.Want := dRight;
  G.Step(M, S, 10, 1);
  Check(Near_(S.X, 34) and (G.Dir = dRight), 'moves');
  G.Want := dDown;                     { nothing below until column 3 }
  G.Step(M, S, 10, 1);
  Check(Near_(S.X, 44) and Near_(S.Y, 24), 'keeps going until the turn');
  G.Step(M, S, 20, 1);
  Check(Near_(S.X, 56) and Near_(S.Y, 32) and (G.Dir = dDown), 'turns at the junction: ' +
    FloatToStr(S.X) + ',' + FloatToStr(S.Y));
  G.Step(M, S, 1000, 1);
  Check(Near_(S.Y, 40) and (G.Dir = dNone), 'stops at the end: ' + FloatToStr(S.Y));
  G.Want := dUp;
  G.Step(M, S, 4, 1);
  G.Want := dDown;
  G.Step(M, S, 2, 1);
  Check(Near_(S.Y, 38), 'turns back between cells');
  { many small steps must not stick on a cell centre }
  S.X := 24; S.Y := 24;
  G.Reset;
  G.Want := dRight;
  for I := 1 to 120 do G.Step(M, S, 16, 1 / 60);
  Check(Near_(S.X, 56), 'small steps arrive: ' + FloatToStr(S.X));
  S.Free;
  M.Free;

  L := TSpriteList.Create;
  S := L.Add(TSprite.Create(nil, 0, 0, 1));
  S.HalfW := 4; S.HalfH := 4;
  L.Add(TSprite.Create(nil, 6, 0, 2)).HalfW := 4;
  L[1].HalfH := 4;
  Check(L.Hit(S, 2) = L[1], 'overlap found');
  Check(L.Hit(S, 1) = nil, 'does not hit itself');
  L[1].Alive := False;
  Check(L.Hit(S, 2) = nil, 'the dead are not hit');
  L.Sweep;
  Check(L.Count = 1, 'sweep');
  L.Free;

  if Failed = 0 then WriteLn('all tests passed') else Halt(1);
end.
