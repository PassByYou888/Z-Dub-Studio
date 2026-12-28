{ Z-Dub Studio GUI entry.
  Options: --theme=dark|light --config=FILE --job-dir=DIR --auto-input=FILE
  --auto-run --open-settings --demo-mask --auto-close-ms=N --smoke --smoke-out=FILE }
program zdubstudio;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  Interfaces, Forms, SysUtils,
  Zub.AppOptions, Zub.Config, Zub.MainForm, Zub.SettingsForm;
{$R *.res}

var
  Code: Integer;
begin
  ParseAppOptions;
  SetMultiByteConversionCodePage(CP_UTF8);
  if GOptionSmoke then
  begin
    RequireDerivedFormResource := True;
    Application.Scaled := True;
    Application.Title := 'Z-Dub Studio';
    Application.Initialize;
    Application.CreateForm(TZubMainForm, ZubMainForm);
    ZubMainForm.Show;
    Application.ProcessMessages;
    Code := RunGuiSmoke(GOptionSmokeOut);
    Halt(Code);
  end;
  RequireDerivedFormResource := True;
  Application.Scaled := True;
  Application.Title := 'Z-Dub Studio';
  Application.Initialize;
  Application.CreateForm(TZubMainForm, ZubMainForm);
  Application.Run;
end.