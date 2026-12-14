{******************************************************************************}
{                       Delphi Code                                          }
{******************************************************************************}

unit CnDelphiCodeAboutFrm;

{$I DelphiCode.inc}

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, Dialogs,
  StdCtrls, ExtCtrls, ShellAPI,
  CnWizConsts;

procedure ShowDelphiCodeAboutForm;

implementation

type
  TDelphiCodeWebLink = class
    procedure Click(Sender: TObject);
  end;

procedure TDelphiCodeWebLink.Click(Sender: TObject);
begin
  ShellExecute(0, 'open', PChar('http://www.flashavconverter.com'), nil, nil, SW_SHOWNORMAL);
end;

procedure ShowDelphiCodeAboutForm;
var
  Frm: TForm;
  Img: TImage;
  LblTitle, LblVersion, LblDesc, LblWeb: TLabel;
  WebLink: TDelphiCodeWebLink;
begin
  Frm := TForm.Create(nil);
  WebLink := TDelphiCodeWebLink.Create;
  try
    Frm.Caption := 'About Delphi Code';
    Frm.Position := poScreenCenter;
    Frm.BorderStyle := bsDialog;
    Frm.ClientWidth := 420;
    Frm.ClientHeight := 300;

    try
      Frm.Icon.LoadFromResourceName(HInstance, 'delphicode');
    except
    end;

    Img := TImage.Create(Frm);
    Img.Parent := Frm;
    Img.Left := 16;
    Img.Top := 16;
    Img.Width := 64;
    Img.Height := 64;
    Img.Stretch := True;
    try
      Img.Picture.Icon.LoadFromResourceName(HInstance, 'delphicode');
    except
    end;

    LblTitle := TLabel.Create(Frm);
    LblTitle.Parent := Frm;
    LblTitle.Left := 96;
    LblTitle.Top := 20;
    LblTitle.Font.Size := 14;
    LblTitle.Font.Style := [fsBold];
    LblTitle.Caption := 'Delphi Code';

    LblVersion := TLabel.Create(Frm);
    LblVersion.Parent := Frm;
    LblVersion.Left := 96;
    LblVersion.Top := 48;
    LblVersion.Caption := 'Version ' + SCnWizardMajorVersion + '.' + SCnWizardMinorVersion;

    LblDesc := TLabel.Create(Frm);
    LblDesc.Parent := Frm;
    LblDesc.Left := 96;
    LblDesc.Top := 76;
    LblDesc.Width := 300;
    LblDesc.AutoSize := False;
    LblDesc.Caption := 'An AI assistant for the Delphi IDE.';
    LblDesc.WordWrap := True;

    LblWeb := TLabel.Create(Frm);
    LblWeb.Parent := Frm;
    LblWeb.Left := 96;
    LblWeb.Top := 100;
    LblWeb.Font.Color := clBlue;
    LblWeb.Cursor := crHandPoint;
    LblWeb.Caption := 'http://www.flashavconverter.com';
    LblWeb.OnClick := WebLink.Click;

    // Open-source build: no registration or trial status is displayed. The
    // website link above is kept as the project's contact point.

    with TButton.Create(Frm) do
    begin
      Parent := Frm;
      Caption := 'OK';
      Left := 310;
      Top := 250;
      ModalResult := mrOk;
      Default := True;
    end;

    Frm.ShowModal;
  finally
    WebLink.Free;
    Frm.Free;
  end;
end;

end.
