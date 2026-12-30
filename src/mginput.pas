{ One set of buttons for keyboard, gamepad and touch screen, plus a pointer for menus. }
unit mgInput;

{$mode objfpc}{$H+}

interface

uses
  Math, SDL3, mgGfx;

type
  TButton = (btLeft, btRight, btUp, btDown, btFire, btAlt, btStart, btBack);
  TButtons = set of TButton;

var
  AxisX, AxisY: Single;            { -1 .. 1, from keys, stick or finger }
  PointerX, PointerY: Single;      { last mouse or finger position, screen coordinates }
  PointerDown, PointerPressed: Boolean;
  { On a touch screen the left half is a stick that starts where the finger lands, and the right
    half is Fire (its upper part Alt when TouchAlt).  Switch off for tap only games. }
  TouchControls: Boolean = True;
  TouchAlt: Boolean = False;
  TouchSeen: Boolean;
  { A fixed four arrow pad at the lower left in place of the stick: the way pressed is the way
    from its middle to the finger, so a thumb can roll from arrow to arrow.  For maze games. }
  TouchPad: Boolean;
  PadLift: Integer = 8;            { space left below the pad }

function Held(B: TButton): Boolean;
function Pressed(B: TButton): Boolean;     { went down in this step }

{ called by mgApp }
procedure InputReset;
procedure InputDone;
procedure InputEvent(const E: TSDL_Event);
procedure InputStep;
procedure DrawTouchControls;

implementation

const
  MaxFingers = 8;
  Dead = 0.35;

type
  TRole = (rNone, rStick, rFire, rAlt, rPoint);   { rPoint: a tap where controls are off }
  TFinger = record
    Role: TRole;
    Id: TSDL_FingerID;
    X0, Y0, X, Y: Single;
  end;

var
  Now_, Before, Latched: TButtons;
  Fingers: array[0..MaxFingers - 1] of TFinger;
  Gamepad: PSDL_Gamepad;
  MouseDown, PointerLatch: Boolean;

{ finger travel for full deflection }
function StickRange: Integer;
begin
  Result := Max(12, ScreenH div 9);
end;

{ half the width of the arrow pad, and where its middle is }
function PadRadius: Integer;
begin
  Result := ScreenH div 6;
end;

function PadX: Single;
begin
  Result := PadRadius + 4;
end;

function PadY: Single;
begin
  Result := ScreenH - PadLift - PadRadius;
end;

function Held(B: TButton): Boolean;
begin
  Result := B in Now_;
end;

function Pressed(B: TButton): Boolean;
begin
  Result := (B in Now_) and not (B in Before);
end;

procedure InputReset;
begin
  Now_ := []; Before := []; Latched := [];
  FillChar(Fingers, SizeOf(Fingers), 0);
  Gamepad := nil;
  MouseDown := False; PointerLatch := False; TouchSeen := False;
  PointerDown := False; PointerPressed := False;
end;

procedure InputDone;
begin
  if Gamepad <> nil then SDL_CloseGamepad(Gamepad);
  Gamepad := nil;
end;

function KeyButton(Key: TSDL_Keycode; out B: TButton): Boolean;
begin
  Result := True;
  case Key of
    SDLK_LEFT, SDLK_A: B := btLeft;
    SDLK_RIGHT, SDLK_D: B := btRight;
    SDLK_UP, SDLK_W: B := btUp;
    SDLK_DOWN, SDLK_S: B := btDown;
    SDLK_SPACE, SDLK_Z, SDLK_LCTRL: B := btFire;
    SDLK_X, SDLK_LALT: B := btAlt;
    SDLK_RETURN, SDLK_P: B := btStart;
    SDLK_ESCAPE, SDLK_AC_BACK: B := btBack;
  else
    Result := False;
  end;
end;

function FindFinger(Id: TSDL_FingerID): Integer;
var
  I: Integer;
begin
  for I := 0 to MaxFingers - 1 do
    if (Fingers[I].Role <> rNone) and (Fingers[I].Id = Id) then Exit(I);
  Result := -1;
end;

procedure FingerDown(const E: TSDL_Event);
var
  I: Integer;
