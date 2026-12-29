{ Star Sweep: a swaying formation that dives at the player. }
unit uShooter;

{$mode objfpc}{$H+}

interface

uses
  mgApp, mgGfx, mgInput, mgSprite, mgSound, mgStore;

type
  TShooter = class(TScene)
  private
    ShipImg, BugImg, ShotImg, SparkImg: TImage;
    Sprites: TSpriteList;
    Ship: TSprite;
    Shoot, Boom, Lost: TSound;
    Stars: array[0..79] of record X, Y, Speed: Single; end;
    Score, Best, Lives, Wave: Integer;
    Sway, DiveIn, Safe: Single;
    procedure NewWave;
    procedure Burst(X, Y: Single);
    procedure Enlarge(S: TSprite);
    function SwayWidth: Single;
  public
    procedure Enter; override;
    destructor Destroy; override;
    procedure Update(Dt: Single); override;
    procedure Draw; override;
    procedure Suspend; override;
  end;

implementation

const
  tShip = 1; tBug = 2; tShot = 3; tSpark = 4;

type
  TDiver = class(TSprite)
    HomeX, HomeY: Single;
    Diving: Boolean;
  end;

{ the art is small: draw it, and hit it, at twice the size }
procedure TShooter.Enlarge(S: TSprite);
begin
  S.Scale := 2;
  S.HalfW := S.HalfW * 2;
  S.HalfH := S.HalfH * 2;
end;

{ the formation sways less on a narrow screen }
function TShooter.SwayWidth: Single;
begin
  Result := ScreenW / 2 - 156;
  if Result > 48 then Result := 48;
end;

procedure TShooter.NewWave;
var
  R, C: Integer;
  B: TDiver;
begin
  Inc(Wave);
  for R := 0 to 2 do
    for C := 0 to 8 do
    begin
      B := TDiver.Create(BugImg, ScreenW / 2 + (C - 4) * 36, 40 + R * 30, tBug);
      Enlarge(B);
      B.HomeX := B.X;
      B.HomeY := B.Y;
      B.FPS := 3;
      Sprites.Add(B);
    end;
  DiveIn := 2;
end;

procedure TShooter.Burst(X, Y: Single);
var
  I: Integer;
  S: TSprite;
begin
  for I := 0 to 7 do
  begin
    S := Sprites.Add(TSprite.Create(SparkImg, X, Y, tSpark));
    Enlarge(S);
    S.VX := (Random - 0.5) * 240;
    S.VY := (Random - 0.5) * 240;
  end;
  Boom.Play;
end;

procedure TShooter.Enter;
var
  I: Integer;
begin
  ShipImg := TImage.FromArt([
    '.....ww.....',
    '.....ww.....',
    '....wccw....',
    '....wccw....',
    '.r.wwwwww.r.',
    '.rwwwwwwwwr.',
    'wwwwbwwbwwww',
    'wwwbbwwbbwww',
    'ww..rrrr..ww',
    'w....yy....w']);
  BugImg := TImage.FromArt([
    'm..........m',
    '.m..gggg..m.',
    '..mggggggm..',
    '..gwkggkwg..',
    '..gggggggg..',
    '...gyyyyg...',
    '..g.g..g.g..',
    '.g..g..g..g.',

    '............',
    '....gggg....',
    'm..gggggg..m',
    '.mgwkggkwgm.',
    '..gggggggg..',
    '...gyyyyg...',
    '...g.gg.g...',
    '....g..g....'], 8);
  ShotImg := TImage.FromArt(['yy', 'yy', 'oo', 'oo', 'r.']);
  SparkImg := TImage.FromArt(['yo', 'oy']);
  Shoot := TSound.Tone(900, 200, 90);
  Boom := TSound.Tone(3000, 200, 180, wvNoise, 0.15);
  Lost := TSound.Tone(300, 40, 600, wvTriangle, 0.3);
  Sprites := TSpriteList.Create;
  Ship := Sprites.Add(TSprite.Create(ShipImg, ScreenW / 2, ScreenH - 24, tShip));
  Enlarge(Ship);
  Ship.HalfW := 8;
  for I := 0 to High(Stars) do
  begin
    Stars[I].X := Random(ScreenW);
    Stars[I].Y := Random(ScreenH);
    Stars[I].Speed := 16 + Random(60);
  end;
  Lives := 3;
  Best := StoreInt('shooter.best', 0);
  NewWave;
end;

destructor TShooter.Destroy;
begin
  Sprites.Free;
  ShipImg.Free; BugImg.Free; ShotImg.Free; SparkImg.Free;
  Shoot.Free; Boom.Free; Lost.Free;
  inherited;
