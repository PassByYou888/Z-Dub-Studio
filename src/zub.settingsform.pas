unit Zub.SettingsForm;

{ Z-Dub Studio - settings dialog (real LFM form): component paths, default
  source/target language, voice and theme. All visuals live in the .lfm. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils, Classes, Math, Controls, Forms, StdCtrls, ExtCtrls, Dialogs, LCLIntf,
  Zub.Theme, Zub.Config, Zub.AppOptions;

type
  TZubSettingsForm = class(TForm)
    LblTitle: TLabel;
    LblSubtitle: TLabel;
    LblSecPaths: TLabel;
    LblPath0: TLabel;
    EdPath0: TEdit;
    BtnPath0: TButton;
    LblPath1: TLabel;
    EdPath1: TEdit;
    BtnPath1: TButton;
    LblPath2: TLabel;
    EdPath2: TEdit;
    BtnPath2: TButton;
    LblPath3: TLabel;
    EdPath3: TEdit;
    BtnPath3: TButton;
    LblPath4: TLabel;
    EdPath4: TEdit;
    BtnPath4: TButton;
    LblPath5: TLabel;
    EdPath5: TEdit;
    BtnPath5: TButton;
    LblPath6: TLabel;
    EdPath6: TEdit;
    BtnPath6: TButton;
    LblPath7: TLabel;
    EdPath7: TEdit;
    BtnPath7: TButton;
    LblPath8: TLabel;
    EdPath8: TEdit;
    BtnPath8: TButton;
    LblPath9: TLabel;
    EdPath9: TEdit;
    BtnPath9: TButton;
    LblPath10: TLabel;
    EdPath10: TEdit;
    BtnPath10: TButton;
    LblPath11: TLabel;
    EdPath11: TEdit;
    BtnPath11: TButton;
    LblSecDefaults: TLabel;
    LblDefSource: TLabel;
    CbDefSource: TComboBox;
    LblDefTarget: TLabel;
    CbDefTarget: TComboBox;
    LblDefVoice: TLabel;
    CbDefVoice: TComboBox;
    LblTheme: TLabel;
    CbTheme: TComboBox;
    LblStatus: TLabel;
    BtnReset: TButton;
    BtnCancel: TButton;
    BtnSave: TButton;
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure BtnBrowseClick(Sender: TObject);
    procedure BtnResetClick(Sender: TObject);
    procedure BtnSaveClick(Sender: TObject);
  private
    FConfig: TZubConfig;
    FThemeDark: Boolean;
    FEdits: array[0..11] of TEdit;
    FButtons: array[0..11] of TButton;
    FLabels: array[0..11] of TLabel;
    procedure BindArrays;
    procedure LoadControls(const Cfg: TZubConfig);
    function CollectConfig: TZubConfig;
    procedure ApplyTheme(Dark: Boolean);
    procedure SetStatus(const Msg: string; Kind: Integer);
    procedure SetPathValue(Idx: Integer; const Value: string);
    function GetPathValue(Idx: Integer): string;
  public
    property Config: TZubConfig read FConfig write FConfig;
    property ThemeDark: Boolean read FThemeDark write FThemeDark;
  end;

implementation

{$R *.lfm}

const
  VoiceValues: array[0..3] of string = ('3', '10', '50', '1');
  SourceValues: array[0..2] of string = ('auto', 'zh', 'en');
  TargetValues: array[0..1] of string = ('zh', 'en');

function VoiceLabel(const V: string): string;
begin
  if V = '10' then
    Result := '10 · 中文女声'
  else if V = '50' then
    Result := '50 · 中文女声'
  else if V = '1' then
    Result := '1 · 英文女声'
  else
    Result := '3 · 中文女声（默认）';
end;

function VoiceIndex(const V: string): Integer;
begin
  if V = '10' then
    Result := 1
  else if V = '50' then
    Result := 2
  else if V = '1' then
    Result := 3
  else
    Result := 0;
end;

procedure TZubSettingsForm.BindArrays;
begin
  FEdits[0] := EdPath0; FEdits[1] := EdPath1; FEdits[2] := EdPath2;
  FEdits[3] := EdPath3; FEdits[4] := EdPath4; FEdits[5] := EdPath5;
  FEdits[6] := EdPath6; FEdits[7] := EdPath7; FEdits[8] := EdPath8;
  FEdits[9] := EdPath9; FEdits[10] := EdPath10; FEdits[11] := EdPath11;
  FButtons[0] := BtnPath0; FButtons[1] := BtnPath1; FButtons[2] := BtnPath2;
  FButtons[3] := BtnPath3; FButtons[4] := BtnPath4; FButtons[5] := BtnPath5;
  FButtons[6] := BtnPath6; FButtons[7] := BtnPath7; FButtons[8] := BtnPath8;
  FButtons[9] := BtnPath9; FButtons[10] := BtnPath10; FButtons[11] := BtnPath11;
  FLabels[0] := LblPath0; FLabels[1] := LblPath1; FLabels[2] := LblPath2;
  FLabels[3] := LblPath3; FLabels[4] := LblPath4; FLabels[5] := LblPath5;
  FLabels[6] := LblPath6; FLabels[7] := LblPath7; FLabels[8] := LblPath8;
  FLabels[9] := LblPath9; FLabels[10] := LblPath10; FLabels[11] := LblPath11;
end;

procedure TZubSettingsForm.FormCreate(Sender: TObject);
begin
  BindArrays;
  FConfig := ZubDefaultConfig;
  FThemeDark := False;
  CbDefSource.ItemIndex := 0;
  CbDefTarget.ItemIndex := 0;
  CbDefVoice.ItemIndex := 0;
  CbTheme.ItemIndex := 0;
end;

procedure TZubSettingsForm.FormShow(Sender: TObject);
begin
  LoadControls(FConfig);
  if FThemeDark then
    CbTheme.ItemIndex := 1
  else
    CbTheme.ItemIndex := 0;
  ApplyTheme(FThemeDark);
  BtnSave.Enabled := not GOptionDemoMask;
  if GOptionDemoMask then
    SetStatus('演示模式：本机路径已隐藏，保存按钮已禁用。', 1)
  else
    SetStatus('', 1);
  ActiveControl := nil;
end;

procedure TZubSettingsForm.SetPathValue(Idx: Integer; const Value: string);
begin
  FEdits[Idx].Text := Value;
end;

function TZubSettingsForm.GetPathValue(Idx: Integer): string;
begin
  Result := Trim(FEdits[Idx].Text);
end;

procedure TZubSettingsForm.LoadControls(const Cfg: TZubConfig);
var
  I: Integer;
begin
  SetPathValue(0, ZubDisplayPath(Cfg.Ffmpeg, GOptionDemoMask));
  SetPathValue(1, ZubDisplayPath(Cfg.Ffprobe, GOptionDemoMask));
  SetPathValue(2, ZubDisplayPath(Cfg.AsrDir, GOptionDemoMask));
  SetPathValue(3, ZubDisplayPath(Cfg.AsrLabRoot, GOptionDemoMask));
  SetPathValue(4, ZubDisplayPath(Cfg.RepoDir, GOptionDemoMask));
  SetPathValue(5, ZubDisplayPath(Cfg.WorkerPython, GOptionDemoMask));
  SetPathValue(6, ZubDisplayPath(Cfg.Ct2Python, GOptionDemoMask));
  SetPathValue(7, ZubDisplayPath(Cfg.Ct2Translate, GOptionDemoMask));
  SetPathValue(8, ZubDisplayPath(Cfg.TtsDir, GOptionDemoMask));
  SetPathValue(9, ZubDisplayPath(Cfg.TtsLabRoot, GOptionDemoMask));
  SetPathValue(10, ZubDisplayPath(Cfg.TtsPython, GOptionDemoMask));
  SetPathValue(11, ZubDisplayPath(Cfg.OutputRoot, GOptionDemoMask));
  for I := 0 to 11 do
    FButtons[I].Enabled := not GOptionDemoMask;

  if Cfg.SourceLang = 'zh' then
    CbDefSource.ItemIndex := 1
  else if Cfg.SourceLang = 'en' then
    CbDefSource.ItemIndex := 2
  else
    CbDefSource.ItemIndex := 0;
  if Cfg.TargetLang = 'en' then
    CbDefTarget.ItemIndex := 1
  else
    CbDefTarget.ItemIndex := 0;
  CbDefVoice.ItemIndex := VoiceIndex(Cfg.Voice);
  if Cfg.Theme = 'dark' then
    CbTheme.ItemIndex := 1
  else
    CbTheme.ItemIndex := 0;
end;

function TZubSettingsForm.CollectConfig: TZubConfig;
begin
  Result := FConfig;
  Result.Ffmpeg := GetPathValue(0);
  Result.Ffprobe := GetPathValue(1);
  Result.AsrDir := GetPathValue(2);
  Result.AsrLabRoot := GetPathValue(3);
  Result.RepoDir := GetPathValue(4);
  Result.WorkerPython := GetPathValue(5);
  Result.Ct2Python := GetPathValue(6);
  Result.Ct2Translate := GetPathValue(7);
  Result.TtsDir := GetPathValue(8);
  Result.TtsLabRoot := GetPathValue(9);
  Result.TtsPython := GetPathValue(10);
  Result.OutputRoot := GetPathValue(11);
  Result.SourceLang := SourceValues[EnsureRange(CbDefSource.ItemIndex, 0, 2)];
  Result.TargetLang := TargetValues[EnsureRange(CbDefTarget.ItemIndex, 0, 1)];
  Result.Voice := VoiceValues[EnsureRange(CbDefVoice.ItemIndex, 0, 3)];
  if CbTheme.ItemIndex = 1 then
    Result.Theme := 'dark'
  else
    Result.Theme := 'light';
end;

procedure TZubSettingsForm.ApplyTheme(Dark: Boolean);
var
  P: TZPalette;
  I: Integer;
begin
  P := ApplyZubTheme(Dark);
  Color := P.Bg;
  ZubStyleLabel(LblTitle, P, 0);
  ZubStyleLabel(LblSubtitle, P, 1);
  ZubStyleLabel(LblSecPaths, P, 0);
  ZubStyleLabel(LblSecDefaults, P, 0);
  for I := 0 to 11 do
  begin
    ZubStyleLabel(FLabels[I], P, 1);
    ZubStyleInput(FEdits[I], P);
  end;
  ZubStyleLabel(LblDefSource, P, 1);
  ZubStyleLabel(LblDefTarget, P, 1);
  ZubStyleLabel(LblDefVoice, P, 1);
  ZubStyleLabel(LblTheme, P, 1);
  ZubStyleLabel(LblStatus, P, 1);
  ZubStyleCombo(CbDefSource, P);
  ZubStyleCombo(CbDefTarget, P);
  ZubStyleCombo(CbDefVoice, P);
  ZubStyleCombo(CbTheme, P);
  BtnSave.Font.Color := P.Text;
  BtnCancel.Font.Color := P.Text;
  BtnReset.Font.Color := P.Text;
end;

procedure TZubSettingsForm.SetStatus(const Msg: string; Kind: Integer);
var
  P: TZPalette;
begin
  LblStatus.Caption := Msg;
  P := ZubPaletteFor(FThemeDark);
  case Kind of
    3: LblStatus.Font.Color := P.Success;
    5: LblStatus.Font.Color := P.Danger;
  else
    LblStatus.Font.Color := P.Muted;
  end;
end;

procedure TZubSettingsForm.BtnBrowseClick(Sender: TObject);
var
  Idx: Integer;
  Cur, Picked: string;
  Dlg: TOpenDialog;
begin
  Idx := (Sender as TButton).Tag;
  if (Idx < 0) or (Idx > 11) then
    Exit;
  Cur := GetPathValue(Idx);
  if GOptionDemoMask or (Cur = '（演示模式已隐藏本机路径）') then
    Exit;
  if Idx in [2, 3, 8, 9, 11] then
  begin
    Picked := Cur;
    if SelectDirectory('选择目录', '', Picked) then
      SetPathValue(Idx, Picked);
  end
  else
  begin
    Dlg := TOpenDialog.Create(Self);
    try
      Dlg.Title := '选择文件';
      Dlg.Filter := '所有文件 (*.*)|*.*';
      if FileExists(Cur) then
        Dlg.InitialDir := ExtractFileDir(Cur);
      Dlg.FileName := Cur;
      if Dlg.Execute then
        SetPathValue(Idx, Dlg.FileName);
    finally
      Dlg.Free;
    end;
  end;
end;

procedure TZubSettingsForm.BtnResetClick(Sender: TObject);
var
  D: TZubConfig;
begin
  D := ZubDefaultConfig;
  D.Theme := FConfig.Theme;
  FConfig := D;
  LoadControls(FConfig);
  SetStatus('已恢复默认路径与参数；点击「保存并应用」后生效。', 1);
end;

procedure TZubSettingsForm.BtnSaveClick(Sender: TObject);
var
  Cfg: TZubConfig;
begin
  Cfg := CollectConfig;
  if Trim(Cfg.WorkerPython) = '' then
  begin
    SetStatus('工作进程 Python 不能为空，请检查路径后重试。', 5);
    Exit;
  end;
  if Trim(Cfg.OutputRoot) = '' then
  begin
    SetStatus('输出根目录不能为空，请检查路径后重试。', 5);
    Exit;
  end;
  if (Cfg.SourceLang <> 'auto') and (Cfg.SourceLang = Cfg.TargetLang) then
  begin
    SetStatus('源语言与目标语言不能相同；请把源语言改为「自动检测」或选择另一种语言。', 5);
    Exit;
  end;
  FConfig := Cfg;
  ModalResult := mrOk;
end;

end.