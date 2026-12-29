{ Yard Work: stand up a row of fence posts in a tilted view while a dog runs about knocking
  them flat.  Shows a scrolling map, drawing in depth order, and size by distance. }
unit uYard;

{$mode objfpc}{$H+}

interface

uses
  mgApp, mgGfx, mgInput, mgSprite, mgSound, mgTiles;

type
  TYard = class(TScene)
  private
    Map: TTileMap;
    GrassImg, HedgeImg, TreeImg, ManImg, DogImg, PostImg, FlatImg: TImage;
    Sprites: TSpriteList;
    Man, Dog: TSprite;
    Put, Knock, Won: TSound;
    Turn, Time_: Single;
    Done: Boolean;
    procedure Perspective(S: TSprite);
    function Standing: Integer;
  public
    procedure Enter; override;
    destructor Destroy; override;
    procedure Update(Dt: Single); override;
    procedure Draw; override;
    procedure Suspend; override;
  end;

implementation

const
  T = 16;
  Goal = 12;
  tPost = 1; tFlat = 2; tOther = 3;

procedure TYard.Perspective(S: TSprite);
begin
  { farther up the yard is farther away }
  S.Scale := 2 * (0.7 + 0.6 * S.Y / (Map.Rows * T));
end;

function TYard.Standing: Integer;
begin
  Result := Sprites.CountTag(tPost);
end;

procedure TYard.Enter;
var
  Lines: array[0..47] of string;
  R, C, I: Integer;
  S: TSprite;
begin
  GrassImg := TImage.FromArt([
    'gggggggggggggggg', 'gggggggggggggggg', 'ggyggggggggggggg', 'gggggggggggggggg',
    'gggggggggggggggg', 'gggggggggggggggg', 'gggggggggggkgggg', 'gggggggggggggggg',
    'gggggggggggggggg', 'gggggkgggggggggg', 'gggggggggggggggg', 'gggggggggggggggg',
    'ggggggggggggggyg', 'gggggggggggggggg', 'gggggggggggggggg', 'gggggggggggggggg']);
  HedgeImg := TImage.FromArt([
    'kkkkkkkkkkkkkkkk', 'kgkgkgkgkgkgkgkg', 'gkgkgkgkgkgkgkgk', 'kgkgkgkgkgkgkgkg',
    'gkgkgkgkgkgkgkgk', 'kgkgkgkgkgkgkgkg', 'gkgkgkgkgkgkgkgk', 'kgkgkgkgkgkgkgkg',
    'gkgkgkgkgkgkgkgk', 'kgkgkgkgkgkgkgkg', 'gkgkgkgkgkgkgkgk', 'kgkgkgkgkgkgkgkg',
    'gkgkgkgkgkgkgkgk', 'kgkgkgkgkgkgkgkg', 'kkkkkkkkkkkkkkkk', 'kkkkkkkkkkkkkkkk']);
  TreeImg := TImage.FromArt([
    '.....kkkkkk.....', '...kkggggggkk...', '..kggggyggggggk.', '.kgggggggggyggk.',
    '.kggyggggggggggk', 'kggggggggggggggk', 'kggggggyggggyggk', '.kggggggggggggk.',
    '..kkggggggggkk..', '....kkknnkkk....', '......knnk......', '......knnk......',
    '......knnk......', '.....knnnnk.....']);
  ManImg := TImage.FromArt([
    '....rrrr....', '...rrrrrr...', '...ssssss...', '...skssks...', '....ssss....',
    '..bbbbbbbb..', '.sbbbbbbbbs.', '.s.bbbbbb.s.', '...bbbbbb...', '...dd..dd...',
    '...dd..dd...', '..kkk..kkk..']);
  DogImg := TImage.FromArt([
    '..........nn..', '.........nnnn.', 'n........nkwn.', 'n.nnnnnnnnnnnk',
    '.nnnnnnnnnnn..', '.nnnnnnnnnn...', '.n.n....n.n...', '.k.k....k.k...']);
  PostImg := TImage.FromArt([
    '..kk..', '.kwwk.', '.kwwk.', '.kllk.', '.kwwk.', '.kwwk.', '.kllk.', '.kwwk.',
    '.kwwk.', 'kkkkkk']);
  FlatImg := TImage.FromArt(['.kkkkkkkk.', 'kwwlwwwlwk', '.kkkkkkkk.']);
  Put := TSound.Tone(200, 400, 80, wvTriangle, 0.3);
  Knock := TSound.Tone(900, 100, 150, wvNoise, 0.12);
  Won := TSound.Tone(400, 900, 500, wvSquare, 0.1);

  for R := 0 to High(Lines) do
  begin
    Lines[R] := StringOfChar(' ', 80);
    for C := 1 to 80 do
      if (R = 0) or (R = High(Lines)) or (C = 1) or (C = 80) then Lines[R][C] := '#';
  end;
  Map := TTileMap.Create(Lines, T);
  Map.SetImage(' ', GrassImg);
  Map.SetImage('#', HedgeImg);

  Sprites := TSpriteList.Create;
  Sprites.DepthSort := True;
  for I := 0 to 69 do
  begin
    S := Sprites.Add(TSprite.Create(TreeImg, 96 + Random(1088), 80 + Random(630), tOther));
    Perspective(S);
  end;
  Man := Sprites.Add(TSprite.Create(ManImg, 640, 384, tOther));
  Man.HalfW := 8; Man.HalfH := 8;
  Dog := Sprites.Add(TSprite.Create(DogImg, 200, 200, tOther));
  Dog.HalfW := 12; Dog.HalfH := 8;
  Time_ := 0;
