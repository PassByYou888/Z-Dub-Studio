unit Zub.Theme;

{ Z-Dub Studio - two calm, high-contrast palettes shared by the main window
  and the settings dialog, based on the Z-Studio 2.10 productivity-tool tokens. }

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  Graphics, Controls, StdCtrls, Grids, ExtCtrls, Forms, ComCtrls;

type
  TZPalette = record
    Bg: TColor;
    Surface: TColor;
    Surface2: TColor;
    Border: TColor;
    Text: TColor;
    Muted: TColor;
    Accent: TColor;
    AccentInk: TColor;
    AccentSoft: TColor;
    Success: TColor;
    Warning: TColor;
    Danger: TColor;
  end;

var
  GZubPalette: TZPalette;
  GZubDark: Boolean = False;

function ZubPaletteFor(Dark: Boolean): TZPalette;
function ApplyZubTheme(Dark: Boolean): TZPalette;
procedure ApplyZubFonts(Form: TCustomForm);
procedure ZubStyleLabel(L: TLabel; P: TZPalette; Kind: Integer);
procedure ZubStylePanel(Pnl: TPanel; Color: TColor);
procedure ZubStyleInput(E: TCustomEdit; P: TZPalette);
procedure ZubStyleCombo(Cb: TComboBox; P: TZPalette);
procedure ZubStyleMemo(M: TCustomMemo; P: TZPalette);
procedure ZubStyleGrid(G: TStringGrid; P: TZPalette);
procedure ZubStyleButton(B: TButton; P: TZPalette; Primary: Boolean);

implementation

function C(const R, G, B: Byte): TColor;
begin
  Result := TColor(R or (G shl 8) or (B shl 16));
end;

function ZubPaletteFor(Dark: Boolean): TZPalette;
begin
  if Dark then
  begin
    Result.Bg := C($0B, $11, $20);
    Result.Surface := C($11, $1A, $2E);
    Result.Surface2 := C($17, $23, $3C);
    Result.Border := C($33, $41, $55);
    Result.Text := C($E2, $E8, $F0);
    Result.Muted := C($94, $A3, $B8);
    Result.Accent := C($81, $8C, $F8);
    Result.AccentInk := C($0B, $11, $20);
    Result.AccentSoft := C($1E, $2A, $4A);
    Result.Success := C($4A, $DE, $80);
    Result.Warning := C($FB, $BF, $24);
    Result.Danger := C($F8, $71, $71);
  end
  else
  begin
    Result.Bg := C($F5, $F7, $FB);
    Result.Surface := C($FF, $FF, $FF);
    Result.Surface2 := C($EE, $F2, $F8);
    Result.Border := C($CB, $D5, $E1);
    Result.Text := C($1E, $29, $3B);
    Result.Muted := C($5B, $6B, $80);
    Result.Accent := C($4F, $46, $E5);
    Result.AccentInk := C($FF, $FF, $FF);
    Result.AccentSoft := C($E0, $E7, $FF);
    Result.Success := C($15, $80, $3D);
    Result.Warning := C($B4, $53, $09);
    Result.Danger := C($B9, $1C, $1C);
  end;
end;

function ApplyZubTheme(Dark: Boolean): TZPalette;
begin
  GZubDark := Dark;
  GZubPalette := ZubPaletteFor(Dark);
  Result := GZubPalette;
end;

procedure ApplyZubFonts(Form: TCustomForm);
begin
  if Form = nil then
    Exit;
  Form.Font.Name := 'Microsoft YaHei UI';
  Form.Font.Quality := fqCleartypeNatural;
end;

procedure ZubStyleLabel(L: TLabel; P: TZPalette; Kind: Integer);
begin
  if L = nil then
    Exit;
  case Kind of
    0: L.Font.Color := P.Text;
    1: L.Font.Color := P.Muted;
    2: L.Font.Color := P.Accent;
    3: L.Font.Color := P.Success;
    4: L.Font.Color := P.Warning;
    5: L.Font.Color := P.Danger;
  else
    L.Font.Color := P.Text;
  end;
end;

procedure ZubStylePanel(Pnl: TPanel; Color: TColor);
begin
  if Pnl = nil then
    Exit;
  Pnl.Color := Color;
  Pnl.BevelOuter := bvNone;
end;

procedure ZubStyleInput(E: TCustomEdit; P: TZPalette);
begin
  if E = nil then
    Exit;
  E.Color := P.Surface2;
  E.Font.Color := P.Text;
end;

procedure ZubStyleCombo(Cb: TComboBox; P: TZPalette);
begin
  if Cb = nil then
    Exit;
  Cb.Color := P.Surface2;
  Cb.Font.Color := P.Text;
end;

procedure ZubStyleMemo(M: TCustomMemo; P: TZPalette);
begin
  if M = nil then
    Exit;
  M.Color := P.Surface2;
  M.Font.Color := P.Text;
end;

procedure ZubStyleGrid(G: TStringGrid; P: TZPalette);
begin
  if G = nil then
    Exit;
  G.Color := P.Surface;
  G.FixedColor := P.Surface2;
  G.Font.Color := P.Text;
  G.AlternateColor := P.Bg;
end;

procedure ZubStyleButton(B: TButton; P: TZPalette; Primary: Boolean);
begin
  if B = nil then
    Exit;
  if Primary then
  begin
    B.Font.Color := P.AccentInk;
    B.Font.Style := [fsBold];
  end
  else
  begin
    B.Font.Color := P.Text;
    B.Font.Style := [];
  end;
end;

end.