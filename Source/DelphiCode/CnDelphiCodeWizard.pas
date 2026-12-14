{******************************************************************************}
{                       CnPack For Delphi/C++Builder                           }
{                     中国自己的开源开发工具包                                 }
{                   (C)Copyright 2001-2026 CnPack 开发组                       }
{                   ------------------------------------                       }
{                                                                              }
{           本文件以开源方式发布，并遵循 CnPack 的发布协议。                   }
{           如需了解细节，请到我们的网站阅读 CnPack 发布协议。                 }
{                                                                              }
{           这是一个自由软件，您可以自由地使用，但没有没有任何担保，甚至        }
{           没有适销性或针对特定目的的担保。详细信息请参见 CnPack 发布协议。   }
{                                                                              }
{           您应该已经和开发组一起收到一个 CnPack 发布协议的副本。              }
{           如果没有，请访问我们的网站：                                        }
{                                                                              }
{           网站地址：https://www.cnpack.org                                    }
{           开发组邮箱：master@cnpack.org                                       }
{                                                                              }
{******************************************************************************}

unit CnDelphiCodeWizard;

{$I DelphiCode.inc}

{$IFDEF CNWIZARDS_CNDELPHICODEWIZARD}

interface

uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, Dialogs,
  IniFiles, Menus, StdCtrls,
  {$IFDEF DELPHI_OTA} ToolsAPI, {$ENDIF}
  CnWizClasses, CnWizUtils, CnWizConsts,
  CnDelphiCodeMCPHttp;

type
  TCnDelphiCodeWizard = class(TCnSubMenuWizard)
  private
    FIdShowPanel: Integer;
    FIdConfig: Integer;
    FMCPServer: TCnMCPHttpServer;
    FConfigCombo: TComboBox;
    FConfigLblDetected: TLabel;
    FConfigRegBtn: TButton;
    procedure ConfigComboChange(Sender: TObject);
    procedure ConfigRegisterClick(Sender: TObject);
  protected
    function GetHasConfig: Boolean; override;
    procedure SubActionExecute(Index: Integer); override;
    procedure SubActionUpdate(Index: Integer); override;
    procedure SetActive(Value: Boolean); override;
  public
    constructor Create; override;
    destructor Destroy; override;

    procedure AcquireSubActions; override;
    class procedure GetWizardInfo(var Name, Author, Email, Comment: string); override;
    function GetCaption: string; override;
    function GetHint: string; override;
    procedure Config; override;
    procedure LoadSettings(Ini: TCustomIniFile); override;
    procedure SaveSettings(Ini: TCustomIniFile); override;
  end;

implementation

uses
  CnWizIdeDock, CnDelphiCodeChatFrm, CnDelphiCodeAI,
  CnDelphiCodeMCPLogger, CnDelphiCodeCLI, CnDelphiCodeCLIConfig;

const
  csDelphiCodeForm = 'CnDelphiCodeChatForm';

{ TCnDelphiCodeWizard }

constructor TCnDelphiCodeWizard.Create;
var
  Token: string;
  TokenFile: string;
  SL: TStringList;
  G: TGUID;
begin
  inherited;
  // Open-source build: no trial timer is recorded, all features are enabled.
{$IFDEF DELPHI_OTA}
  IdeDockManager.RegisterDockableForm(TCnDelphiCodeChatForm, CnDelphiCodeChatForm,
    csDelphiCodeForm);
{$ENDIF}
  // Generate/read the MCP access token. The HTTP server binds to 127.0.0.1 but
  // still requires this token so that arbitrary local processes or web pages
  // cannot drive the IDE. The token is written to
  // %LOCALAPPDATA%\DelphiCode\mcp-token.txt and the CLI proxy (Node script)
  // reads it and sends it with every request.
  Token := '';
  TokenFile := IncludeTrailingPathDelimiter(
    GetEnvironmentVariable('LOCALAPPDATA')) + 'DelphiCode\mcp-token.txt';
  try
    if FileExists(TokenFile) then
    begin
      SL := TStringList.Create;
      try
        SL.LoadFromFile(TokenFile);
        Token := Trim(SL.Text);
      finally
        SL.Free;
      end;
    end;
    if Token = '' then
    begin
      // Generate a sufficiently random token from a GUID
      CreateGUID(G);
      Token := GUIDToString(G);
      Token := StringReplace(Token, '{', '', [rfReplaceAll]);
      Token := StringReplace(Token, '}', '', [rfReplaceAll]);
      Token := StringReplace(Token, '-', '', [rfReplaceAll]);
      ForceDirectories(ExtractFilePath(TokenFile));
      SL := TStringList.Create;
      try
        SL.Text := Token;
        SL.SaveToFile(TokenFile);
      finally
        SL.Free;
      end;
    end;
  except
    // Degrade to no-token (loopback-only protection) if the file cannot be used
    Token := '';
  end;

  FMCPServer := TCnMCPHttpServer.Create(SCnDelphiCodeMCPPort, Token);
  FMCPServer.Start;
  CnMCPLogger.Log('MCP Server started on port %d', [SCnDelphiCodeMCPPort]);
end;

destructor TCnDelphiCodeWizard.Destroy;
begin
  CnMCPLogger.Log('Stopping MCP Server...');
  if FMCPServer <> nil then
  begin
    FMCPServer.Stop;
    // The MCP server thread may be blocked in TThread.Synchronize waiting for
    // the main thread to process its queue. If the main thread (currently inside
    // this destructor) never pumps messages, the Synchronize callback never runs
    // and WaitFor deadlocks against the main thread, hanging the IDE at exit.
    // Pump the message queue while waiting for the server thread to finish.
    while not FMCPServer.Finished do
    begin
      if WaitForSingleObject(FMCPServer.Handle, 50) = WAIT_OBJECT_0 then Break;
      Application.ProcessMessages;
    end;
    FreeAndNil(FMCPServer);
  end;
{$IFDEF DELPHI_OTA}
  IdeDockManager.UnRegisterDockableForm(CnDelphiCodeChatForm, csDelphiCodeForm);
{$ENDIF}
  FreeAndNil(CnDelphiCodeChatForm);
  FreeAndNil(GlobalDelphiCodeAI);
  inherited;
end;

procedure TCnDelphiCodeWizard.SetActive(Value: Boolean);
var
  Old: Boolean;
begin
  Old := Active;
  inherited;
  if Old <> Active then
  begin
{$IFDEF DELPHI_OTA}
    if Active then
    begin
      // Re-register when the wizard is re-activated (e.g. after the IDE reloads
      // the expert) so the IDE desktop layout can still find and restore the
      // docked form. Mirrors the pattern used by AI Coder.
      IdeDockManager.RegisterDockableForm(TCnDelphiCodeChatForm, CnDelphiCodeChatForm,
        csDelphiCodeForm);
    end
    else
    begin
      IdeDockManager.UnRegisterDockableForm(CnDelphiCodeChatForm, csDelphiCodeForm);
      FreeAndNil(CnDelphiCodeChatForm);
    end;
{$ENDIF}
  end;
end;

procedure TCnDelphiCodeWizard.AcquireSubActions;
begin
  FIdShowPanel := RegisterASubAction(SCnDelphiCodeWizardShowPanel,
    SCnDelphiCodeWizardShowPanelCaption, 0,
    SCnDelphiCodeWizardShowPanelHint, SCnDelphiCodeWizardShowPanel);

  AddSepMenu;

  FIdConfig := RegisterASubAction(SCnDelphiCodeWizardConfig,
    SCnDelphiCodeWizardConfigCaption, 0,
    SCnDelphiCodeWizardConfigHint, SCnDelphiCodeWizardConfigCaption);
end;

function TCnDelphiCodeWizard.GetCaption: string;
begin
  Result := SCnDelphiCodeWizardMenuCaption;
end;

function TCnDelphiCodeWizard.GetHasConfig: Boolean;
begin
  Result := True;
end;

function TCnDelphiCodeWizard.GetHint: string;
begin
  Result := SCnDelphiCodeWizardMenuHint;
end;

class procedure TCnDelphiCodeWizard.GetWizardInfo(var Name, Author, Email, Comment: string);
begin
  Name := SCnDelphiCodeWizardName;
//  Author := SCnPack_Zjy;
//  Email := SCnPack_ZjyEmail;
  Comment := SCnDelphiCodeWizardComment;
end;

procedure TCnDelphiCodeWizard.LoadSettings(Ini: TCustomIniFile);
begin
  DelphiCodeAI.LoadSettings(Ini);
  CnCLIConfig.LoadSettings(Ini);
end;

procedure TCnDelphiCodeWizard.SaveSettings(Ini: TCustomIniFile);
begin
  DelphiCodeAI.SaveSettings(Ini);
  CnCLIConfig.SaveSettings(Ini);
end;

procedure TCnDelphiCodeWizard.Config;
var
  Frm: TForm;
  LblCLI: TLabel;
  Combo: TComboBox;
  LblDetected: TLabel;
  OKBtn, CancelBtn, RegBtn: TButton;
begin
  Frm := TForm.Create(nil);
  try
    Frm.Caption := SCnDelphiCodeWizardConfigCaption;
    Frm.Position := poScreenCenter;
    Frm.BorderStyle := bsDialog;
    Frm.ClientWidth := 560;
    Frm.ClientHeight := 175;

    LblCLI := TLabel.Create(Frm);
    LblCLI.Parent := Frm;
    LblCLI.Left := 16;
    LblCLI.Top := 20;
    LblCLI.Caption := 'CLI Backend:';

    Combo := TComboBox.Create(Frm);
    Combo.Parent := Frm;
    Combo.Left := 100;
    Combo.Top := 17;
    Combo.Width := 200;
    Combo.Style := csDropDownList;
    Combo.Items.Add('OpenCode');
    Combo.Items.Add('Claude Code');
    Combo.Items.Add('Codex CLI');
    case CnCLIConfig.SelectedBackend of
      cbOpenCode: Combo.ItemIndex := 0;
      cbClaude: Combo.ItemIndex := 1;
      cbCodex: Combo.ItemIndex := 2;
    end;

    LblDetected := TLabel.Create(Frm);
    LblDetected.Parent := Frm;
    LblDetected.Left := 16;
    LblDetected.Top := 55;
    LblDetected.Width := 528;
    LblDetected.AutoSize := False;

    FConfigCombo := Combo;
    FConfigLblDetected := LblDetected;
    Combo.OnChange := ConfigComboChange;

    RegBtn := TButton.Create(Frm);
    RegBtn.Parent := Frm;
    RegBtn.Caption := 'Register MCP Server';
    // Right next to the backend combo.
    RegBtn.Left := Combo.Left + Combo.Width + 8;
    RegBtn.Top := 17;
    RegBtn.Width := 160;
    RegBtn.OnClick := ConfigRegisterClick;
    FConfigRegBtn := RegBtn;

    ConfigComboChange(nil);

    OKBtn := TButton.Create(Frm);
    OKBtn.Parent := Frm;
    OKBtn.Caption := 'OK';
    OKBtn.Left := 360;
    OKBtn.Top := 140;
    OKBtn.ModalResult := mrOk;
    OKBtn.Default := True;

    CancelBtn := TButton.Create(Frm);
    CancelBtn.Parent := Frm;
    CancelBtn.Caption := 'Cancel';
    CancelBtn.Left := 450;
    CancelBtn.Top := 140;
    CancelBtn.ModalResult := mrCancel;
    CancelBtn.Cancel := True;

    if Frm.ShowModal = mrOk then
    begin
      case Combo.ItemIndex of
        0: CnCLIConfig.SelectedBackend := cbOpenCode;
        1: CnCLIConfig.SelectedBackend := cbClaude;
        2: CnCLIConfig.SelectedBackend := cbCodex;
      end;
      // Apply the new backend to the chat form immediately if it is open
      if CnDelphiCodeChatForm <> nil then
        CnDelphiCodeChatForm.ApplyConfig;
    end;
    FConfigCombo := nil;
    FConfigLblDetected := nil;
    FConfigRegBtn := nil;
  finally
    Frm.Free;
  end;
end;

procedure TCnDelphiCodeWizard.ConfigComboChange(Sender: TObject);
var
  Det: TCnCLIInfo;
begin
  if (FConfigCombo = nil) or (FConfigLblDetected = nil) then Exit;
  case FConfigCombo.ItemIndex of
    0: CnCLIConfig.SelectedBackend := cbOpenCode;
    1: CnCLIConfig.SelectedBackend := cbClaude;
    2: CnCLIConfig.SelectedBackend := cbCodex;
  end;
  Det := CnCLIConfig.GetCLIInfo(CnCLIConfig.SelectedBackend);
  if Det.Available then
    FConfigLblDetected.Caption := 'Detected: ' + Det.ExePath
  else
    FConfigLblDetected.Caption := 'Detected: ' + Det.DisplayName +
      ' not found on this system.';
  // Register is only possible when the CLI is actually installed.
  if FConfigRegBtn <> nil then
    FConfigRegBtn.Enabled := Det.Available;
end;

procedure TCnDelphiCodeWizard.ConfigRegisterClick(Sender: TObject);
begin
  if CnCLIConfig.RegisterMCPWithCurrentCLI then
    ShowMessage('MCP server registered successfully.')
  else
    ShowMessage('Failed to register MCP server.');
end;

procedure TCnDelphiCodeWizard.SubActionExecute(Index: Integer);
begin
  if not Active then Exit;

  if Index = FIdShowPanel then
  begin
    if CnDelphiCodeChatForm = nil then
      CnDelphiCodeChatForm := TCnDelphiCodeChatForm.Create(nil);
    // Follow the same path as other CnPack dockable forms (e.g. AI Coder):
    // VisibleWithParent shows the form and its dock parent, and lets the IDE
    // desktop layout restore the previous dock position.
    CnDelphiCodeChatForm.VisibleWithParent := True;
    CnDelphiCodeChatForm.BringToFront;
  end
  else if Index = FIdConfig then
    Config;
end;

procedure TCnDelphiCodeWizard.SubActionUpdate(Index: Integer);
begin
  if (Index = FIdConfig) or (Index = FIdShowPanel) then
    SubActions[Index].Enabled := Active;
end;

initialization
  RegisterCnWizard(TCnDelphiCodeWizard);

{$ENDIF CNWIZARDS_CNDELPHICODEWIZARD}

end.
