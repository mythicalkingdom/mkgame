{ The window, the game loop, the splash screen and the stack of scenes. }
unit mgApp;

{$mode objfpc}{$H+}

interface

uses
  Classes, Math, SysUtils, ctypes, SDL3, mgGfx, mgInput, mgSound, mgStore;

type
  TGameConfig = record
    Title: string;
    Org, Name: string;           { folder for saved settings }
    Width, Height: Integer;      { the game's own screen; taller than wide = portrait }
    WindowScale: Integer;        { desktop window size at start }
    IntegerScale: Boolean;       { sharp pixels, with black borders; False fills more of the screen }
    SplashTitle, SplashSub: string;
    SplashSeconds: Single;       { 0 = no splash }
  end;

  { One screen of the game: title, level, pause box, game over. }
  TScene = class
  public
    Overlay: Boolean;            { the scene below is still drawn }
    Touch: Boolean;              { on screen stick and fire button; off for menus }
    TouchAlt: Boolean;           { a second on screen button }
    constructor Create; virtual;
    procedure Enter; virtual;    { once, when it is first shown }
    procedure Update(Dt: Single); virtual;
    procedure Draw; virtual;
    procedure Suspend; virtual;  { the window lost focus or the app went to the background }
    { Back / Escape.  False leaves the default: close this scene, or quit from the last one. }
    function Back: Boolean; virtual;
  end;

  { A ready made pause box: PushScene(TPauseScene.Create). }
  TPauseScene = class(TScene)
    constructor Create; override;
    procedure Update(Dt: Single); override;
    procedure Draw; override;
    function Back: Boolean; override;
  end;

function DefaultConfig: TGameConfig;
procedure RunApp(const Config: TGameConfig; First: TScene);
{ These take effect after the current step.  The app owns and frees the scenes. }
procedure GoScene(Scene: TScene);     { replace all scenes }
procedure PushScene(Scene: TScene);   { on top, for example a pause box }
procedure PopScene;
procedure QuitGame;

implementation

const
  StepTime = 1 / 60;

type
  TOp = (opGo, opPush, opPop);

  TSplash = class(TScene)
    Title, Sub: string;
    Length_, T: Single;
    Next_: TScene;
    destructor Destroy; override;
    procedure Update(Dt: Single); override;
    procedure Draw; override;
  end;

var
  WantInteger: Boolean;
  Stack: TFPList;
  Ops: array of record Op: TOp; Scene: TScene; end;
  Running: Boolean;

function TopScene: TScene;
begin
  if Stack.Count = 0 then Result := nil else Result := TScene(Stack[Stack.Count - 1]);
end;

constructor TScene.Create;
begin
  Touch := True;
end;

constructor TPauseScene.Create;
begin
  inherited;
  Overlay := True;
  Touch := False;
end;

procedure TPauseScene.Update(Dt: Single);
begin
  if Pressed(btFire) or Pressed(btStart) or PointerPressed then PopScene;
end;

procedure TPauseScene.Draw;
begin
  FillRect(0, 0, ScreenW, ScreenH, $A0000000);
  DrawTextCentered(ScreenH div 2 - 32, 'PAUSED', $FFFFFFFF, 4);
end;

function TPauseScene.Back: Boolean;
begin
  PopScene;
  Result := True;
end;

procedure TScene.Enter; begin end;
procedure TScene.Update(Dt: Single); begin end;
procedure TScene.Draw; begin end;
procedure TScene.Suspend; begin end;
function TScene.Back: Boolean; begin Result := False; end;

destructor TSplash.Destroy;
begin
  Next_.Free;   { only still set if the game quit during the splash }
  inherited;
end;

procedure TSplash.Update(Dt: Single);
begin
  T := T + Dt;
  if (Next_ <> nil) and ((T >= Length_) or Pressed(btFire) or Pressed(btStart) or PointerPressed) then
  begin
    GoScene(Next_);
    Next_ := nil;
  end;
end;

procedure TSplash.Draw;
var
  A: LongWord;
  Big: Integer;
begin
  { fade in and out }
  A := Round(255 * EnsureRange(Min(T, Length_ - T) * 3, 0, 1));
  Big := Max(1, Min(6, ScreenW * 2 div 3 div (8 * Max(1, Length(Title)))));
  Clear($FF000000);
  DrawTextCentered(ScreenH div 2 - 16 * Big, Title, (A shl 24) or $FFFFFF, Big);
  DrawTextCentered(ScreenH div 2 + 16, Sub, (A shl 24) or $A0A0A0);
end;

procedure AddOp(Op: TOp; Scene: TScene);
begin
  SetLength(Ops, Length(Ops) + 1);
  Ops[High(Ops)].Op := Op;
  Ops[High(Ops)].Scene := Scene;
end;

procedure GoScene(Scene: TScene); begin AddOp(opGo, Scene); end;
procedure PushScene(Scene: TScene); begin AddOp(opPush, Scene); end;
procedure PopScene; begin AddOp(opPop, nil); end;
procedure QuitGame; begin Running := False; end;

procedure DropTop;
var
  S: TScene;
begin
  S := TopScene;
  if S = nil then Exit;
  Stack.Delete(Stack.Count - 1);
  S.Free;
end;

procedure ApplyOps;
var
  I: Integer;
begin
  I := 0;
  while I < Length(Ops) do   { Enter may ask for more }
  begin
    case Ops[I].Op of
      opGo: while Stack.Count > 0 do DropTop;
      opPop: DropTop;
    end;
    if Ops[I].Scene <> nil then
    begin
      CamX := 0; CamY := 0;
      Stack.Add(Ops[I].Scene);
      Ops[I].Scene.Enter;
    end;
    Inc(I);
  end;
  SetLength(Ops, 0);
  if Stack.Count = 0 then Running := False;
end;

function DefaultConfig: TGameConfig;
begin
  Result := Default(TGameConfig);
  Result.Title := 'game';
  Result.Org := 'mkgame';
  Result.Name := 'game';
  { The shape comes from game.conf, by way of tools/build.sh:
      SCREEN=wide     16:9   640 x 360, or 360 x 640 in portrait
      SCREEN=classic   4:3   640 x 480, or 480 x 640 in portrait }
  Result.Width := 640;
  Result.Height := {$ifdef MG_CLASSIC} 480 {$else} 360 {$endif};
  Result.WindowScale := 2;
  {$ifdef MG_PORTRAIT}
  Result.Width := Result.Height;
  Result.Height := 640;
  Result.WindowScale := 1;
  {$endif}
  Result.IntegerScale := True;
  Result.SplashSeconds := 2;
end;

{ Whole number scaling keeps pixels sharp, but a screen smaller than the game would cut it off:
  there, shrink to fit instead. }
procedure FitScreen;
var
  W, H: cint;
  Mode: TSDL_RendererLogicalPresentation;
begin
  if not SDL_GetRenderOutputSize(Renderer, @W, @H) then Exit;
  if WantInteger and (W >= ScreenW) and (H >= ScreenH) then
    Mode := SDL_LOGICAL_PRESENTATION_INTEGER_SCALE
  else
    Mode := SDL_LOGICAL_PRESENTATION_LETTERBOX;
  SDL_SetRenderLogicalPresentation(Renderer, ScreenW, ScreenH, Mode);
end;

procedure DrawScenes;
var
  I, First: Integer;
begin
  FitScreen;
  SDL_SetRenderDrawColor(Renderer, 0, 0, 0, 255);
  SDL_RenderClear(Renderer);
  First := Stack.Count - 1;
  while (First > 0) and TScene(Stack[First]).Overlay do Dec(First);
  for I := Max(0, First) to Stack.Count - 1 do TScene(Stack[I]).Draw;
  if (TopScene <> nil) and not (TopScene is TSplash) then DrawTouchControls;
end;

procedure MainLoop;
var
  Event: TSDL_Event;
  Last, Now_: QWord;
  Acc: Double;
  Shot: string;
  ShotAt: Integer;
begin
  { for tests: MG_SHOT=file.bmp saves the screen after MG_SHOT_MS milliseconds and quits }
  Shot := GetEnvironmentVariable('MG_SHOT');
  ShotAt := StrToIntDef(GetEnvironmentVariable('MG_SHOT_MS'), 1500);
  Last := SDL_GetTicksNS;
  Acc := 0;
  while Running do
  begin
    while SDL_PollEvent(@Event) do
    begin
      SDL_ConvertEventToRenderCoordinates(Renderer, @Event);
      case Event.type_ of
        SDL_EVENT_QUIT: Running := False;
        SDL_EVENT_WINDOW_FOCUS_LOST, SDL_EVENT_WILL_ENTER_BACKGROUND:
          if TopScene <> nil then TopScene.Suspend;
      end;
      InputEvent(Event);
    end;

    { the game always advances in equal steps, whatever the screen's refresh rate }
    Now_ := SDL_GetTicksNS;
    Acc := Min(Acc + (Now_ - Last) / 1e9, 0.25);
    Last := Now_;
    ApplyOps;
    while Running and (Acc >= StepTime) do
    begin
      TouchControls := TopScene.Touch;
      TouchAlt := TopScene.TouchAlt;
      InputStep;
      if Pressed(btBack) and not TopScene.Back then
        if Stack.Count > 1 then PopScene else QuitGame;
      TopScene.Update(StepTime);
      SoundStep;
      ApplyOps;
      Acc := Acc - StepTime;
    end;
    if not Running then Break;

    DrawScenes;
    if (Shot <> '') and (SDL_GetTicks >= ShotAt) then
    begin
      SaveScreen(Shot);
      Running := False;
    end;
    SDL_RenderPresent(Renderer);
    SDL_Delay(1);
  end;
end;

procedure RunApp(const Config: TGameConfig; First: TScene);
var
  Window: PSDL_Window;
  Flags: TSDL_WindowFlags;
  Splash: TSplash;
  I: Integer;
begin
  { FPC traps some floating point errors which C libraries and drivers expect to be ignored }
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
  Randomize;
  { Android may run the game again in the same process, so start from a clean state }
  Window := nil; Renderer := nil;
  CamX := 0; CamY := 0;
  SetLength(Ops, 0);
  Running := True;
  InputReset;

  if Config.Height > Config.Width then
    SDL_SetHint(SDL_HINT_ORIENTATIONS, 'Portrait')
  else
    SDL_SetHint(SDL_HINT_ORIENTATIONS, 'LandscapeLeft LandscapeRight');
  SDL_SetHint(SDL_HINT_ANDROID_TRAP_BACK_BUTTON, '1');
  SDL_SetHint(SDL_HINT_TOUCH_MOUSE_EVENTS, '0');   { fingers are handled as fingers }
  if not SDL_Init(SDL_INIT_VIDEO or SDL_INIT_AUDIO or SDL_INIT_GAMEPAD) then
    raise Exception.Create('SDL_Init: ' + StrPas(SDL_GetError));
  Stack := TFPList.Create;
  try
    Flags := SDL_WINDOW_RESIZABLE;
    {$ifdef ANDROID} Flags := Flags or SDL_WINDOW_FULLSCREEN; {$endif}
    if not SDL_CreateWindowAndRenderer(PAnsiChar(AnsiString(Config.Title)),
      Config.Width * Config.WindowScale, Config.Height * Config.WindowScale,
      Flags, @Window, @Renderer) then
      raise Exception.Create('window: ' + StrPas(SDL_GetError));
    SDL_SetRenderVSync(Renderer, 1);
    WantInteger := Config.IntegerScale;
    SDL_SetRenderDrawBlendMode(Renderer, SDL_BLENDMODE_BLEND);
    ScreenW := Config.Width;
    ScreenH := Config.Height;
    FitScreen;
    OpenStore(Config.Org, Config.Name);
    SoundInit;

    if (Config.SplashSeconds > 0) and (GetEnvironmentVariable('MG_NOSPLASH') = '') then
    begin
      Splash := TSplash.Create;
      Splash.Touch := False;
      Splash.Title := Config.SplashTitle;
      if Splash.Title = '' then Splash.Title := Config.Title;
      Splash.Sub := Config.SplashSub;
      Splash.Length_ := Config.SplashSeconds;
      Splash.Next_ := First;
      GoScene(Splash);
    end
    else
      GoScene(First);
    MainLoop;
  finally
    { scenes free their images while the renderer exists }
    while Stack.Count > 0 do DropTop;
    for I := 0 to High(Ops) do Ops[I].Scene.Free;   { asked for but never shown }
    SetLength(Ops, 0);
    FreeAndNil(Stack);
    SoundDone;
    InputDone;
    FreeFonts;
    if Renderer <> nil then SDL_DestroyRenderer(Renderer);
    if Window <> nil then SDL_DestroyWindow(Window);
    Renderer := nil;
    SDL_Quit;
  end;
end;

end.
