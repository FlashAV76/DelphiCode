{******************************************************************************}
{                       Delphi Code Question Dialog                          }
{   Asks the user to answer questions posed by the AI backend (opencode's    }
{   "question" tool / question.asked SSE event). Supports single and multi   }
{   choice options plus a free-text custom answer.                          }
{******************************************************************************}

unit CnDelphiCodeQuestionFrm;

{$I DelphiCode.inc}

{$IFDEF CNWIZARDS_CNDELPHICODEWIZARD}

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, Dialogs,
  StdCtrls, ExtCtrls;

type
  TCnQuestionOption = record
    Text: string;
    Description: string;
  end;

  TCnQuestion = record
    Id: string;
    Header: string;
    Question: string;
    Multiple: Boolean;
    Custom: Boolean;
    Options: array of TCnQuestionOption;
  end;

  TCnQuestionList = array of TCnQuestion;
  TCnAnswerList = array of TStringList;

// Shows a modal dialog with the given questions. On success (True), Answers
// holds one TStringList per question with the selected option labels; the
// custom free-text answer (if any) replaces the options for single-select and
// is appended last for multi-select. Caller frees the lists.
function ShowDelphiCodeQuestionDialog(const Questions: TCnQuestionList;
  out Answers: TCnAnswerList): Boolean;

implementation

type
  TDelphiCodeQuestionForm = class(TForm)
  private
    FScroll: TScrollBox;
    FBtnPanel: TPanel;
    FBtnOk: TButton;
    FBtnCancel: TButton;
    FQuestions: TCnQuestionList;
    FAnswers: TCnAnswerList;
    FOptControls: array of array of TControl;
    FCustomEdits: array of TMemo;
    procedure BuildUI;
    procedure CollectAnswers;
    procedure BtnOkClick(Sender: TObject);
    procedure BtnCancelClick(Sender: TObject);
  public
    constructor CreateQuestion(AOwner: TComponent; const Questions: TCnQuestionList);
    property Answers: TCnAnswerList read FAnswers;
  end;

function ShowDelphiCodeQuestionDialog(const Questions: TCnQuestionList;
  out Answers: TCnAnswerList): Boolean;
var
  Frm: TDelphiCodeQuestionForm;
  I: Integer;
begin
  Result := False;
  SetLength(Answers, 0);
  Frm := TDelphiCodeQuestionForm.CreateQuestion(nil, Questions);
  try
    if Frm.ShowModal = mrOk then
    begin
      Answers := Frm.Answers;
      Result := True;
    end;
  finally
    Frm.Free;
  end;
  if not Result then
    for I := 0 to Length(Answers) - 1 do
      Answers[I].Free;
end;

{ TDelphiCodeQuestionForm }

constructor TDelphiCodeQuestionForm.CreateQuestion(AOwner: TComponent;
  const Questions: TCnQuestionList);
begin
  inherited CreateNew(AOwner);
  FQuestions := Questions;
  Caption := 'Question';
  Position := poScreenCenter;
  BorderStyle := bsDialog;
  ClientWidth := 520;
  ClientHeight := 560;

  FBtnPanel := TPanel.Create(Self);
  FBtnPanel.Parent := Self;
  FBtnPanel.Align := alBottom;
  FBtnPanel.Height := 44;
  FBtnPanel.BevelOuter := bvNone;

  FBtnOk := TButton.Create(Self);
  FBtnOk.Parent := FBtnPanel;
  FBtnOk.Caption := 'OK';
  FBtnOk.Default := True;
  FBtnOk.OnClick := BtnOkClick;
  FBtnOk.Left := 520 - 176;
  FBtnOk.Top := 8;
  FBtnOk.Width := 80;
  FBtnOk.Height := 28;

  FBtnCancel := TButton.Create(Self);
  FBtnCancel.Parent := FBtnPanel;
  FBtnCancel.Caption := 'Cancel';
  FBtnCancel.Cancel := True;
  FBtnCancel.OnClick := BtnCancelClick;
  FBtnCancel.Left := 520 - 88;
  FBtnCancel.Top := 8;
  FBtnCancel.Width := 80;
  FBtnCancel.Height := 28;

  FScroll := TScrollBox.Create(Self);
  FScroll.Parent := Self;
  FScroll.Align := alClient;
  FScroll.BorderStyle := bsNone;
  FScroll.VertScrollBar.Tracking := True;

  BuildUI;
end;

procedure TDelphiCodeQuestionForm.BuildUI;
var
  I, J, Y, W, RowH, Cols, ColW, Gap, Col, OptTop: Integer;
  RowMaxBottom: Integer;
  P: TPanel;
  Lbl: TLabel;
  Opt: TControl;
  CustomLbl: TLabel;
  Ed: TMemo;
begin
  W := FScroll.ClientWidth - 24;
  Y := 8;
  SetLength(FOptControls, Length(FQuestions));
  SetLength(FCustomEdits, Length(FQuestions));

  for I := 0 to High(FQuestions) do
  begin
    P := TPanel.Create(Self);
    P.Parent := FScroll;
    P.BevelOuter := bvLowered;
    P.BevelKind := bkFlat;
    P.Left := 8;
    P.Top := Y;
    P.Width := W;
    P.Height := 40;
    P.Anchors := [akLeft, akTop, akRight];

    // Header (short label)
    Lbl := TLabel.Create(P);
    Lbl.Parent := P;
    Lbl.Left := 8;
    Lbl.Top := 5;
    Lbl.Width := P.Width - 16;
    Lbl.Font.Style := [fsBold];
    if FQuestions[I].Header <> '' then
      Lbl.Caption := FQuestions[I].Header
    else
      Lbl.Caption := Format('Question %d', [I + 1]);

    // Full question text (wraps)
    Lbl := TLabel.Create(P);
    Lbl.Parent := P;
    Lbl.Left := 8;
    Lbl.Top := 26;
    Lbl.Width := P.Width - 16;
    Lbl.AutoSize := True;
    Lbl.WordWrap := True;
    Lbl.Caption := FQuestions[I].Question;
    Y := Y + 24 + Lbl.Height + 8;

    // Options laid out in a 2-column grid so the dialog uses the full width
    // instead of stacking every choice in one narrow vertical column. Each
    // option is a cell of (colW x auto-height); a description, when present,
    // sits under the label in the same cell. Row height advances by the tallest
    // cell in that row (description lengths vary between columns).
    SetLength(FOptControls[I], Length(FQuestions[I].Options));
    Cols := 2;
    Gap := 16;
    ColW := (P.Width - 28 - Gap) div Cols; // left margin 14, right margin 14
    RowMaxBottom := 0;
    for J := 0 to High(FQuestions[I].Options) do
    begin
      Col := J mod Cols;
      // Start a new row when wrapping back to column 0 (except the first cell).
      if (J > 0) and (Col = 0) then
      begin
        Y := RowMaxBottom + 4;
        RowMaxBottom := 0;
      end;
      OptTop := Y;
      RowH := 20;
      if FQuestions[I].Multiple then
        Opt := TCheckBox.Create(P)
      else
        Opt := TRadioButton.Create(P);
      Opt.Parent := P;
      Opt.Left := 14 + Col * (ColW + Gap);
      Opt.Top := OptTop;
      Opt.Width := ColW;
      if Opt is TCheckBox then
        TCheckBox(Opt).Caption := FQuestions[I].Options[J].Text
      else
        TRadioButton(Opt).Caption := FQuestions[I].Options[J].Text;
      FOptControls[I][J] := Opt;
      if OptTop + RowH > RowMaxBottom then
        RowMaxBottom := OptTop + RowH;

      if FQuestions[I].Options[J].Description <> '' then
      begin
        Lbl := TLabel.Create(P);
        Lbl.Parent := P;
        Lbl.Left := Opt.Left + 16;
        Lbl.Top := OptTop + RowH;
        Lbl.Width := ColW - 16;
        Lbl.Font.Color := clGrayText;
        Lbl.AutoSize := True;
        Lbl.WordWrap := True;
        Lbl.Caption := FQuestions[I].Options[J].Description;
        if Lbl.Top + Lbl.Height > RowMaxBottom then
          RowMaxBottom := Lbl.Top + Lbl.Height;
      end;
    end;
    // Advance past the last row of options.
    Y := RowMaxBottom + 6;

    // Free-text custom answer (opencode default custom=true)
    CustomLbl := TLabel.Create(P);
    CustomLbl.Parent := P;
    CustomLbl.Left := 14;
    CustomLbl.Top := Y;
    CustomLbl.Width := P.Width - 24;
    CustomLbl.Caption := 'Type your own answer:';

    Ed := TMemo.Create(P);
    Ed.Parent := P;
    Ed.Left := 14;
    Ed.Top := Y + 18;
    Ed.Width := P.Width - 28;
    Ed.Height := 57; // ~3 lines for a comfortably sized custom answer
    Ed.ScrollBars := ssVertical;
    Ed.WordWrap := True;
    FCustomEdits[I] := Ed;
    Y := Y + 18 + Ed.Height + 4;

    P.Height := Y - P.Top + 6;
    Y := Y + 10;
  end;
end;

procedure TDelphiCodeQuestionForm.CollectAnswers;
var
  I, J: Integer;
  SL: TStringList;
  Opt: TControl;
  CustomText: string;
begin
  SetLength(FAnswers, Length(FQuestions));
  for I := 0 to High(FQuestions) do
  begin
    SL := TStringList.Create;
    CustomText := Trim(FCustomEdits[I].Text);
    if FQuestions[I].Multiple then
    begin
      for J := 0 to High(FOptControls[I]) do
      begin
        Opt := FOptControls[I][J];
        if (Opt is TCheckBox) and TCheckBox(Opt).Checked then
          SL.Add(TCheckBox(Opt).Caption);
      end;
      // Custom free-text answer is appended to the checked options
      if CustomText <> '' then
        SL.Add(CustomText);
    end
    else
    begin
      if CustomText <> '' then
        // A typed answer replaces any option selection
        SL.Add(CustomText)
      else
        for J := 0 to High(FOptControls[I]) do
        begin
          Opt := FOptControls[I][J];
          if (Opt is TRadioButton) and TRadioButton(Opt).Checked then
            SL.Add(TRadioButton(Opt).Caption);
        end;
    end;
    FAnswers[I] := SL;
  end;
end;

procedure TDelphiCodeQuestionForm.BtnOkClick(Sender: TObject);
begin
  CollectAnswers;
  ModalResult := mrOk;
end;

procedure TDelphiCodeQuestionForm.BtnCancelClick(Sender: TObject);
begin
  ModalResult := mrCancel;
end;

{$ENDIF}

end.
