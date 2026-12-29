{ Where files are: the game's read only assets, and a small settings / high score file. }
unit mgStore;

{$mode objfpc}{$H+}

interface

{ Path of a file from the game's assets folder, to hand to SDL. }
function AssetPath(const Name: string): string;
procedure OpenStore(const Org, App: string);
function StoreInt(const Key: string; Default: Integer): Integer;
procedure SetStoreInt(const Key: string; Value: Integer);

implementation

uses
  Classes, SysUtils, SDL3;

var
  Values: TStringList;
  FileName: string;

function AssetPath(const Name: string): string;
begin
  {$ifdef ANDROID}
  Result := Name;   { SDL reads relative names from the APK's assets }
  {$else}
  Result := StrPas(SDL_GetBasePath) + 'assets/' + Name;
  {$endif}
end;

procedure OpenStore(const Org, App: string);
var
  P: PAnsiChar;
begin
  if Values = nil then Values := TStringList.Create;
  Values.Clear;
  FileName := '';
  P := SDL_GetPrefPath(PAnsiChar(AnsiString(Org)), PAnsiChar(AnsiString(App)));
  if P = nil then Exit;
  FileName := StrPas(P) + 'settings.ini';
  SDL_free(P);
  if FileExists(FileName) then
    try
      Values.LoadFromFile(FileName);
    except
      on Exception do Values.Clear;   { a damaged file must not stop the game }
    end;
end;

function StoreInt(const Key: string; Default: Integer): Integer;
begin
  Result := StrToIntDef(Values.Values[Key], Default);
end;

procedure SetStoreInt(const Key: string; Value: Integer);
begin
  Values.Values[Key] := IntToStr(Value);
  if FileName <> '' then
    try
      Values.SaveToFile(FileName);
    except
      on Exception do ;   { losing a high score is better than crashing }
    end;
end;

finalization
  FreeAndNil(Values);
end.
