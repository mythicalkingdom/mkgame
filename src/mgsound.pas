{ Sound effects and looping music: made up on the spot, or loaded from WAV assets. }
unit mgSound;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Math, ctypes, SDL3;

type
  TWave = (wvSquare, wvTriangle, wvNoise);

  TSound = class
  private
    FData: array of Byte;
    FSpec: TSDL_AudioSpec;
  public
    { a tone sliding from Hz0 to Hz1, fading out }
    constructor Tone(Hz0, Hz1, Millis: Integer; Wave: TWave = wvSquare; Volume: Single = 0.1);
    constructor Load(const Name: string);   { a WAV in the assets }
    destructor Destroy; override;
    procedure Play;
  end;

var
  Muted: Boolean;

procedure PlayMusic(Sound: TSound);   { repeats until StopMusic; not owned }
procedure StopMusic;

{ called by mgApp }
procedure SoundInit;
procedure SoundStep;
procedure SoundDone;

implementation

uses
  mgStore;

const
  Rate = 22050;
  Voices = 8;                   { effects that can sound at once }

var
  Device: TSDL_AudioDeviceID;
  Voice: array[0..Voices] of PSDL_AudioStream;   { the last one is for music }
  NextVoice: Integer;
  Music: TSound;

constructor TSound.Tone(Hz0, Hz1, Millis: Integer; Wave: TWave; Volume: Single);
var
  I, N: Integer;
  Phase, V, Noise: Double;
  P: PSmallInt;
  Seed: LongWord;
begin
  FSpec.format := SDL_AUDIO_S16;
  FSpec.channels := 1;
  FSpec.freq := Rate;
  N := Max(1, Rate * Millis div 1000);
  SetLength(FData, N * 2);
  P := PSmallInt(@FData[0]);
  Phase := 0; Noise := 0; Seed := 12345;
  for I := 0 to N - 1 do
  begin
    Phase := Phase + (Hz0 + (Hz1 - Hz0) * I / N) / Rate;
    if Phase >= 1 then
    begin
      Phase := Frac(Phase);
      { noise changes at the tone's pitch: low numbers rumble, high ones hiss }
      {$push}{$Q-}{$R-}
      Seed := Seed * 1103515245 + 12345;
      {$pop}
      Noise := ((Seed shr 16) and $FFFF) / 32768 - 1;
    end;
    case Wave of
      wvSquare: if Phase < 0.5 then V := 1 else V := -1;
      wvTriangle: V := 4 * Abs(Phase - 0.5) - 1;
    else
      V := Noise;
    end;
    P[I] := Round(V * Volume * 32767 * (N - I) / N);
  end;
end;

constructor TSound.Load(const Name: string);
var
  Buf: pcuint8;
  Len: cuint32;
begin
  if not SDL_LoadWAV(PAnsiChar(AnsiString(AssetPath(Name))), @FSpec, @Buf, @Len) then
    raise Exception.Create(Name + ': ' + StrPas(SDL_GetError));
  SetLength(FData, Len);
  if Len > 0 then System.Move(Buf^, FData[0], Len);
  SDL_free(Buf);
end;

destructor TSound.Destroy;
begin
  if Music = Self then StopMusic;
  inherited;
end;

procedure Feed(Stream: PSDL_AudioStream; Sound: TSound);
begin
  if (Stream = nil) or (Length(Sound.FData) = 0) then Exit;
  SDL_SetAudioStreamFormat(Stream, @Sound.FSpec, nil);
  SDL_PutAudioStreamData(Stream, @Sound.FData[0], Length(Sound.FData));
end;

procedure TSound.Play;
var
  I, Pick: Integer;
begin
  if Muted or (Device = 0) then Exit;
  { a free voice, else take them in turn }
  Pick := -1;
  for I := 0 to Voices - 1 do
    if (Voice[I] <> nil) and (SDL_GetAudioStreamQueued(Voice[I]) = 0) then
    begin
      Pick := I;
      Break;
    end;
  if Pick < 0 then
  begin
    Pick := NextVoice;
    NextVoice := (NextVoice + 1) mod Voices;
    SDL_ClearAudioStream(Voice[Pick]);
  end;
  Feed(Voice[Pick], Self);
end;

procedure PlayMusic(Sound: TSound);
begin
  StopMusic;
  Music := Sound;
end;

procedure StopMusic;
begin
  Music := nil;
  if Voice[Voices] <> nil then SDL_ClearAudioStream(Voice[Voices]);
end;

procedure SoundInit;
var
  Spec: TSDL_AudioSpec;
  I: Integer;
begin
  Music := nil;
  NextVoice := 0;
  Spec.format := SDL_AUDIO_S16;
  Spec.channels := 1;
  Spec.freq := Rate;
  Device := SDL_OpenAudioDevice(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, @Spec);
  if Device = 0 then
  begin
    SDL_Log('mkgame: no sound: %s', [SDL_GetError]);
    Exit;
  end;
  for I := 0 to Voices do
  begin
    Voice[I] := SDL_CreateAudioStream(@Spec, @Spec);
    if Voice[I] <> nil then SDL_BindAudioStream(Device, Voice[I]);
  end;
end;

procedure SoundStep;
begin
  if (Music <> nil) and not Muted and (Device <> 0) and
     (SDL_GetAudioStreamQueued(Voice[Voices]) < Length(Music.FData) div 2) then
    Feed(Voice[Voices], Music);
end;

procedure SoundDone;
var
  I: Integer;
begin
  Music := nil;
  for I := 0 to Voices do
  begin
    if Voice[I] <> nil then SDL_DestroyAudioStream(Voice[I]);
    Voice[I] := nil;
  end;
  if Device <> 0 then SDL_CloseAudioDevice(Device);
  Device := 0;
end;

end.
