unit Zub.MainForm;

{ Z-Dub Studio - main window logic. Every visual lives in the paired .lfm;
  this unit binds data, theme, task queue, worker process polling and actions. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Math, Controls, Forms, StdCtrls, ExtCtrls, Grids, ComCtrls,
  Dialogs, Process, LCLIntf, LCLType, fpjson, jsonparser,
  Zub.Theme, Zub.Config, Zub.AppOptions, Zub.SettingsForm;

type
  TZubTaskStatus = (tsPending, tsRunning, tsDone, tsFailed, tsCancelled);

  TZubCue = record
    StartS, EndS, SourceText, TargetText: string;
  end;

  TZubTask = class
  public
    InputPath: string;
    DisplayName: string;
    OutDir: string;
    ProgressFile: string;
    LogFile: string;
    StageLabel: string;
    Pct: Integer;
    Status: TZubTaskStatus;
    StatusText: string;
    ElapsedText: string;
    ElapsedSec: Double;
    StartedTick: QWord;
    Cues: array of TZubCue;
    LogLines: TStringList;
    Proc: TProcess;
    ProgressLinesDone: Integer;
    OutputMp4: string;
    Direction: string;
    ErrorHint: string;
    constructor Create;
    destructor Destroy; override;
  end;

  TZubMainForm = class(TForm)
    PnlHeader: TPanel;
    PnlHeaderLine: TPanel;
    PnlBrandTile: TPanel;
    LblBrand: TLabel;
    LblSubtitle: TLabel;
    BtnAdd: TButton;
    BtnStart: TButton;
    BtnStop: TButton;
    BtnRetry: TButton;
    BtnSettings: TButton;
    BtnTheme: TButton;
    PnlParams: TPanel;
    PnlParamsLine: TPanel;
    LblSrcLang: TLabel;
    CbSrcLang: TComboBox;
    LblTgtLang: TLabel;
    CbTgtLang: TComboBox;
    LblVoice: TLabel;
    CbVoice: TComboBox;
    LblOutRoot: TLabel;
    EdOutRoot: TEdit;
    BtnPickOut: TButton;
    LblComponents: TLabel;
    PnlBottom: TPanel;
    PnlBottomLine: TPanel;
    ProgressBar: TProgressBar;
    LblStatus: TLabel;
    BtnExportSrt: TButton;
    BtnOpenOutDir: TButton;
    LblVersion: TLabel;
    PnlBody: TPanel;
    PnlList: TPanel;
    LblListTitle: TLabel;
    LblListHint: TLabel;
    GridTasks: TStringGrid;
    PnlRight: TPanel;
    LblPreviewTitle: TLabel;
    LblPreviewMeta: TLabel;
    GridCues: TStringGrid;
    LblLogTitle: TLabel;
    MemoLog: TMemo;
    TmrPoll: TTimer;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure BtnAddClick(Sender: TObject);
    procedure BtnStartClick(Sender: TObject);
    procedure BtnStopClick(Sender: TObject);
    procedure BtnRetryClick(Sender: TObject);
    procedure BtnSettingsClick(Sender: TObject);
    procedure BtnThemeClick(Sender: TObject);
    procedure BtnPickOutClick(Sender: TObject);
    procedure BtnExportSrtClick(Sender: TObject);
    procedure BtnOpenOutDirClick(Sender: TObject);
    procedure GridTasksClick(Sender: TObject);
    procedure GridTasksPrepareCanvas(Sender: TObject; aCol, aRow: Integer;
      aState: TGridDrawState);
    procedure TmrPollTimer(Sender: TObject);
  private
    FConfig: TZubConfig;
    FTasks: array of TZubTask;
    FSelectedIndex: Integer;
    FRunningTask: TZubTask;
    FDark: Boolean;
    FShownOnce: Boolean;
    FStatusKind: Integer;
    FLastRawError: string;
    FSettingsDlg: TZubSettingsForm;
    FAutoCloseAt: TDateTime;
    procedure ApplyTheme;
    procedure AddTaskPath(const Path: string; SelectIt: Boolean);
    procedure LoadJobDir(const Dir: string; SelectIt: Boolean);
    procedure PopulateTaskFromJob(Task: TZubTask; const Dir: string;
      SynthesizeLog: Boolean);
    procedure StartTask(Task: TZubTask);
    procedure PollRunningTask;
    procedure HandleProgressLine(Task: TZubTask; const Line: string);
    procedure AppendLog(Task: TZubTask; const Msg: string);
    procedure RefreshTasksGrid;
    procedure ShowSelectedTask;
    procedure UpdateButtons;
    procedure RefreshComponentLabel;
    procedure UpdateOutRootDisplay;
    procedure SetStatus(const Msg: string; Kind: Integer);
    function SelectedTask: TZubTask;
    function FirstPending: TZubTask;
    function HasPending: Boolean;
    procedure OpenSettingsModal;
    procedure ShowSettingsNonModal;
    procedure CancelRunningTask;
  public
  end;

var
  ZubMainForm: TZubMainForm;

function RunGuiSmoke(const OutFile: string): Integer;
function FriendlyError(const Raw: string): string;

implementation

{$R *.lfm}

const
  SourceLabels: array[0..2] of string = ('auto', 'zh', 'en');
  TargetLabels: array[0..1] of string = ('zh', 'en');
  VoiceIds: array[0..3] of string = ('3', '10', '50', '1');

function ReadUtf8File(const Path: string): string;
var
  FS: TFileStream;
  Sz: Int64;
begin
  Result := '';
  if not FileExists(Path) then
    Exit;
  try
    FS := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      Sz := FS.Size;
      if Sz <= 0 then
        Exit;
      SetLength(Result, Sz);
      FS.ReadBuffer(Result[1], Sz);
    finally
      FS.Free;
    end;
  except
    Result := '';
  end;
end;

procedure WriteUtf8File(const Path: string; const Text: string);
var
  FS: TFileStream;
begin
  FS := TFileStream.Create(Path, fmCreate);
  try
    if Length(Text) > 0 then
      FS.WriteBuffer(Text[1], Length(Text));
  finally
    FS.Free;
  end;
end;

function JsonStr(Obj: TJSONObject; const Name, Def: string): string;
var
  D: TJSONData;
begin
  Result := Def;
  if Obj = nil then
    Exit;
  D := Obj.Find(Name);
  if (D <> nil) and (D.JSONType <> jtNull) then
    try
      Result := D.AsString;
    except
      Result := Def;
    end;
end;

function JsonNum(Obj: TJSONObject; const Name: string; Def: Double): Double;
var
  D: TJSONData;
begin
  Result := Def;
  if Obj = nil then
    Exit;
  D := Obj.Find(Name);
  if (D <> nil) and (D.JSONType <> jtNull) then
    try
      Result := D.AsFloat;
    except
      Result := Def;
    end;
end;

function FmtCueTime(V: Double): string;
var
  M: Integer;
  S: Double;
begin
  if V < 0 then
    V := 0;
  M := Trunc(V / 60.0);
  S := V - M * 60.0;
  Result := Format('%.2d:', [M]) + FormatFloat('00.0', S);
end;

function StepTitle(const Name: string): string;
begin
  if Name = 'probe_input' then
    Result := '读取视频信息'
  else if Name = 'extract_audio' then
    Result := '抽取音频'
  else if Name = 'transcribe' then
    Result := '语音识别'
  else if Name = 'translate' then
    Result := '翻译'
  else if Name = 'subtitles' then
    Result := '生成字幕'
  else if Name = 'synthesize' then
    Result := '配音合成'
  else if Name = 'export_mp4' then
    Result := '导出 MP4'
  else
    Result := Name;
end;

function StripPathNoise(const S: string): string;
var
  I: Integer;
begin
  Result := S;
  // Replace any drive-letter path token with a neutral placeholder so the
  // status line and grids never show machine paths.
  I := 1;
  while I <= Length(Result) - 1 do
  begin
    if (Result[I] in ['A'..'Z', 'a'..'z']) and (Result[I + 1] = ':') then
    begin
      Delete(Result, I, 2);
      Continue;
    end;
    Inc(I);
  end;
end;

function FriendlyError(const Raw: string): string;
var
  S: string;
begin
  S := LowerCase(Raw);
  if Pos('input file not found', S) > 0 then
    Result := '输入文件不存在，请确认文件未被移动或删除；然后点「重试」。'
  else if Pos('no video stream', S) > 0 then
    Result := '输入文件不包含视频画面，请换一个视频文件。'
  else if Pos('ffmpeg', S) > 0 then
    Result := 'FFmpeg 处理失败，请检查输入文件是否损坏，或到「设置」检查 FFmpeg 路径。'
  else if Pos('zasr', S) > 0 then
    Result := '语音识别组件不可用，请到「设置」检查语音识别相关路径。'
  else if Pos('zub_asr', S) > 0 then
    Result := '语音识别组件不可用，请到「设置」检查语音识别相关路径。'
  else if Pos('tts', S) > 0 then
    Result := '配音组件不可用，请到「设置」检查配音相关路径。'
  else if (Pos('ct2', S) > 0) or (Pos('translat', S) > 0) then
    Result := '翻译组件不可用，请到「设置」检查翻译解释器与翻译脚本路径。'
  else
    Result := '处理失败，请查看处理日志后重试。';
  Result := StripPathNoise(Result);
end;

procedure KillProcessTree(PID: Integer);
var
  P: TProcess;
begin
  if PID <= 0 then
    Exit;
  P := TProcess.Create(nil);
  try
    try
      P.Executable := 'taskkill';
      P.Parameters.Add('/PID');
      P.Parameters.Add(IntToStr(PID));
      P.Parameters.Add('/T');
      P.Parameters.Add('/F');
      P.Options := [poNoConsole, poWaitOnExit];
      P.Execute;
    except
      // best effort; the direct child is terminated afterwards
    end;
  finally
    P.Free;
  end;
end;

function SourceIndex(const V: string): Integer;
begin
  if V = 'zh' then
    Result := 1
  else if V = 'en' then
    Result := 2
  else
    Result := 0;
end;

function VoiceIndexById(const V: string): Integer;
var
  I: Integer;
begin
  for I := 0 to High(VoiceIds) do
    if VoiceIds[I] = V then
      Exit(I);
  Result := 0;
end;

{ TZubTask }

constructor TZubTask.Create;
begin
  inherited Create;
  LogLines := TStringList.Create;
  Status := tsPending;
  StatusText := '待处理';
  StageLabel := '等待';
  Pct := 0;
  ElapsedText := '—';
  Proc := nil;
  ProgressLinesDone := 0;
end;

destructor TZubTask.Destroy;
begin
  if Proc <> nil then
  begin
    try
      if Proc.Running then
        Proc.Terminate(1);
    except
    end;
    FreeAndNil(Proc);
  end;
  FreeAndNil(LogLines);
  inherited Destroy;
end;

{ TZubMainForm }

function TZubMainForm.SelectedTask: TZubTask;
begin
  if (FSelectedIndex >= 0) and (FSelectedIndex < Length(FTasks)) then
    Result := FTasks[FSelectedIndex]
  else
    Result := nil;
end;

function TZubMainForm.FirstPending: TZubTask;
var
  I: Integer;
begin
  Result := nil;
  for I := 0 to Length(FTasks) - 1 do
    if FTasks[I].Status = tsPending then
      Exit(FTasks[I]);
end;

function TZubMainForm.HasPending: Boolean;
begin
  Result := FirstPending <> nil;
end;

procedure TZubMainForm.FormCreate(Sender: TObject);
begin
  FSelectedIndex := -1;
  FRunningTask := nil;
  FShownOnce := False;
  FSettingsDlg := nil;
  FAutoCloseAt := 0;
  FStatusKind := 1;
  FLastRawError := '';

  FConfig := ZubLoadConfig;
  FDark := FConfig.Theme = 'dark';
  if (GOptionTheme = 'dark') or (GOptionTheme = 'light') then
    FDark := GOptionTheme = 'dark';

  GridTasks.ColCount := 5;
  GridTasks.RowCount := 2;
  GridTasks.FixedRows := 1;
  GridTasks.FixedCols := 0;
  GridTasks.ColWidths[0] := 196;
  GridTasks.ColWidths[1] := 92;
  GridTasks.ColWidths[2] := 66;
  GridTasks.ColWidths[3] := 72;
  GridTasks.ColWidths[4] := 126;
  GridTasks.Cells[0, 0] := '文件';
  GridTasks.Cells[1, 0] := '阶段';
  GridTasks.Cells[2, 0] := '进度';
  GridTasks.Cells[3, 0] := '耗时';
  GridTasks.Cells[4, 0] := '状态';
  GridTasks.Font.Size := 10;
  GridTasks.Anchors := [akTop, akLeft, akRight, akBottom];

  GridCues.ColCount := 4;
  GridCues.RowCount := 2;
  GridCues.FixedRows := 1;
  GridCues.FixedCols := 0;
  GridCues.ColWidths[0] := 70;
  GridCues.ColWidths[1] := 70;
  GridCues.ColWidths[2] := 250;
  GridCues.ColWidths[3] := 274;
  GridCues.Cells[0, 0] := '开始';
  GridCues.Cells[1, 0] := '结束';
  GridCues.Cells[2, 0] := '原文';
  GridCues.Cells[3, 0] := '译文';
  GridCues.Font.Size := 10;

  MemoLog.Font.Size := 10;
  ProgressBar.Style := pbstNormal;
  ProgressBar.Position := 0;

  CbSrcLang.ItemIndex := SourceIndex(FConfig.SourceLang);
  if FConfig.TargetLang = 'en' then
    CbTgtLang.ItemIndex := 1
  else
    CbTgtLang.ItemIndex := 0;
  CbVoice.ItemIndex := VoiceIndexById(FConfig.Voice);

  ApplyTheme;
  RefreshComponentLabel;
  UpdateOutRootDisplay;
  RefreshTasksGrid;
  ShowSelectedTask;
  SetStatus('就绪：请添加视频后开始处理', 1);
end;

procedure TZubMainForm.FormShow(Sender: TObject);
begin
  if FShownOnce then
    Exit;
  FShownOnce := True;
  if GOptionJobDir <> '' then
    LoadJobDir(GOptionJobDir, True);
  if GOptionAutoInput <> '' then
  begin
    AddTaskPath(GOptionAutoInput, True);
    if GOptionAutoRun then
      BtnStartClick(nil);
  end;
  if GOptionAutoCloseMs > 0 then
    FAutoCloseAt := Now + (GOptionAutoCloseMs / 86400000.0);
  if GOptionOpenSettings then
    ShowSettingsNonModal;
  ActiveControl := nil;
end;

procedure TZubMainForm.FormDestroy(Sender: TObject);
var
  I: Integer;
begin
  if FRunningTask <> nil then
  begin
    if FRunningTask.Proc <> nil then
    begin
      try
        if FRunningTask.Proc.Running then
        begin
          KillProcessTree(FRunningTask.Proc.ProcessID);
          FRunningTask.Proc.Terminate(1);
        end;
      except
      end;
      FreeAndNil(FRunningTask.Proc);
    end;
    FRunningTask := nil;
  end;
  for I := 0 to Length(FTasks) - 1 do
    FTasks[I].Free;
  SetLength(FTasks, 0);
end;

procedure TZubMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := True;
  if FRunningTask <> nil then
  begin
    if MessageDlg('任务正在处理，确定退出并停止处理吗？', mtConfirmation, [mbYes, mbNo], 0) = mrYes then
      CancelRunningTask
    else
      CanClose := False;
  end;
end;

procedure TZubMainForm.ApplyTheme;
var
  P: TZPalette;
begin
  P := ApplyZubTheme(FDark);
  Color := P.Bg;
  ZubStylePanel(PnlHeader, P.Surface);
  ZubStylePanel(PnlHeaderLine, P.Border);
  ZubStylePanel(PnlParams, P.Surface);
  ZubStylePanel(PnlParamsLine, P.Border);
  ZubStylePanel(PnlBottom, P.Surface);
  ZubStylePanel(PnlBottomLine, P.Border);
  ZubStylePanel(PnlBody, P.Bg);
  ZubStylePanel(PnlList, P.Surface);
  ZubStylePanel(PnlRight, P.Surface);
  ZubStylePanel(PnlBrandTile, P.Accent);
  PnlBrandTile.Font.Color := P.AccentInk;
  ZubStyleLabel(LblBrand, P, 0);
  ZubStyleLabel(LblSubtitle, P, 1);
  ZubStyleLabel(LblListTitle, P, 0);
  ZubStyleLabel(LblListHint, P, 1);
  ZubStyleLabel(LblPreviewTitle, P, 0);
  ZubStyleLabel(LblPreviewMeta, P, 1);
  ZubStyleLabel(LblLogTitle, P, 0);
  ZubStyleLabel(LblSrcLang, P, 1);
  ZubStyleLabel(LblTgtLang, P, 1);
  ZubStyleLabel(LblVoice, P, 1);
  ZubStyleLabel(LblOutRoot, P, 1);
  ZubStyleLabel(LblVersion, P, 1);
  ZubStyleLabel(LblComponents, P, 1);
  ZubStyleCombo(CbSrcLang, P);
  ZubStyleCombo(CbTgtLang, P);
  ZubStyleCombo(CbVoice, P);
  ZubStyleInput(EdOutRoot, P);
  ZubStyleMemo(MemoLog, P);
  ZubStyleGrid(GridTasks, P);
  ZubStyleGrid(GridCues, P);
  if FDark then
    BtnTheme.Caption := '浅色'
  else
    BtnTheme.Caption := '深色';
  ZubStyleButton(BtnStart, P, True);
  BtnAdd.Font.Color := P.Text;
  BtnStop.Font.Color := P.Text;
  BtnRetry.Font.Color := P.Text;
  BtnSettings.Font.Color := P.Text;
  BtnTheme.Font.Color := P.Text;
  BtnPickOut.Font.Color := P.Text;
  BtnExportSrt.Font.Color := P.Text;
  BtnOpenOutDir.Font.Color := P.Text;
  SetStatus(LblStatus.Caption, FStatusKind);
  RefreshComponentLabel;
end;

procedure TZubMainForm.SetStatus(const Msg: string; Kind: Integer);
var
  P: TZPalette;
begin
  FStatusKind := Kind;
  LblStatus.Caption := Msg;
  P := GZubPalette;
  case Kind of
    2: LblStatus.Font.Color := P.Accent;
    3: LblStatus.Font.Color := P.Success;
    4: LblStatus.Font.Color := P.Warning;
    5: LblStatus.Font.Color := P.Danger;
  else
    LblStatus.Font.Color := P.Muted;
  end;
end;

procedure TZubMainForm.RefreshComponentLabel;
var
  Ready: Boolean;
begin
  LblComponents.Caption := ZubComponentStatus(FConfig);
  Ready := ZubComponentsReady(FConfig);
  if Ready then
    LblComponents.Font.Color := GZubPalette.Success
  else
    LblComponents.Font.Color := GZubPalette.Warning;
end;

procedure TZubMainForm.UpdateOutRootDisplay;
var
  DefRoot, Cur: string;
begin
  DefRoot := ExcludeTrailingPathDelimiter(ZubDefaultOutputRoot);
  Cur := ExcludeTrailingPathDelimiter(FConfig.OutputRoot);
  if GOptionDemoMask or SameText(Cur, DefRoot) then
    EdOutRoot.Text := '程序目录\outputs'
  else
    EdOutRoot.Text := '自定义输出目录（已在设置中配置）';
end;

procedure TZubMainForm.AppendLog(Task: TZubTask; const Msg: string);
begin
  if Task = nil then
    Exit;
  Task.LogLines.Add(Msg);
  if (FSelectedIndex >= 0) and (FSelectedIndex < Length(FTasks)) and
    (FTasks[FSelectedIndex] = Task) then
  begin
    MemoLog.Lines.Add(Msg);
    MemoLog.SelStart := Length(MemoLog.Text);
    MemoLog.SelLength := 0;
  end;
end;

procedure TZubMainForm.AddTaskPath(const Path: string; SelectIt: Boolean);
var
  T: TZubTask;
  Idx: Integer;
begin
  T := TZubTask.Create;
  T.InputPath := Path;
  T.DisplayName := ExtractFileName(Path);
  if T.DisplayName = '' then
    T.DisplayName := Path;
  T.Status := tsPending;
  T.StatusText := '待处理';
  T.StageLabel := '等待';
  T.Pct := 0;
  T.ElapsedText := '—';
  T.LogLines.Add('等待处理：' + T.DisplayName);
  SetLength(FTasks, Length(FTasks) + 1);
  Idx := High(FTasks);
  FTasks[Idx] := T;
  if SelectIt then
    FSelectedIndex := Idx;
  RefreshTasksGrid;
  ShowSelectedTask;
end;

procedure TZubMainForm.PopulateTaskFromJob(Task: TZubTask; const Dir: string;
  SynthesizeLog: Boolean);
var
  ProjD, TransD, OutD, StepD, CueD: TJSONData;
  ProjObj, TransObj, OutObj, StepObj, CueObj: TJSONObject;
  Steps, Cues: TJSONArray;
  I, N: Integer;
  StepName, StepStatus, StatusStr, InPath: string;
  Dur, Total: Double;
  Cue: TZubCue;
begin
  Total := 0;
  ProjObj := nil;
  TransObj := nil;
  if FileExists(IncludeTrailingPathDelimiter(Dir) + 'project.json') then
  begin
    try
      ProjD := GetJSON(ReadUtf8File(IncludeTrailingPathDelimiter(Dir) + 'project.json'));
      if (ProjD <> nil) and (ProjD.JSONType = jtObject) then
        ProjObj := TJSONObject(ProjD);
    except
      ProjObj := nil;
    end;
  end;
  if ProjObj <> nil then
  begin
    StatusStr := JsonStr(ProjObj, 'status', '');
    if StatusStr = 'failed' then
    begin
      Task.Status := tsFailed;
      Task.StatusText := '失败';
      Task.StageLabel := '处理失败';
    end
    else if StatusStr = 'done' then
    begin
      Task.Status := tsDone;
      Task.StatusText := '已完成';
      Task.StageLabel := '已完成';
      Task.Pct := 100;
    end;
    if Task.InputPath = '' then
    begin
      InPath := JsonStr(ProjObj, 'input', '');
      if InPath <> '' then
        Task.InputPath := InPath;
    end;
    if Task.Direction = '' then
      Task.Direction := JsonStr(ProjObj, 'source_lang', '') + '→' + JsonStr(ProjObj, 'target_lang', '');
    StepD := ProjObj.Find('steps');
    if (StepD <> nil) and (StepD.JSONType = jtArray) then
    begin
      Steps := TJSONArray(StepD);
      for I := 0 to Steps.Count - 1 do
      begin
        if Steps.Items[I].JSONType <> jtObject then
          Continue;
        StepObj := TJSONObject(Steps.Items[I]);
        StepName := JsonStr(StepObj, 'name', '');
        StepStatus := JsonStr(StepObj, 'status', '');
        Dur := JsonNum(StepObj, 'duration_s', 0);
        Total := Total + Dur;
        if SynthesizeLog and (StepStatus = 'ok') then
          Task.LogLines.Add(Format('[%s] 已完成（%.1fs）', [StepTitle(StepName), Dur]));
      end;
    end;
    OutD := ProjObj.Find('outputs');
    if (OutD <> nil) and (OutD.JSONType = jtObject) then
    begin
      OutObj := TJSONObject(OutD);
      Task.OutputMp4 := JsonStr(OutObj, 'mp4', '');
    end;
  end;
  if (Task.OutputMp4 = '') and FileExists(IncludeTrailingPathDelimiter(Dir) + 'output.mp4') then
    Task.OutputMp4 := 'output.mp4';
  if Total > 0 then
  begin
    Task.ElapsedSec := Total;
    Task.ElapsedText := Format('%.1fs', [Total]);
  end;
  if TransObj = nil then
    if FileExists(IncludeTrailingPathDelimiter(Dir) + 'translation.json') then
    begin
      try
        TransD := GetJSON(ReadUtf8File(IncludeTrailingPathDelimiter(Dir) + 'translation.json'));
        if (TransD <> nil) and (TransD.JSONType = jtObject) then
          TransObj := TJSONObject(TransD);
      except
        TransObj := nil;
      end;
    end;
  if TransObj <> nil then
  begin
    Task.Direction := JsonStr(TransObj, 'direction', Task.Direction);
    CueD := TransObj.Find('cues');
    if (CueD <> nil) and (CueD.JSONType = jtArray) then
    begin
      Cues := TJSONArray(CueD);
      N := Cues.Count;
      SetLength(Task.Cues, N);
      for I := 0 to N - 1 do
      begin
        if Cues.Items[I].JSONType <> jtObject then
          Continue;
        CueObj := TJSONObject(Cues.Items[I]);
        Cue.StartS := FmtCueTime(JsonNum(CueObj, 'start', 0));
        Cue.EndS := FmtCueTime(JsonNum(CueObj, 'end', 0));
        Cue.SourceText := JsonStr(CueObj, 'source_text', '');
        Cue.TargetText := JsonStr(CueObj, 'text', '');
        Task.Cues[I] := Cue;
      end;
    end;
  end;
  if Task.Status = tsDone then
  begin
    Task.StatusText := '已完成';
    Task.StageLabel := '已完成';
    Task.Pct := 100;
  end;
  if Task.DisplayName = '' then
  begin
    Task.DisplayName := ExtractFileName(Task.InputPath);
    if Task.DisplayName = '' then
      Task.DisplayName := ExtractFileName(ExcludeTrailingPathDelimiter(Dir));
  end;
  if Task.LogLines.Count = 0 then
    Task.LogLines.Add('已加载任务：' + Task.DisplayName);
end;

procedure TZubMainForm.LoadJobDir(const Dir: string; SelectIt: Boolean);
var
  T: TZubTask;
  Clean: string;
  Idx: Integer;
begin
  Clean := ExcludeTrailingPathDelimiter(Trim(Dir));
  if (Clean = '') or not DirectoryExists(Clean) then
  begin
    SetStatus('未找到任务目录，无法加载已完成任务。', 5);
    Exit;
  end;
  T := TZubTask.Create;
  T.OutDir := Clean;
  T.LogLines.Clear;
  PopulateTaskFromJob(T, Clean, True);
  if T.Status = tsDone then
  begin
    T.LogLines.Add('已完成：' + T.OutputMp4);
    T.LogLines.Add(Format('共 %d 条字幕，总耗时 %s。', [Length(T.Cues), T.ElapsedText]));
  end
  else if T.Status = tsFailed then
  begin
    T.ErrorHint := '处理失败，请查看处理日志后重试。';
    T.LogLines.Add('失败原因：' + T.ErrorHint);
  end;
  SetLength(FTasks, Length(FTasks) + 1);
  Idx := High(FTasks);
  FTasks[Idx] := T;
  if SelectIt then
    FSelectedIndex := Idx;
  RefreshTasksGrid;
  ShowSelectedTask;
  if T.Status = tsDone then
    SetStatus('已加载已完成任务：' + T.DisplayName + '（' + T.OutputMp4 + '）', 3)
  else if T.Status = tsFailed then
    SetStatus('已加载失败任务：' + T.DisplayName + '，可点「重试」。', 5);
end;

procedure TZubMainForm.RefreshTasksGrid;
var
  I, Cnt: Integer;
  T: TZubTask;
begin
  Cnt := Length(FTasks);
  if Cnt = 0 then
  begin
    GridTasks.RowCount := 2;
    for I := 0 to 4 do
      GridTasks.Cells[I, 1] := '';
  end
  else
  begin
    GridTasks.RowCount := Cnt + 1;
    for I := 0 to Cnt - 1 do
    begin
      T := FTasks[I];
      GridTasks.Cells[0, I + 1] := T.DisplayName;
      GridTasks.Cells[1, I + 1] := T.StageLabel;
      GridTasks.Cells[2, I + 1] := IntToStr(T.Pct) + '%';
      GridTasks.Cells[3, I + 1] := T.ElapsedText;
      GridTasks.Cells[4, I + 1] := T.StatusText;
    end;
  end;
  if (FSelectedIndex >= 0) and (FSelectedIndex < Cnt) then
    GridTasks.Row := FSelectedIndex + 1
  else
    GridTasks.Row := 0;
  GridTasks.Invalidate;
  UpdateButtons;
end;

procedure TZubMainForm.ShowSelectedTask;
var
  T: TZubTask;
  I, Cnt: Integer;
begin
  T := SelectedTask;
  ProgressBar.Position := 0;
  if T = nil then
  begin
    LblPreviewTitle.Caption := '字幕时间轴 · 未选择任务';
    if Length(FTasks) = 0 then
      LblPreviewMeta.Caption := '尚未添加任务：点「添加视频」选择本地视频或音频文件'
    else
      LblPreviewMeta.Caption := '选择左侧任务查看原文、译文与输出信息';
    GridCues.RowCount := 2;
    for I := 0 to 3 do
      GridCues.Cells[I, 1] := '';
    MemoLog.Lines.Clear;
    UpdateButtons;
    Exit;
  end;

  LblPreviewTitle.Caption := '字幕时间轴 · ' + T.DisplayName;
  LblPreviewMeta.Font.Color := GZubPalette.Muted;
  case T.Status of
    tsDone:
      LblPreviewMeta.Caption := Format('已完成 · 方向 %s · %d 条字幕 · 输出 %s · 耗时 %s',
        [T.Direction, Length(T.Cues), T.OutputMp4, T.ElapsedText]);
    tsFailed:
      begin
        LblPreviewMeta.Caption := '处理失败：' + T.ErrorHint;
        LblPreviewMeta.Font.Color := GZubPalette.Danger;
      end;
    tsRunning:
      LblPreviewMeta.Caption := Format('%s · %d%% · 耗时 %s', [T.StageLabel, T.Pct, T.ElapsedText]);
    tsCancelled:
      LblPreviewMeta.Caption := '已取消 · 点击「重试」重新处理该任务';
  else
    LblPreviewMeta.Caption := '待处理 · 点击「开始处理」开始翻译配音';
  end;
  ProgressBar.Position := T.Pct;

  Cnt := Length(T.Cues);
  if Cnt = 0 then
  begin
    GridCues.RowCount := 2;
    for I := 0 to 3 do
      GridCues.Cells[I, 1] := '';
  end
  else
  begin
    GridCues.RowCount := Cnt + 1;
    for I := 0 to Cnt - 1 do
    begin
      GridCues.Cells[0, I + 1] := T.Cues[I].StartS;
      GridCues.Cells[1, I + 1] := T.Cues[I].EndS;
      GridCues.Cells[2, I + 1] := T.Cues[I].SourceText;
      GridCues.Cells[3, I + 1] := T.Cues[I].TargetText;
    end;
  end;
  MemoLog.Lines.BeginUpdate;
  MemoLog.Lines.Assign(T.LogLines);
  MemoLog.Lines.EndUpdate;
  UpdateButtons;
end;

procedure TZubMainForm.UpdateButtons;
var
  T: TZubTask;
begin
  T := SelectedTask;
  BtnAdd.Enabled := FRunningTask = nil;
  BtnStart.Enabled := (FRunningTask = nil) and HasPending;
  BtnStop.Enabled := FRunningTask <> nil;
  BtnRetry.Enabled := (FRunningTask = nil) and (T <> nil) and
    (T.Status in [tsFailed, tsCancelled]);
  BtnExportSrt.Enabled := (T <> nil) and (Length(T.Cues) > 0);
  BtnOpenOutDir.Enabled := (T <> nil) and (T.Status = tsDone) and
    (T.OutDir <> '') and DirectoryExists(T.OutDir);
end;

procedure TZubMainForm.StartTask(Task: TZubTask);
var
  Base, Stamp, OutDir, Script, Worker: string;
  P: TProcess;
begin
  if (Task = nil) or (FRunningTask <> nil) then
    Exit;
  Base := ChangeFileExt(ExtractFileName(Task.InputPath), '');
  if Base = '' then
    Base := 'clip';
  if Task.OutDir = '' then
  begin
    Stamp := FormatDateTime('yyyymmdd_hhnnss', Now);
    OutDir := IncludeTrailingPathDelimiter(FConfig.OutputRoot) + Base + '_' + Stamp;
    Task.OutDir := OutDir;
  end;
  ForceDirectories(Task.OutDir);
  Task.ProgressFile := IncludeTrailingPathDelimiter(Task.OutDir) + 'progress.jsonl';
  Task.LogFile := IncludeTrailingPathDelimiter(Task.OutDir) + 'worker.log';
  Task.ProgressLinesDone := 0;
  Task.Pct := 1;
  Task.StageLabel := '准备中';
  Task.Status := tsRunning;
  Task.StatusText := '处理中';
  Task.ErrorHint := '';
  Task.StartedTick := GetTickCount64;
  Task.ElapsedSec := 0;
  Task.ElapsedText := '0.0s';
  Task.Cues := nil;
  Task.OutputMp4 := '';
  Task.LogLines.Clear;
  Task.LogLines.Add('开始处理：' + Task.DisplayName);
  FLastRawError := '';

  Script := ZubScriptPath(FConfig);
  Worker := Trim(FConfig.WorkerPython);
  if Worker = '' then
    Worker := FConfig.AsrPython;

  P := TProcess.Create(nil);
  try
    P.Executable := Worker;
    P.CurrentDirectory := FConfig.RepoDir;
    P.Options := [poNoConsole];
    P.Parameters.Add('-X');
    P.Parameters.Add('utf8');
    P.Parameters.Add(Script);
    P.Parameters.Add('--input'); P.Parameters.Add(Task.InputPath);
    P.Parameters.Add('--outdir'); P.Parameters.Add(Task.OutDir);
    P.Parameters.Add('--source-lang'); P.Parameters.Add(FConfig.SourceLang);
    P.Parameters.Add('--target-lang'); P.Parameters.Add(FConfig.TargetLang);
    P.Parameters.Add('--voice'); P.Parameters.Add(FConfig.Voice);
    P.Parameters.Add('--progress-file'); P.Parameters.Add(Task.ProgressFile);
    P.Parameters.Add('--log-file'); P.Parameters.Add(Task.LogFile);
    P.Parameters.Add('--ffmpeg'); P.Parameters.Add(FConfig.Ffmpeg);
    P.Parameters.Add('--ffprobe'); P.Parameters.Add(FConfig.Ffprobe);
    P.Parameters.Add('--asr-dir'); P.Parameters.Add(FConfig.AsrDir);
    P.Parameters.Add('--asr-python'); P.Parameters.Add(FConfig.AsrPython);
    P.Parameters.Add('--asr-lab-root'); P.Parameters.Add(FConfig.AsrLabRoot);
    P.Parameters.Add('--tts-dir'); P.Parameters.Add(FConfig.TtsDir);
    P.Parameters.Add('--tts-python'); P.Parameters.Add(FConfig.TtsPython);
    P.Parameters.Add('--tts-lab-root'); P.Parameters.Add(FConfig.TtsLabRoot);
    P.Parameters.Add('--ct2-python'); P.Parameters.Add(FConfig.Ct2Python);
    P.Parameters.Add('--ct2-translate'); P.Parameters.Add(FConfig.Ct2Translate);
    P.Execute;
    Task.Proc := P;
    FRunningTask := Task;
  except
    FreeAndNil(P);
    Task.Proc := nil;
    Task.Status := tsFailed;
    Task.StatusText := '失败';
    Task.StageLabel := '启动失败';
    Task.ErrorHint := '无法启动工作进程，请到「设置」检查工作进程 Python 与仓库目录。';
    AppendLog(Task, '失败原因：' + Task.ErrorHint);
    SetStatus('处理失败：' + Task.ErrorHint, 5);
  end;

  RefreshTasksGrid;
  ShowSelectedTask;
  if FRunningTask <> nil then
    SetStatus('正在处理：' + Task.DisplayName + ' · ' + Task.StageLabel, 2);
end;

procedure TZubMainForm.HandleProgressLine(Task: TZubTask; const Line: string);
var
  D: TJSONData;
  J: TJSONObject;
  Ev, St, Lbl, Msg, Err: string;
  PctInt: Integer;
  Dur: Double;
begin
  D := nil;
  try
    D := GetJSON(Line);
  except
    D := nil;
  end;
  if (D = nil) or (D.JSONType <> jtObject) then
  begin
    D.Free;
    Exit;
  end;
  J := TJSONObject(D);
  try
    Ev := JsonStr(J, 'event', '');
    if Ev = 'stage' then
    begin
      St := JsonStr(J, 'status', 'running');
      Lbl := JsonStr(J, 'label', '');
      PctInt := Round(JsonNum(J, 'pct', Task.Pct));
      if St = 'running' then
      begin
        Task.StageLabel := Lbl;
        Task.Pct := PctInt;
        Task.StatusText := '处理中';
        AppendLog(Task, '[' + Lbl + '] 开始');
      end
      else
      begin
        if PctInt > Task.Pct then
          Task.Pct := PctInt;
        Task.StageLabel := Lbl;
        Dur := JsonNum(J, 'duration_s', 0);
        Msg := JsonStr(J, 'message', '');
        if Msg <> '' then
        begin
          if Dur > 0 then
            AppendLog(Task, Format('[%s] %s（%.1fs）', [Lbl, Msg, Dur]))
          else
            AppendLog(Task, Format('[%s] %s', [Lbl, Msg]));
        end;
      end;
    end
    else if Ev = 'done' then
    begin
      Task.Pct := 100;
    end
    else if Ev = 'failed' then
    begin
      Err := JsonStr(J, 'error', '');
      if Err = '' then
        Err := JsonStr(J, 'message', '');
      FLastRawError := Err;
    end;
  finally
    J.Free;
  end;
end;

procedure TZubMainForm.PollRunningTask;
var
  T: TZubTask;
  Data, Clean, ErrRaw, StatusStr: string;
  Lines: TStringList;
  I, Idx, ExitCode: Integer;
  Running: Boolean;
  P: Integer;
  ProjD, ErrD: TJSONData;
  ProjObj: TJSONObject;
  ErrArr: TJSONArray;
  NextTask: TZubTask;
begin
  T := FRunningTask;
  if T = nil then
    Exit;

  // 1. read complete progress lines
  Data := ReadUtf8File(T.ProgressFile);
  if Data <> '' then
  begin
    if Data[Length(Data)] <> #10 then
    begin
      P := LastDelimiter(#10, Data);
      if P > 0 then
        Data := Copy(Data, 1, P)
      else
        Data := '';
    end;
    if Data <> '' then
    begin
      Clean := StringReplace(Data, #13 + #10, #10, [rfReplaceAll]);
      Clean := StringReplace(Clean, #10, LineEnding, [rfReplaceAll]);
      Lines := TStringList.Create;
      try
        Lines.Text := Clean;
        for I := T.ProgressLinesDone to Lines.Count - 1 do
          if Trim(Lines[I]) <> '' then
            HandleProgressLine(T, Lines[I]);
        T.ProgressLinesDone := Lines.Count;
      finally
        Lines.Free;
      end;
    end;
  end;

  // 2. elapsed + live grid update
  T.ElapsedSec := (GetTickCount64 - T.StartedTick) / 1000.0;
  T.ElapsedText := Format('%.1fs', [T.ElapsedSec]);

  Running := False;
  if T.Proc <> nil then
  try
    Running := T.Proc.Running;
  except
    Running := False;
  end;

  if Running then
  begin
    Idx := -1;
    for I := 0 to Length(FTasks) - 1 do
      if FTasks[I] = T then
      begin
        Idx := I;
        Break;
      end;
    if Idx >= 0 then
    begin
      GridTasks.Cells[1, Idx + 1] := T.StageLabel;
      GridTasks.Cells[2, Idx + 1] := IntToStr(T.Pct) + '%';
      GridTasks.Cells[3, Idx + 1] := T.ElapsedText;
      GridTasks.Cells[4, Idx + 1] := T.StatusText;
      if Idx = FSelectedIndex then
      begin
        ProgressBar.Position := T.Pct;
        LblPreviewMeta.Caption := Format('%s · %d%% · 耗时 %s',
          [T.StageLabel, T.Pct, T.ElapsedText]);
        SetStatus('正在处理：' + T.DisplayName + ' · ' + T.StageLabel +
          Format('（%d%%）', [T.Pct]), 2);
      end;
    end;
    Exit;
  end;

  // 3. process exited: finalize
  ExitCode := -1;
  if T.Proc <> nil then
  begin
    try
      ExitCode := T.Proc.ExitCode;
    except
      ExitCode := -1;
    end;
    FreeAndNil(T.Proc);
  end;
  FRunningTask := nil;

  StatusStr := '';
  ErrRaw := FLastRawError;
  if FileExists(IncludeTrailingPathDelimiter(T.OutDir) + 'project.json') then
  begin
    ProjD := nil;
    try
      ProjD := GetJSON(ReadUtf8File(IncludeTrailingPathDelimiter(T.OutDir) + 'project.json'));
      if (ProjD <> nil) and (ProjD.JSONType = jtObject) then
      begin
        ProjObj := TJSONObject(ProjD);
        StatusStr := JsonStr(ProjObj, 'status', '');
        if ErrRaw = '' then
        begin
          ErrD := ProjObj.Find('errors');
          if (ErrD <> nil) and (ErrD.JSONType = jtArray) then
          begin
            ErrArr := TJSONArray(ErrD);
            if ErrArr.Count > 0 then
              ErrRaw := ErrArr.Items[0].AsString;
          end;
        end;
      end;
    except
      StatusStr := '';
    end;
    ProjD.Free;
  end;

  if (ExitCode = 0) and (StatusStr = 'done') then
  begin
    T.Status := tsDone;
    T.StatusText := '已完成';
    T.StageLabel := '已完成';
    T.Pct := 100;
    PopulateTaskFromJob(T, T.OutDir, False);
    AppendLog(T, Format('已完成：%s（%.1fs）', [T.OutputMp4, T.ElapsedText]));
    SetStatus('处理完成：' + T.DisplayName, 3);
  end
  else
  begin
    T.Status := tsFailed;
    T.StatusText := '失败';
    T.StageLabel := '处理失败';
    T.Pct := 0;
    T.ErrorHint := FriendlyError(ErrRaw);
    AppendLog(T, '失败原因：' + T.ErrorHint);
    SetStatus('处理失败：' + T.ErrorHint, 5);
  end;

  RefreshTasksGrid;
  ShowSelectedTask;

  NextTask := FirstPending;
  if NextTask <> nil then
    StartTask(NextTask);
end;

procedure TZubMainForm.CancelRunningTask;
var
  T: TZubTask;
begin
  T := FRunningTask;
  if T = nil then
    Exit;
  FRunningTask := nil;
  if T.Proc <> nil then
  begin
    try
      if T.Proc.Running then
      begin
        KillProcessTree(T.Proc.ProcessID);
        try
          T.Proc.Terminate(1);
        except
        end;
      end;
    except
    end;
    FreeAndNil(T.Proc);
  end;
  T.ElapsedSec := (GetTickCount64 - T.StartedTick) / 1000.0;
  T.ElapsedText := Format('%.1fs', [T.ElapsedSec]);
  T.Status := tsCancelled;
  T.StatusText := '已取消';
  T.StageLabel := '已取消';
  AppendLog(T, '已取消：用户点击停止，工作进程已终止。');
  SetStatus('已取消：' + T.DisplayName, 4);
  RefreshTasksGrid;
  ShowSelectedTask;
end;

procedure TZubMainForm.TmrPollTimer(Sender: TObject);
begin
  if FAutoCloseAt > 0 then
  begin
    if Now >= FAutoCloseAt then
    begin
      FAutoCloseAt := 0;
      Close;
      Exit;
    end;
  end;
  if FRunningTask <> nil then
    PollRunningTask;
end;

procedure TZubMainForm.BtnAddClick(Sender: TObject);
var
  Dlg: TOpenDialog;
begin
  Dlg := TOpenDialog.Create(Self);
  try
    Dlg.Title := '选择要翻译配音的视频或音频';
    Dlg.Filter := '视频与音频 (*.mp4;*.mkv;*.mov;*.avi;*.webm;*.wav;*.mp3;*.m4a)|*.mp4;*.mkv;*.mov;*.avi;*.webm;*.wav;*.mp3;*.m4a|所有文件 (*.*)|*.*';
    if Dlg.Execute then
    begin
      AddTaskPath(Dlg.FileName, True);
      SetStatus('已添加任务：' + ExtractFileName(Dlg.FileName) + '；点击「开始处理」开始。', 0);
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TZubMainForm.BtnStartClick(Sender: TObject);
var
  T: TZubTask;
begin
  if FRunningTask <> nil then
    Exit;
  try
    FConfig.TargetLang := TargetLabels[EnsureRange(CbTgtLang.ItemIndex, 0, 1)];
    FConfig.SourceLang := SourceLabels[EnsureRange(CbSrcLang.ItemIndex, 0, 2)];
    FConfig.Voice := VoiceIds[EnsureRange(CbVoice.ItemIndex, 0, 3)];
  except
  end;
  if (FConfig.SourceLang <> 'auto') and (FConfig.SourceLang = FConfig.TargetLang) then
  begin
    SetStatus('源语言与目标语言不能相同，请调整「源语言」或「目标语言」。', 5);
    Exit;
  end;
  T := SelectedTask;
  if (T = nil) or (T.Status <> tsPending) then
    T := FirstPending;
  if T = nil then
  begin
    SetStatus('没有待处理任务：请先点「添加视频」，或选中失败/取消的任务点「重试」。', 1);
    Exit;
  end;
  StartTask(T);
end;

procedure TZubMainForm.BtnStopClick(Sender: TObject);
begin
  CancelRunningTask;
end;

procedure TZubMainForm.BtnRetryClick(Sender: TObject);
var
  T: TZubTask;
begin
  if FRunningTask <> nil then
    Exit;
  T := SelectedTask;
  if (T = nil) or not (T.Status in [tsFailed, tsCancelled]) then
  begin
    SetStatus('请选中一个失败或已取消的任务再点「重试」。', 1);
    Exit;
  end;
  T.Status := tsPending;
  T.StatusText := '待处理';
  T.StageLabel := '等待';
  T.Pct := 0;
  T.ElapsedText := '—';
  T.ElapsedSec := 0;
  T.ErrorHint := '';
  T.OutDir := '';
  T.Cues := nil;
  T.OutputMp4 := '';
  T.LogLines.Clear;
  T.LogLines.Add('已重置，等待重新处理：' + T.DisplayName);
  RefreshTasksGrid;
  ShowSelectedTask;
  StartTask(T);
end;

procedure TZubMainForm.BtnSettingsClick(Sender: TObject);
begin
  OpenSettingsModal;
end;

procedure TZubMainForm.OpenSettingsModal;
var
  Dlg: TZubSettingsForm;
begin
  Dlg := TZubSettingsForm.Create(Self);
  try
    Dlg.Config := FConfig;
    Dlg.ThemeDark := FDark;
    if Dlg.ShowModal = mrOk then
    begin
      FConfig := Dlg.Config;
      ZubSaveConfig(FConfig);
      FDark := FConfig.Theme = 'dark';
      CbSrcLang.ItemIndex := SourceIndex(FConfig.SourceLang);
      if FConfig.TargetLang = 'en' then
        CbTgtLang.ItemIndex := 1
      else
        CbTgtLang.ItemIndex := 0;
      CbVoice.ItemIndex := VoiceIndexById(FConfig.Voice);
      ApplyTheme;
      UpdateOutRootDisplay;
      SetStatus('设置已保存并生效。', 3);
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TZubMainForm.ShowSettingsNonModal;
begin
  if FSettingsDlg <> nil then
    Exit;
  FSettingsDlg := TZubSettingsForm.Create(Self);
  FSettingsDlg.Config := FConfig;
  FSettingsDlg.ThemeDark := FDark;
  FSettingsDlg.Show;
  FSettingsDlg.ActiveControl := nil;
end;

procedure TZubMainForm.BtnThemeClick(Sender: TObject);
begin
  FDark := not FDark;
  if FDark then
    FConfig.Theme := 'dark'
  else
    FConfig.Theme := 'light';
  try
    ZubSaveConfig(FConfig);
  except
  end;
  ApplyTheme;
end;

procedure TZubMainForm.BtnPickOutClick(Sender: TObject);
var
  Picked: string;
begin
  if GOptionDemoMask then
    Exit;
  Picked := FConfig.OutputRoot;
  if SelectDirectory('选择输出根目录', '', Picked) then
  begin
    FConfig.OutputRoot := ExcludeTrailingPathDelimiter(Picked);
    try
      ZubSaveConfig(FConfig);
    except
    end;
    UpdateOutRootDisplay;
    SetStatus('输出位置已更新。', 3);
  end;
end;

procedure TZubMainForm.BtnExportSrtClick(Sender: TObject);
var
  T: TZubTask;
  Dlg: TSaveDialog;
  Src, Dst, Content: string;
  I: Integer;
begin
  T := SelectedTask;
  if (T = nil) or (Length(T.Cues) = 0) then
    Exit;
  Dlg := TSaveDialog.Create(Self);
  try
    Dlg.Title := '导出字幕文件';
    Dlg.Filter := 'SRT 字幕 (*.srt)|*.srt';
    Dlg.DefaultExt := 'srt';
    Dlg.FileName := ChangeFileExt(T.DisplayName, '') + '.srt';
    if not Dlg.Execute then
      Exit;
    Dst := Dlg.FileName;
    Src := IncludeTrailingPathDelimiter(T.OutDir) + 'target.srt';
    try
      if FileExists(Src) then
        WriteUtf8File(Dst, ReadUtf8File(Src))
      else
      begin
        Content := '';
        for I := 0 to Length(T.Cues) - 1 do
        begin
          Content := Content + IntToStr(I + 1) + LineEnding +
            StringReplace(StringReplace(T.Cues[I].StartS, '.', ',', []), ':', ':', [rfReplaceAll]) +
            ' --> ' + StringReplace(T.Cues[I].EndS, '.', ',', []) + LineEnding +
            T.Cues[I].TargetText + LineEnding + LineEnding;
        end;
        WriteUtf8File(Dst, Content);
      end;
      SetStatus('字幕已导出：' + ExtractFileName(Dst), 3);
    except
      SetStatus('导出字幕失败，请检查目标位置是否可写。', 5);
    end;
  finally
    Dlg.Free;
  end;
end;

procedure TZubMainForm.BtnOpenOutDirClick(Sender: TObject);
var
  T: TZubTask;
begin
  T := SelectedTask;
  if (T <> nil) and (T.OutDir <> '') and DirectoryExists(T.OutDir) then
    OpenDocument(T.OutDir);
end;

procedure TZubMainForm.GridTasksClick(Sender: TObject);
begin
  if (GridTasks.Row >= 1) and (GridTasks.Row <= Length(FTasks)) then
    FSelectedIndex := GridTasks.Row - 1
  else
    FSelectedIndex := -1;
  ShowSelectedTask;
end;

procedure TZubMainForm.GridTasksPrepareCanvas(Sender: TObject; aCol,
  aRow: Integer; aState: TGridDrawState);
var
  T: TZubTask;
  P: TZPalette;
begin
  if (aRow >= 1) and (aRow <= Length(FTasks)) and not (gdSelected in aState) then
  begin
    T := FTasks[aRow - 1];
    P := GZubPalette;
    if T.Status = tsDone then
      GridTasks.Canvas.Font.Color := P.Success
    else if T.Status = tsFailed then
      GridTasks.Canvas.Font.Color := P.Danger
    else if T.Status = tsRunning then
      GridTasks.Canvas.Font.Color := P.Accent
    else if T.Status = tsCancelled then
      GridTasks.Canvas.Font.Color := P.Warning;
  end;
end;

function BuildSmokeOutput(const Checks: TJSONArray; Ok: Boolean;
  Form: TZubMainForm): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.Add('ok', Ok);
  Result.Add('checks', Checks);
  Result.Add('errors', TJSONArray.Create);
  Result.Add('theme', Form.FDark);
  Result.Add('tasks', Length(Form.FTasks));
  Result.Add('cues', Form.GridCues.RowCount - 1);
end;

function RunGuiSmoke(const OutFile: string): Integer;
var
  Form: TZubMainForm;
  Checks: TJSONArray;
  Ok: Boolean;
  Dlg: TZubSettingsForm;
  OldDark: Boolean;
  TmpDir, OutPath, Text, Friendly: string;
  TaskCount: Integer;
  FS: TFileStream;

  procedure AddCheck(const Name: string; Cond: Boolean);
  var
    C: TJSONObject;
  begin
    if not Cond then
      Ok := False;
    C := TJSONObject.Create;
    C.Add('name', Name);
    C.Add('pass', Cond);
    Checks.Add(C);
  end;

begin
  Form := ZubMainForm;
  Checks := TJSONArray.Create;
  Ok := True;
  AddCheck('main form created', Form <> nil);
  if Form = nil then
    Exit(1);
  AddCheck('tasks grid has 5 columns and header',
    (Form.GridTasks.ColCount = 5) and (Form.GridTasks.Cells[0, 0] = '文件') and
    (Form.GridTasks.Cells[4, 0] = '状态'));
  AddCheck('cues grid has 4 columns and header',
    (Form.GridCues.ColCount = 4) and (Form.GridCues.Cells[0, 0] = '开始') and
    (Form.GridCues.Cells[3, 0] = '译文'));
  AddCheck('out root display hides drive path', Pos(':\', Form.EdOutRoot.Text) = 0);
  AddCheck('components label populated', Pos('组件：', Form.LblComponents.Caption) = 1);

  Form.AddTaskPath('sintel_clip_18s.mp4', True);
  TaskCount := Length(Form.FTasks);
  AddCheck('add task shows pending status',
    (TaskCount >= 1) and (Form.FTasks[TaskCount - 1].StatusText = '待处理') and
    (Form.GridTasks.Cells[4, TaskCount] = '待处理'));

  OldDark := Form.FDark;
  Form.BtnThemeClick(nil);
  AddCheck('theme toggle flips palette', Form.FDark <> OldDark);
  AddCheck('theme applies header surface',
    Form.PnlHeader.Color = ZubPaletteFor(Form.FDark).Surface);
  Form.BtnThemeClick(nil);
  AddCheck('theme toggle restores', Form.FDark = OldDark);

  Dlg := TZubSettingsForm.Create(Application);
  try
    Dlg.Config := Form.FConfig;
    Dlg.ThemeDark := Form.FDark;
    Dlg.Show;
    Application.ProcessMessages;
    AddCheck('settings theme combo matches', Dlg.CbTheme.ItemIndex = Ord(Form.FDark));
    AddCheck('settings voice combo in range', Dlg.CbDefVoice.ItemIndex in [0..3]);
    AddCheck('settings source combo in range', Dlg.CbDefSource.ItemIndex in [0..2]);
    AddCheck('settings path edits bound', (Trim(Dlg.EdPath0.Text) <> '') and
      (Trim(Dlg.EdPath11.Text) <> ''));
    Dlg.Close;
  finally
    Dlg.Free;
  end;

  TmpDir := IncludeTrailingPathDelimiter(ZubExeDir) + 'Temp' + PathDelim + 'smoke_job';
  ForceDirectories(TmpDir);
  WriteUtf8File(TmpDir + PathDelim + 'project.json',
    '{"tool":"Z-Dub Studio","status":"done","input":"samples/demo.mp4","source_lang":"en","target_lang":"zh",' +
    '"steps":[{"name":"probe_input","status":"ok","duration_s":0.4},' +
    '{"name":"transcribe","status":"ok","duration_s":16.8},' +
    '{"name":"export_mp4","status":"ok","duration_s":0.6}],' +
    '"outputs":{"mp4":"output.mp4"}}');
  WriteUtf8File(TmpDir + PathDelim + 'translation.json',
    '{"direction":"en-zh","cues":[{"start":0.0,"end":2.5,"text":"你好，世界","source_text":"Hello world"},' +
    '{"start":2.5,"end":5.0,"text":"欢迎使用","source_text":"Welcome"}]}');
  Form.LoadJobDir(TmpDir, True);
  TaskCount := Length(Form.FTasks);
  AddCheck('job dir loads done task', Form.FTasks[TaskCount - 1].Status = tsDone);
  AddCheck('job dir parses cues', Length(Form.FTasks[TaskCount - 1].Cues) = 2);
  AddCheck('cues grid shows translation',
    (Form.GridCues.RowCount >= 3) and (Form.GridCues.Cells[3, 1] = '你好，世界'));
  AddCheck('export srt enabled after done', Form.BtnExportSrt.Enabled);
  AddCheck('task log synthesized', Form.FTasks[TaskCount - 1].LogLines.Count >= 3);
  DeleteFile(TmpDir + PathDelim + 'project.json');
  DeleteFile(TmpDir + PathDelim + 'translation.json');
  RemoveDir(TmpDir);

  Friendly := FriendlyError('input file not found: demo\missing.mp4');
  AddCheck('friendly error maps missing input',
    (Pos('输入文件不存在', Friendly) = 1) and (Pos(':\', Friendly) = 0));
  Friendly := FriendlyError('zASR-WhisperCPP selftest failed rc=1: tools/example.py');
  AddCheck('friendly error maps asr', Pos('语音识别', Friendly) > 0);

  OutPath := OutFile;
  if OutPath = '' then
    OutPath := ZubExeDir + 'smoke_gui_result.json';
  try
    Text := BuildSmokeOutput(Checks, Ok, Form).AsJSON;
    FS := TFileStream.Create(OutPath, fmCreate);
    try
      if Length(Text) > 0 then
        FS.WriteBuffer(Text[1], Length(Text));
    finally
      FS.Free;
    end;
  except
    Ok := False;
  end;
  Checks.Free;
  if Ok then
    Result := 0
  else
    Result := 1;
end;

end.