end;

procedure TShooter.Update(Dt: Single);
var
  I, N: Integer;
  S, Other: TSprite;
  B: TDiver;
begin
  if Pressed(btStart) then PushScene(TPauseScene.Create);
  for I := 0 to High(Stars) do
  begin
    Stars[I].Y := Stars[I].Y + Stars[I].Speed * Dt;
    if Stars[I].Y >= ScreenH then Stars[I].Y := 0;
  end;
  if Lives = 0 then
  begin
    if Pressed(btFire) then GoScene(TShooter.Create);
    Exit;
  end;

  Sway := Sway + Dt;
  Ship.X := Ship.X + AxisX * 260 * Dt;
  if Ship.X < 12 then Ship.X := 12;
  if Ship.X > ScreenW - 12 then Ship.X := ScreenW - 12;
  if Safe > 0 then Safe := Safe - Dt;
  Ship.Visible := (Safe <= 0) or (Trunc(Safe * 10) and 1 = 0);

  { fire: one press or holding the button, two shots on screen at most }
  if Held(btFire) and (Sprites.CountTag(tShot) < 2) and (Pressed(btFire) or (Sprites.CountTag(tShot) = 0)) then
  begin
    S := Sprites.Add(TSprite.Create(ShotImg, Ship.X, Ship.Y - 16, tShot));
    Enlarge(S);
    S.VY := -440;
    Shoot.Play;
  end;

  DiveIn := DiveIn - Dt;
  if (DiveIn <= 0) and (Sprites.CountTag(tBug) > 0) then
  begin
    N := Random(Sprites.CountTag(tBug));
    for I := 0 to Sprites.Count - 1 do
      if Sprites[I].Alive and (Sprites[I].Tag = tBug) then
      begin
        if N = 0 then
        begin
          B := TDiver(Sprites[I]);
          if not B.Diving then
          begin
            B.Diving := True;
            B.VX := (Ship.X - B.X) / 2;
            B.VY := 120 + Wave * 16;
          end;
          Break;
        end;
        Dec(N);
      end;
    DiveIn := 1.5 / (1 + Wave * 0.2);
  end;

  Sprites.Update(Dt);
  for I := 0 to Sprites.Count - 1 do
  begin
    S := Sprites[I];
    if not S.Alive then Continue;
    case S.Tag of
      tBug:
        begin
          B := TDiver(S);
          if not B.Diving then
            B.X := B.HomeX + Sin(Sway) * SwayWidth
          else if B.Y > ScreenH + 16 then
          begin
            { off the bottom: back to its place }
            B.Diving := False;
            B.VX := 0; B.VY := 0;
            B.Y := B.HomeY;
          end;
          if (Safe <= 0) and B.Overlaps(Ship) then
          begin
            B.Alive := False;
            Burst(Ship.X, Ship.Y);
            Lost.Play;
            Dec(Lives);
            Safe := 2;
            if (Lives = 0) and (Score > Best) then
            begin
              Best := Score;
              SetStoreInt('shooter.best', Best);
            end;
          end;
        end;
      tShot:
        begin
          Other := Sprites.Hit(S, tBug);
          if Other <> nil then
          begin
            S.Alive := False;
            Other.Alive := False;
            Burst(Other.X, Other.Y);
            Inc(Score, 10);
          end
          else if S.Y < -16 then
            S.Alive := False;
        end;
      tSpark:
        if S.Age > 0.4 then S.Alive := False;
    end;
  end;
  Sprites.Sweep;
  if Sprites.CountTag(tBug) = 0 then NewWave;
end;

procedure TShooter.Draw;
var
  I: Integer;
  S: string;
begin
  Clear($FF080A18);
  for I := 0 to High(Stars) do FillRect(Round(Stars[I].X), Round(Stars[I].Y), 2, 2, $FF8890B0);
  Sprites.Draw;
  Str(Score, S);
  DrawText(8, 8, 'SCORE ' + S, $FFFFFFFF, 2);
  Str(Best, S);
  DrawText(ScreenW - 176, 8, 'BEST ' + S, $FFFFFFFF, 2);
  Str(Lives, S);
  DrawText(8, ScreenH - 24, S, $FFFFFFFF, 2);
  if Lives = 0 then
  begin
    DrawTextCentered(ScreenH div 2 - 24, 'GAME OVER', $FFF0C040, 4);
    DrawTextCentered(ScreenH div 2 + 24, 'fire to play again', $FFFFFFFF, 2);
  end;
end;

procedure TShooter.Suspend;
begin
  if Lives > 0 then PushScene(TPauseScene.Create);
end;

end.