begin
  TouchSeen := True;
  PointerX := E.tfinger.x;
  PointerY := E.tfinger.y;
  PointerLatch := True;
  I := 0;
  while (I < MaxFingers) and (Fingers[I].Role <> rNone) do Inc(I);
  if I = MaxFingers then Exit;
  with Fingers[I] do
  begin
    Id := E.tfinger.fingerID;
    X := E.tfinger.x; Y := E.tfinger.y;
    X0 := X; Y0 := Y;
    { a menu tap must not count as Fire as well }
    if not TouchControls then Role := rPoint
    else if TouchPad and (X < ScreenW / 2) and (Hypot(X - PadX, Y - PadY) > 2 * PadRadius) then
      Role := rPoint      { nowhere near the pad }
    else if X < ScreenW / 2 then Role := rStick
    else if TouchAlt and (Y < ScreenH / 2) then
    begin
      Role := rAlt;
      Include(Latched, btAlt);
    end
    else
    begin
      Role := rFire;
      Include(Latched, btFire);
    end;
  end;
end;

procedure InputEvent(const E: TSDL_Event);
var
  B: TButton;
  I: Integer;
begin
  case E.type_ of
    SDL_EVENT_KEY_DOWN:
      { latched, so that a tap shorter than a step is not lost }
      if KeyButton(E.key.key, B) then Include(Latched, B);
    SDL_EVENT_MOUSE_BUTTON_DOWN:
      begin
        MouseDown := True; PointerLatch := True;
        PointerX := E.button.x; PointerY := E.button.y;
      end;
    SDL_EVENT_MOUSE_BUTTON_UP: MouseDown := False;
    SDL_EVENT_MOUSE_MOTION:
      begin
        PointerX := E.motion.x; PointerY := E.motion.y;
      end;
    SDL_EVENT_FINGER_DOWN: FingerDown(E);
    SDL_EVENT_FINGER_MOTION:
      begin
        I := FindFinger(E.tfinger.fingerID);
        if I >= 0 then
        begin
          Fingers[I].X := E.tfinger.x; Fingers[I].Y := E.tfinger.y;
          PointerX := E.tfinger.x; PointerY := E.tfinger.y;
        end;
      end;
    SDL_EVENT_FINGER_UP, SDL_EVENT_FINGER_CANCELED:
      begin
        I := FindFinger(E.tfinger.fingerID);
        if I >= 0 then Fingers[I].Role := rNone;
      end;
    SDL_EVENT_GAMEPAD_ADDED:
      if Gamepad = nil then Gamepad := SDL_OpenGamepad(E.gdevice.which);
    SDL_EVENT_GAMEPAD_REMOVED:
      if (Gamepad <> nil) and (SDL_GetGamepadID(Gamepad) = E.gdevice.which) then InputDone;
  end;
end;

procedure InputStep;
var
  Keys: PBoolean;
  I: Integer;
  X, Y: Single;
  Any: Boolean;

  procedure Key(Code: TSDL_Scancode; B: TButton);
  begin
    if Keys[Ord(Code)] then Include(Now_, B);
  end;

  procedure PadButton(P: TSDL_GamepadButton; B: TButton);
  begin
    if SDL_GetGamepadButton(Gamepad, P) then Include(Now_, B);
  end;

  { a push on a stick or the glass }
  procedure Analog(AX, AY: Single);
  begin
    if Hypot(AX, AY) < Dead then Exit;
    X := EnsureRange(AX, -1, 1);
    Y := EnsureRange(AY, -1, 1);
    if AX < -Dead then Include(Now_, btLeft);
    if AX > Dead then Include(Now_, btRight);
    if AY < -Dead then Include(Now_, btUp);
    if AY > Dead then Include(Now_, btDown);
  end;

  { a finger on the arrow pad: the nearer axis, or both near a diagonal, like two keys }
  procedure Arrows(DX, DY: Single);
  var
    Most: Single;
  begin
    if Hypot(DX, DY) < PadRadius / 6 then Exit;
    Most := Max(Abs(DX), Abs(DY));
    if Abs(DX) < 0.6 * Most then DX := 0;
    if Abs(DY) < 0.6 * Most then DY := 0;
    Analog(Sign(DX), Sign(DY));
  end;