end;

destructor TYard.Destroy;
begin
  Sprites.Free;
  Map.Free;
  GrassImg.Free; HedgeImg.Free; TreeImg.Free; ManImg.Free; DogImg.Free; PostImg.Free; FlatImg.Free;
  Put.Free; Knock.Free; Won.Free;
  inherited;
end;

procedure TYard.Update(Dt: Single);
var
  S, Near_: TSprite;
  Dir: Integer;
begin
  if Pressed(btStart) then PushScene(TPauseScene.Create);
  if Done then
  begin
    if Pressed(btFire) then GoScene(TYard.Create);
    Exit;
  end;
  Time_ := Time_ + Dt;

  Man.VX := AxisX * 160;
  Man.VY := AxisY * 120;    { depth is foreshortened }
  if AxisX < 0 then Man.FlipX := True;
  if AxisX > 0 then Man.FlipX := False;
  Map.MoveSprite(Man, Dt);
  Perspective(Man);

  { a post goes down in front of you, or a flat one is stood up again }
  if Pressed(btFire) then
  begin
    Near_ := Sprites.Hit(Man, tFlat);
    if Near_ <> nil then Near_.Alive := False;
    if Man.FlipX then Dir := -1 else Dir := 1;
    S := TSprite.Create(PostImg, Man.X + Dir * 20, Man.Y, tPost);
    S.HalfW := 6; S.HalfH := 6;
    Perspective(S);
    if Map.BoxHits(S.X, S.Y, S.HalfW, S.HalfH) or (Sprites.Hit(S, tPost) <> nil) then
      S.Free
    else
    begin
      Sprites.Add(S);
      Put.Play;
    end;
  end;

  Turn := Turn - Dt;
  if Turn <= 0 then
  begin
    Turn := 0.6 + Random;
    Dog.VX := (Random - 0.5) * 220;
    Dog.VY := (Random - 0.5) * 160;
    { now and then it goes for a post }
    if (Standing > 0) and (Random < 0.4) then
    begin
      Dog.VX := (Man.X - Dog.X) * 0.6;
      Dog.VY := (Man.Y - Dog.Y) * 0.6;
    end;
  end;
  if Map.MoveSprite(Dog, Dt) then Turn := 0;
  Dog.FlipX := Dog.VX < 0;
  Perspective(Dog);

  { the first moments after a post is stood up, the dog has not noticed it }
  Near_ := Sprites.Hit(Dog, tPost);
  if (Near_ <> nil) and (Near_.Age > 1) then
  begin
    Near_.Alive := False;
    S := Sprites.Add(TSprite.Create(FlatImg, Near_.X, Near_.Y + 6, tFlat));
    Perspective(S);
    Knock.Play;
  end;

  for Dir := 0 to Sprites.Count - 1 do
    if Sprites[Dir].Tag = tPost then Sprites[Dir].Age := Sprites[Dir].Age + Dt;
  Sprites.Sweep;
  if Standing >= Goal then
  begin
    Done := True;
    Won.Play;
  end;
  Map.Follow(Man.X, Man.Y);
end;

procedure TYard.Draw;
var
  A, B: string;
begin
  Clear($FF000000);
  Map.Follow(Man.X, Man.Y);
  Map.Draw;
  Sprites.Draw;
  Str(Standing, A);
  Str(Goal, B);
  DrawText(8, 8, 'POSTS ' + A + '/' + B, $FFFFFFFF, 2);
  Str(Trunc(Time_), A);
  DrawText(ScreenW - 80, 8, A, $FFFFFFFF, 2);
  if Done then
  begin
    DrawTextCentered(ScreenH div 2 - 24, 'FENCE UP!', $FFF0C040, 4);
    DrawTextCentered(ScreenH div 2 + 24, 'fire to play again', $FFFFFFFF, 2);
  end;
end;

procedure TYard.Suspend;
begin
  if not Done then PushScene(TPauseScene.Create);
end;

end.
