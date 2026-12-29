{ Drawing: images (from text art or BMP sheets), rectangles, text and the camera. }
unit mgGfx;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, ctypes, SDL3;

type
  TColor = LongWord;   { $AARRGGBB }

  { A picture, or a sheet of equally sized frames numbered left to right, top to bottom. }
  TImage = class
  private
    FTex: PSDL_Texture;
    FCols: Integer;
    procedure Init(Tex: PSDL_Texture; AFrameW, AFrameH: Integer);
  public
    W, H: Integer;      { size of one frame }
    Count: Integer;     { number of frames }
    { Each string is one row of pixels, coloured by ArtColor; '.' and ' ' are clear.
      FrameH > 0 cuts the rows into several frames of that height. }
    constructor FromArt(const Rows: array of string; FrameH: Integer = 0);
    { A BMP from the assets; magenta (255,0,255) is clear.  0 = the whole picture is one frame. }
    constructor Load(const Name: string; FrameW: Integer = 0; FrameH: Integer = 0);
    destructor Destroy; override;
    { X, Y are screen coordinates of the top left corner. }
    procedure Draw(X, Y: Single; Frame: Integer = 0; FlipX: Boolean = False;
      Angle: Single = 0; Scale: Single = 1);
  end;

var
  Renderer: PSDL_Renderer;
  ScreenW, ScreenH: Integer;
  CamX, CamY: Single;   { subtracted when sprites and tile maps are drawn }
  ArtColor: array[Char] of TColor;

procedure Clear(C: TColor);
procedure FillRect(X, Y, W, H: Single; C: TColor);
procedure FrameRect(X, Y, W, H: Single; C: TColor);
{ The built in font: a character is 8 * Scale wide and 16 * Scale high.  Even scales use the
  16x32 drawing of it, so Scale 1 and 2 are as fine as the screen allows. }
procedure DrawText(X, Y: Single; const S: string; C: TColor = $FFFFFFFF; Scale: Integer = 1);
procedure DrawTextCentered(Y: Single; const S: string; C: TColor = $FFFFFFFF; Scale: Integer = 1);
procedure SaveScreen(const FileName: string);
procedure FreeFonts;   { called by mgApp before the renderer goes }

implementation

uses
  mgStore;

{$I mgfontdata.inc}

var
  FontImg: array[Boolean] of TImage;   { small, big }

procedure SetColor(C: TColor);
begin
  SDL_SetRenderDrawColor(Renderer, (C shr 16) and $FF, (C shr 8) and $FF, C and $FF, C shr 24);
end;

procedure TImage.Init(Tex: PSDL_Texture; AFrameW, AFrameH: Integer);
var
  TW, TH: cfloat;
begin
  if Tex = nil then raise Exception.Create('texture: ' + StrPas(SDL_GetError));
  FTex := Tex;
  SDL_SetTextureBlendMode(FTex, SDL_BLENDMODE_BLEND);
  SDL_SetTextureScaleMode(FTex, SDL_SCALEMODE_NEAREST);
  SDL_GetTextureSize(FTex, @TW, @TH);
  if AFrameW > 0 then W := AFrameW else W := Round(TW);
  if AFrameH > 0 then H := AFrameH else H := Round(TH);
  FCols := Round(TW) div W;
  Count := FCols * (Round(TH) div H);
end;

constructor TImage.FromArt(const Rows: array of string; FrameH: Integer);
var
  Pix: array of LongWord;
  X, Y, AW, AH: Integer;
  Tex: PSDL_Texture;
begin
  AH := Length(Rows);
  AW := Length(Rows[0]);
  SetLength(Pix, AW * AH);
  for Y := 0 to AH - 1 do
    for X := 0 to AW - 1 do
      if X < Length(Rows[Y]) then Pix[Y * AW + X] := ArtColor[Rows[Y][X + 1]];
  Tex := SDL_CreateTexture(Renderer, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STATIC, AW, AH);
  if Tex <> nil then SDL_UpdateTexture(Tex, nil, @Pix[0], AW * 4);
  Init(Tex, AW, FrameH);
end;

constructor TImage.Load(const Name: string; FrameW, FrameH: Integer);
var
  Surf: PSDL_Surface;
  Tex: PSDL_Texture;
begin
  Surf := SDL_LoadBMP(PAnsiChar(AnsiString(AssetPath(Name))));
  if Surf = nil then raise Exception.Create(Name + ': ' + StrPas(SDL_GetError));
  SDL_SetSurfaceColorKey(Surf, True, SDL_MapSurfaceRGB(Surf, 255, 0, 255));
  Tex := SDL_CreateTextureFromSurface(Renderer, Surf);
  SDL_DestroySurface(Surf);
  Init(Tex, FrameW, FrameH);
end;

destructor TImage.Destroy;
begin
  if FTex <> nil then SDL_DestroyTexture(FTex);
  inherited;
end;

