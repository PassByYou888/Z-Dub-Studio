unit Zub.AppOptions;

{ Command-line options for the Z-Dub Studio GUI executable (theme override,
  smoke mode, screenshot automation, demo mask, config override). }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

var
  GOptionTheme: string = '';
  GOptionConfig: string = '';
  GOptionSmokeOut: string = '';
  GOptionJobDir: string = '';
  GOptionAutoInput: string = '';
  GOptionAutoRun: Boolean = False;
  GOptionOpenSettings: Boolean = False;
  GOptionSmoke: Boolean = False;
  GOptionDemoMask: Boolean = False;
  GOptionAutoCloseMs: Integer = 0;

procedure ParseAppOptions;

implementation

uses
  SysUtils;

procedure ParseAppOptions;
var
  I: Integer;
  Arg: string;
begin
  for I := 1 to ParamCount do
  begin
    Arg := ParamStr(I);
    if Copy(Arg, 1, 8) = '--theme=' then
      GOptionTheme := LowerCase(Copy(Arg, 9, MaxInt))
    else if Copy(Arg, 1, 9) = '--config=' then
      GOptionConfig := Copy(Arg, 10, MaxInt)
    else if Copy(Arg, 1, 12) = '--smoke-out=' then
      GOptionSmokeOut := Copy(Arg, 13, MaxInt)
    else if Copy(Arg, 1, 10) = '--job-dir=' then
      GOptionJobDir := Copy(Arg, 11, MaxInt)
    else if Copy(Arg, 1, 13) = '--auto-input=' then
      GOptionAutoInput := Copy(Arg, 14, MaxInt)
    else if Copy(Arg, 1, 16) = '--auto-close-ms=' then
      GOptionAutoCloseMs := StrToIntDef(Copy(Arg, 17, MaxInt), 0)
    else if Arg = '--auto-run' then
      GOptionAutoRun := True
    else if Arg = '--open-settings' then
      GOptionOpenSettings := True
    else if Arg = '--smoke' then
      GOptionSmoke := True
    else if Arg = '--demo-mask' then
      GOptionDemoMask := True;
  end;
end;

end.