begin
  Before := Now_;
  Now_ := Latched;
  Latched := [];
  X := 0; Y := 0;

  Keys := SDL_GetKeyboardState(nil);
  Key(SDL_SCANCODE_LEFT, btLeft);   Key(SDL_SCANCODE_A, btLeft);
  Key(SDL_SCANCODE_RIGHT, btRight); Key(SDL_SCANCODE_D, btRight);
  Key(SDL_SCANCODE_UP, btUp);       Key(SDL_SCANCODE_W, btUp);
  Key(SDL_SCANCODE_DOWN, btDown);   Key(SDL_SCANCODE_S, btDown);
  Key(SDL_SCANCODE_SPACE, btFire);  Key(SDL_SCANCODE_Z, btFire);  Key(SDL_SCANCODE_LCTRL, btFire);
  Key(SDL_SCANCODE_X, btAlt);       Key(SDL_SCANCODE_LALT, btAlt);
  Key(SDL_SCANCODE_RETURN, btStart); Key(SDL_SCANCODE_P, btStart);
  Key(SDL_SCANCODE_ESCAPE, btBack);

  if Gamepad <> nil then
  begin
    Analog(SDL_GetGamepadAxis(Gamepad, SDL_GAMEPAD_AXIS_LEFTX) / 32767,
           SDL_GetGamepadAxis(Gamepad, SDL_GAMEPAD_AXIS_LEFTY) / 32767);
    PadButton(SDL_GAMEPAD_BUTTON_DPAD_LEFT, btLeft);
    PadButton(SDL_GAMEPAD_BUTTON_DPAD_RIGHT, btRight);
    PadButton(SDL_GAMEPAD_BUTTON_DPAD_UP, btUp);
    PadButton(SDL_GAMEPAD_BUTTON_DPAD_DOWN, btDown);
    PadButton(SDL_GAMEPAD_BUTTON_SOUTH, btFire);
    PadButton(SDL_GAMEPAD_BUTTON_EAST, btAlt);
    PadButton(SDL_GAMEPAD_BUTTON_START, btStart);
    PadButton(SDL_GAMEPAD_BUTTON_BACK, btBack);
  end;

  Any := MouseDown;
  for I := 0 to MaxFingers - 1 do
    with Fingers[I] do
    begin
      if Role <> rNone then Any := True;
      if TouchControls then
        case Role of
          rStick:
            if TouchPad then Arrows(Fingers[I].X - PadX, Fingers[I].Y - PadY)
            else Analog((Fingers[I].X - X0) / StickRange, (Fingers[I].Y - Y0) / StickRange);
          rFire: Include(Now_, btFire);
          rAlt: Include(Now_, btAlt);
        end;
    end;

  { keys and d-pad count as a full push }
  if X = 0 then X := Ord(btRight in Now_) - Ord(btLeft in Now_);
  if Y = 0 then Y := Ord(btDown in Now_) - Ord(btUp in Now_);
  AxisX := X; AxisY := Y;

  PointerPressed := PointerLatch;
  PointerDown := Any or PointerLatch;
  PointerLatch := False;
end;

{ the four arrows, each lit while its way is held }
procedure DrawPad;
var
  Key: Integer;

  procedure Arrow(B: TButton; DX, DY: Integer);
  var
    CX, CY: Single;
    I, Half: Integer;
    Fill: TColor;
  begin
    CX := PadX + DX * Key;
    CY := PadY + DY * Key;
    if B in Now_ then Fill := $90FFFFFF else Fill := $40000000;
    FillRect(CX - Key / 2, CY - Key / 2, Key, Key, Fill);
    FrameRect(CX - Key / 2, CY - Key / 2, Key, Key, $A0FFFFFF);
    { a triangle pointing outward, a row or column at a time }
    Half := Key div 4;
    for I := 0 to Half do
      if DX = 0 then FillRect(CX - I, CY + DY * (Half div 2 - I), 2 * I + 1, 1, $E0FFFFFF)
      else FillRect(CX + DX * (Half div 2 - I), CY - I, 1, 2 * I + 1, $E0FFFFFF);
  end;

begin
  Key := 2 * PadRadius div 3;
  Arrow(btUp, 0, -1);
  Arrow(btDown, 0, 1);
  Arrow(btLeft, -1, 0);
  Arrow(btRight, 1, 0);
end;

procedure DrawTouchControls;
var
  I, S, Size, Knob: Integer;
begin
  if not (TouchControls and TouchSeen) then Exit;
  S := StickRange;
  Size := ScreenH div 8;
  Knob := S div 4;
  if TouchPad then DrawPad;
  for I := 0 to MaxFingers - 1 do
    with Fingers[I] do
      if (Role = rStick) and not TouchPad then
      begin
        FrameRect(X0 - S, Y0 - S, 2 * S, 2 * S, $60FFFFFF);
        FillRect(EnsureRange(X, X0 - S, X0 + S) - Knob, EnsureRange(Y, Y0 - S, Y0 + S) - Knob,
                 2 * Knob, 2 * Knob, $80FFFFFF);
      end;
  FrameRect(ScreenW - Size - 8, ScreenH - Size - 8, Size, Size, $60FFFFFF);
  if TouchAlt then FrameRect(ScreenW - Size - 8, ScreenH - 2 * Size - 16, Size, Size, $60FFFFFF);
end;

end.