procedure TImage.Draw(X, Y: Single; Frame: Integer; FlipX: Boolean; Angle: Single; Scale: Single);
var
  Src, Dst: TSDL_FRect;
  Flip: TSDL_FlipMode;
begin
  Src.x := (Frame mod FCols) * W;
  Src.y := (Frame div FCols) * H;
  Src.w := W;
  Src.h := H;
  { whole pixels, so that pixel art does not shimmer }
  Dst.x := Round(X);
  Dst.y := Round(Y);
  Dst.w := Round(W * Scale);
  Dst.h := Round(H * Scale);
  if FlipX then Flip := SDL_FLIP_HORIZONTAL else Flip := SDL_FLIP_NONE;
  SDL_RenderTextureRotated(Renderer, FTex, @Src, @Dst, Angle, nil, Flip);
end;

procedure Clear(C: TColor);
begin
  FillRect(0, 0, ScreenW, ScreenH, C);
end;

procedure FillRect(X, Y, W, H: Single; C: TColor);
var
  R: TSDL_FRect;
begin
  R.x := X; R.y := Y; R.w := W; R.h := H;
  SetColor(C);
  SDL_RenderFillRect(Renderer, @R);
end;

procedure FrameRect(X, Y, W, H: Single; C: TColor);
var
  R: TSDL_FRect;
begin
  R.x := X; R.y := Y; R.w := W; R.h := H;
  SetColor(C);
  SDL_RenderRect(Renderer, @R);
end;

{ all the characters side by side, white, to be tinted when drawn }
function MakeFont(Big: Boolean): TImage;
var
  Pix: array of LongWord;
  Ch, X, Y, W, H, Bits: Integer;
  Tex: PSDL_Texture;
begin
  if Big then begin W := 16; H := 32; end else begin W := 8; H := 16; end;
  SetLength(Pix, 95 * W * H);
  for Ch := 32 to 126 do
    for Y := 0 to H - 1 do
    begin
      if Big then Bits := BigFont[Ch, Y] else Bits := SmallFont[Ch, Y];
      for X := 0 to W - 1 do
        if Bits and (1 shl (W - 1 - X)) <> 0 then
          Pix[Y * 95 * W + (Ch - 32) * W + X] := $FFFFFFFF;
    end;
  Tex := SDL_CreateTexture(Renderer, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STATIC, 95 * W, H);
  if Tex <> nil then SDL_UpdateTexture(Tex, nil, @Pix[0], 95 * W * 4);
  Result := TImage.Create;
  Result.Init(Tex, W, H);
end;

procedure FreeFonts;
begin
  FreeAndNil(FontImg[False]);
  FreeAndNil(FontImg[True]);
end;

procedure DrawText(X, Y: Single; const S: string; C: TColor; Scale: Integer);
var
  Big: Boolean;
  Font: TImage;
  I, Ch, K: Integer;
begin
  Big := (Scale > 1) and not Odd(Scale);
  if Big then K := Scale div 2 else K := Scale;
  if FontImg[Big] = nil then FontImg[Big] := MakeFont(Big);
  Font := FontImg[Big];
  SDL_SetTextureColorMod(Font.FTex, (C shr 16) and $FF, (C shr 8) and $FF, C and $FF);
  SDL_SetTextureAlphaMod(Font.FTex, C shr 24);
  for I := 1 to Length(S) do
  begin
    Ch := Ord(S[I]);
    if (Ch < 32) or (Ch > 126) then Ch := Ord('?');
    Font.Draw(X + (I - 1) * 8 * Scale, Y, Ch - 32, False, 0, K);
  end;
end;

procedure DrawTextCentered(Y: Single; const S: string; C: TColor; Scale: Integer);
begin
  DrawText((ScreenW - Length(S) * 8 * Scale) div 2, Y, S, C, Scale);
end;

procedure SaveScreen(const FileName: string);
var
  Surf: PSDL_Surface;
begin
  Surf := SDL_RenderReadPixels(Renderer, nil);
  if Surf = nil then Exit;
  SDL_SaveBMP(Surf, PAnsiChar(AnsiString(FileName)));
  SDL_DestroySurface(Surf);
end;

procedure DefaultPalette;
begin
  ArtColor['k'] := $FF181820;  ArtColor['w'] := $FFF4F4F4;
  ArtColor['r'] := $FFC8503C;  ArtColor['g'] := $FF4CA050;
  ArtColor['b'] := $FF3C64C8;  ArtColor['y'] := $FFF0C040;
  ArtColor['o'] := $FFE88030;  ArtColor['c'] := $FF50C8D8;
  ArtColor['m'] := $FFB050B0;  ArtColor['n'] := $FF80502C;
  ArtColor['s'] := $FFF0C0A0;  ArtColor['d'] := $FF505460;
  ArtColor['l'] := $FFA8ACB8;
end;

initialization
  DefaultPalette;
end.
