unit Zub.Config;

{ Z-Dub Studio - portable settings (settings.ini beside the executable).
  Every component location is user-editable; defaults read the ZUB_*
  environment variables so the repo itself never stores machine paths. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, IniFiles, Zub.AppOptions;

type
  TZubConfig = record
    Ffmpeg: string;
    Ffprobe: string;
    AsrDir: string;
    AsrPython: string;
    AsrLabRoot: string;
    TtsDir: string;
    TtsPython: string;
    TtsLabRoot: string;
    Ct2Python: string;
    Ct2Translate: string;
    RepoDir: string;
    WorkerPython: string;
    OutputRoot: string;
    SourceLang: string;
    TargetLang: string;
    Voice: string;
    Theme: string;
  end;

function ZubExeDir: string;
function ZubConfigPath: string;
function ZubDefaultOutputRoot: string;
function ZubDefaultConfig: TZubConfig;
function ZubLoadConfig: TZubConfig;
procedure ZubSaveConfig(const Cfg: TZubConfig);
function ZubScriptPath(const Cfg: TZubConfig): string;
function ZubComponentStatus(const Cfg: TZubConfig): string;
function ZubComponentsReady(const Cfg: TZubConfig): Boolean;
function ZubDisplayPath(const P: string; DemoMask: Boolean): string;

implementation

function ZubExeDir: string;
begin
  Result := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
end;

function ZubConfigPath: string;
begin
  if GOptionConfig <> '' then
    Result := GOptionConfig
  else
    Result := ZubExeDir + 'settings.ini';
end;

function ZubDefaultOutputRoot: string;
begin
  Result := ZubExeDir + 'outputs';
end;

function EnvOr(const Name, Def: string): string;
begin
  Result := GetEnvironmentVariable(Name);
  if Result = '' then
    Result := Def;
end;

function ZubDefaultConfig: TZubConfig;
var
  ExeDir, Parent, Candidate: string;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Ffmpeg := EnvOr('ZUB_FFMPEG', 'ffmpeg');
  Result.Ffprobe := EnvOr('ZUB_FFPROBE', 'ffprobe');
  Result.AsrDir := EnvOr('ZUB_ASR_DIR', '');
  Result.AsrPython := EnvOr('ZUB_ASR_PYTHON', 'python');
  Result.AsrLabRoot := EnvOr('ZUB_ASR_LAB_ROOT', '');
  Result.TtsDir := EnvOr('ZUB_TTS_DIR', '');
  Result.TtsPython := EnvOr('ZUB_TTS_PYTHON', 'python');
  Result.TtsLabRoot := EnvOr('ZUB_TTS_LAB_ROOT', '');
  Result.Ct2Python := EnvOr('ZUB_CT2_PYTHON', '');
  Result.Ct2Translate := EnvOr('ZUB_CT2_TRANSLATE', '');
  Result.WorkerPython := EnvOr('ZUB_WORKER_PYTHON', EnvOr('ZUB_ASR_PYTHON', 'python'));

  ExeDir := ExcludeTrailingPathDelimiter(ZubExeDir);
  Parent := ExtractFileDir(ExeDir);
  Candidate := Parent + PathDelim + 'tools' + PathDelim + 'zub_slice.py';
  if FileExists(Candidate) then
    Result.RepoDir := Parent
  else
    Result.RepoDir := ExeDir;

  Result.OutputRoot := ZubDefaultOutputRoot;
  Result.SourceLang := 'auto';
  Result.TargetLang := 'zh';
  Result.Voice := '3';
  Result.Theme := 'light';
end;

function ZubLoadConfig: TZubConfig;
var
  Ini: TIniFile;
  D: TZubConfig;
begin
  D := ZubDefaultConfig;
  Result := D;
  if not FileExists(ZubConfigPath) then
    Exit;
  Ini := TIniFile.Create(ZubConfigPath);
  try
    Result.Ffmpeg := Ini.ReadString('paths', 'ffmpeg', D.Ffmpeg);
    Result.Ffprobe := Ini.ReadString('paths', 'ffprobe', D.Ffprobe);
    Result.AsrDir := Ini.ReadString('paths', 'asr_dir', D.AsrDir);
    Result.AsrPython := Ini.ReadString('paths', 'asr_python', D.AsrPython);
    Result.AsrLabRoot := Ini.ReadString('paths', 'asr_lab_root', D.AsrLabRoot);
    Result.TtsDir := Ini.ReadString('paths', 'tts_dir', D.TtsDir);
    Result.TtsPython := Ini.ReadString('paths', 'tts_python', D.TtsPython);
    Result.TtsLabRoot := Ini.ReadString('paths', 'tts_lab_root', D.TtsLabRoot);
    Result.Ct2Python := Ini.ReadString('paths', 'ct2_python', D.Ct2Python);
    Result.Ct2Translate := Ini.ReadString('paths', 'ct2_translate', D.Ct2Translate);
    Result.RepoDir := Ini.ReadString('paths', 'repo_dir', D.RepoDir);
    Result.WorkerPython := Ini.ReadString('paths', 'worker_python', D.WorkerPython);
    Result.OutputRoot := Ini.ReadString('paths', 'output_root', D.OutputRoot);
    Result.SourceLang := Ini.ReadString('general', 'source_lang', D.SourceLang);
    Result.TargetLang := Ini.ReadString('general', 'target_lang', D.TargetLang);
    Result.Voice := Ini.ReadString('general', 'voice', D.Voice);
    Result.Theme := Ini.ReadString('general', 'theme', D.Theme);
  finally
    Ini.Free;
  end;
end;

procedure ZubSaveConfig(const Cfg: TZubConfig);
var
  Ini: TIniFile;
begin
  Ini := TIniFile.Create(ZubConfigPath);
  try
    Ini.WriteString('paths', 'ffmpeg', Cfg.Ffmpeg);
    Ini.WriteString('paths', 'ffprobe', Cfg.Ffprobe);
    Ini.WriteString('paths', 'asr_dir', Cfg.AsrDir);
    Ini.WriteString('paths', 'asr_python', Cfg.AsrPython);
    Ini.WriteString('paths', 'asr_lab_root', Cfg.AsrLabRoot);
    Ini.WriteString('paths', 'tts_dir', Cfg.TtsDir);
    Ini.WriteString('paths', 'tts_python', Cfg.TtsPython);
    Ini.WriteString('paths', 'tts_lab_root', Cfg.TtsLabRoot);
    Ini.WriteString('paths', 'ct2_python', Cfg.Ct2Python);
    Ini.WriteString('paths', 'ct2_translate', Cfg.Ct2Translate);
    Ini.WriteString('paths', 'repo_dir', Cfg.RepoDir);
    Ini.WriteString('paths', 'worker_python', Cfg.WorkerPython);
    Ini.WriteString('paths', 'output_root', Cfg.OutputRoot);
    Ini.WriteString('general', 'source_lang', Cfg.SourceLang);
    Ini.WriteString('general', 'target_lang', Cfg.TargetLang);
    Ini.WriteString('general', 'voice', Cfg.Voice);
    Ini.WriteString('general', 'theme', Cfg.Theme);
  finally
    Ini.Free;
  end;
end;

function ZubScriptPath(const Cfg: TZubConfig): string;
begin
  Result := IncludeTrailingPathDelimiter(Cfg.RepoDir) + 'tools' + PathDelim + 'zub_slice.py';
end;

function ZubComponentStatus(const Cfg: TZubConfig): string;
var
  S: string;
begin
  S := '';
  if FileExists(Cfg.AsrDir + PathDelim + 'asr_lf_service.py') and (Cfg.AsrLabRoot <> '') and DirectoryExists(Cfg.AsrLabRoot) then
    S := S + '语音识别 就绪'
  else
    S := S + '语音识别 缺失';
  if (Cfg.Ct2Python <> '') and FileExists(Cfg.Ct2Python) and FileExists(Cfg.Ct2Translate) then
    S := S + ' · 翻译 就绪'
  else
    S := S + ' · 翻译 缺失';
  if FileExists(Cfg.TtsDir + PathDelim + 'tts_lf_service.py') and (Cfg.TtsLabRoot <> '') and DirectoryExists(Cfg.TtsLabRoot) then
    S := S + ' · 配音 就绪'
  else
    S := S + ' · 配音 缺失';
  Result := '组件：' + S;
end;

function ZubComponentsReady(const Cfg: TZubConfig): Boolean;
begin
  Result := Pos('缺失', ZubComponentStatus(Cfg)) = 0;
end;

function ZubDisplayPath(const P: string; DemoMask: Boolean): string;
var
  S, Part: string;
  Parts: TStringList;
  I: Integer;
begin
  if not DemoMask then
  begin
    if Trim(P) = '' then
      Result := '（未配置）'
    else
      Result := P;
    Exit;
  end;
  S := Trim(P);
  if S = '' then
  begin
    Result := '（未配置）';
    Exit;
  end;
  Parts := TStringList.Create;
  try
    ExtractStrings(['\'], [], PChar(S), Parts);
    if Parts.Count = 0 then
      Result := '…'
    else if Parts.Count = 1 then
      Result := '…\' + Parts[0]
    else
    begin
      Result := '…';
      for I := Parts.Count - 2 to Parts.Count - 1 do
      begin
        Part := Parts[I];
        if Part <> '' then
          Result := Result + '\' + Part;
      end;
    end;
  finally
    Parts.Free;
  end;
end;

end.