{ Sprites and lists of them: movement, animation, drawing order and collisions. }
unit mgSprite;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, mgGfx;

type
  TSprite = class
  public
    X, Y: Single;              { centre, in world coordinates }
    VX, VY: Single;            { pixels per second }
    HalfW, HalfH: Single;      { half the size of the collision box }
    Image: TImage;             { not owned }
    Frame: Integer;
    FirstFrame, FrameCount: Integer;
    FPS: Single;               { 0 = not animated }
    Scale, Angle: Single;
    FlipX, Visible: Boolean;
    Alive: Boolean;            { False: the list frees it at its next Sweep }
    Layer: Integer;            { higher layers are drawn later }
    Tag: Integer;              { the game's own: what kind of thing this is }
    Age: Single;               { seconds since it was made }
    constructor Create(AImage: TImage; AX, AY: Single; ATag: Integer = 0); virtual;
    procedure Update(Dt: Single); virtual;
    procedure Draw; virtual;
    function Overlaps(Other: TSprite): Boolean;
    { the line the thing stands on, for drawing near things over far ones }
    function FootY: Single;
  end;

  TSpriteList = class
  private
    FItems: TFPList;
    function GetItem(I: Integer): TSprite;
  public
    { draw things lower on the screen over things higher up (tilted and isometric views) }
    DepthSort: Boolean;
    constructor Create;
    destructor Destroy; override;
    function Add(S: TSprite): TSprite;
    function Count: Integer;
    function CountTag(Tag: Integer): Integer;
    { the first living sprite with this tag that touches S, or nil }
    function Hit(S: TSprite; Tag: Integer): TSprite;
    procedure Update(Dt: Single);
    procedure Draw;
    procedure Sweep;           { free the dead ones }
    procedure Clear;
    property Items[I: Integer]: TSprite read GetItem; default;
  end;

implementation

constructor TSprite.Create(AImage: TImage; AX, AY: Single; ATag: Integer);
begin
  Image := AImage;
  X := AX; Y := AY; Tag := ATag;
  Scale := 1; Alive := True; Visible := True; FrameCount := 1;
  if Image <> nil then
  begin
    HalfW := Image.W / 2;
    HalfH := Image.H / 2;
    FrameCount := Image.Count;
  end;
end;

procedure TSprite.Update(Dt: Single);
begin
  Age := Age + Dt;
  X := X + VX * Dt;
  Y := Y + VY * Dt;
  if (FPS > 0) and (FrameCount > 0) then Frame := FirstFrame + Trunc(Age * FPS) mod FrameCount;
end;

procedure TSprite.Draw;
begin
  if Visible and (Image <> nil) then
    Image.Draw(X - CamX - Image.W * Scale / 2, Y - CamY - Image.H * Scale / 2,
      Frame, FlipX, Angle, Scale);
end;

function TSprite.Overlaps(Other: TSprite): Boolean;
begin
  Result := (Abs(X - Other.X) < HalfW + Other.HalfW) and (Abs(Y - Other.Y) < HalfH + Other.HalfH);
end;

function TSprite.FootY: Single;
begin
  if Image <> nil then Result := Y + Image.H * Scale / 2 else Result := Y + HalfH;
end;

constructor TSpriteList.Create;
begin
  FItems := TFPList.Create;
end;

destructor TSpriteList.Destroy;
begin
  Clear;
  FItems.Free;
  inherited;
end;

function TSpriteList.GetItem(I: Integer): TSprite;
begin
  Result := TSprite(FItems[I]);
end;

function TSpriteList.Add(S: TSprite): TSprite;
begin
  FItems.Add(S);
  Result := S;
end;

function TSpriteList.Count: Integer;
begin
  Result := FItems.Count;
end;

function TSpriteList.CountTag(Tag: Integer): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Count - 1 do
    if Items[I].Alive and (Items[I].Tag = Tag) then Inc(Result);
end;

function TSpriteList.Hit(S: TSprite; Tag: Integer): TSprite;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do
    if (Items[I] <> S) and Items[I].Alive and (Items[I].Tag = Tag) and Items[I].Overlaps(S) then
      Exit(Items[I]);
  Result := nil;
end;

procedure TSpriteList.Update(Dt: Single);
var
  I, N: Integer;
begin
  N := Count;   { sprites added during the update start next time }
  for I := 0 to N - 1 do
    if Items[I].Alive then Items[I].Update(Dt);
end;

procedure TSpriteList.Draw;
var
  Order: array of TSprite;
  I, J: Integer;
  S: TSprite;

  function Before(A, B: TSprite): Boolean;
  begin
    Result := (A.Layer < B.Layer) or
      ((A.Layer = B.Layer) and DepthSort and (A.FootY < B.FootY));
  end;

begin
  SetLength(Order, Count);
  { insertion sort: keeps the order of equals, and is quick on a nearly sorted list }
  for I := 0 to Count - 1 do
  begin
    S := Items[I];
    J := I;
    while (J > 0) and Before(S, Order[J - 1]) do
    begin
      Order[J] := Order[J - 1];
      Dec(J);
    end;
    Order[J] := S;
  end;
  for I := 0 to High(Order) do
    if Order[I].Alive then Order[I].Draw;
end;

procedure TSpriteList.Sweep;
var
  I: Integer;
begin
  for I := Count - 1 downto 0 do
    if not Items[I].Alive then
    begin
      Items[I].Free;
      FItems.Delete(I);
    end;
end;

procedure TSpriteList.Clear;
var
  I: Integer;
begin
  for I := 0 to Count - 1 do Items[I].Free;
  FItems.Clear;
end;

end.
