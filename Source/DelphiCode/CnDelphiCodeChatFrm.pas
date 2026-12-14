{******************************************************************************}
{                       CnPack For Delphi/C++Builder                           }
{                     中国自己的开放源码第三方开发工具包                        }
{                   (C)Copyright 2001-2026 CnPack 开发组                       }
{                   ------------------------------------                       }
{           本软件是开源的自由软件，您可以遵照 CnPack 的发布协议来修改        }
{        和重新发布这一程序。                                                  }
{******************************************************************************}

unit CnDelphiCodeChatFrm;

{$I DelphiCode.inc}

{$IFDEF CNWIZARDS_CNDELPHICODEWIZARD}

interface

uses
  Windows, Winapi.ActiveX, SysUtils, Classes, Graphics, Controls, Forms, Dialogs,
  Messages, ExtCtrls, StdCtrls, ComCtrls, Buttons, Menus, AppEvnts, ToolsAPI,
  Clipbrd, Vcl.Imaging.pngimage, System.JSON, StrUtils,
  Winapi.CommCtrl,
  uWVBrowser, uWVWinControl, uWVWindowParent, uWVTypes, uWVConstants,
  uWVLibFunctions, uWVLoader, uWVBrowserBase, uWVTypeLibrary,
    CnWizIdeDock, CnWizUtils, CnWizConsts, CnWizNotifier,
  CnDelphiCodeCLIConfig, CnDelphiCodeCLI, CnDelphiCodeMCPLogger;

type
  // Handles clicks on the custom "Clear Chat" context menu item. WebView4Delphi
  // does not subscribe to ICoreWebView2ContextMenuItem.CustomItemSelected, so a
  // plain OnCustomItemSelected event would never fire; we must register this
  // handler on the menu item ourselves.
  TCnCustomItemSelectedHandler = class(TInterfacedObject,
    ICoreWebView2CustomItemSelectedEventHandler)
  private
    FOnSelect: TProc;
  public
    constructor Create(const AOnSelect: TProc);
    function Invoke(const sender: ICoreWebView2ContextMenuItem;
      const args: IUnknown): HResult; stdcall;
  end;

  TCnDelphiCodeChatForm = class(TCnIdeDockForm)
  private
    FWVBrowser: TWVBrowser;
    FWVWindowParent: TWVWindowParent;
    FBrowserTimer: TTimer;
    // Set once a WebView2 init failure has been surfaced to the user, so the
    // retry loop / multiple COM error callbacks do not spam the message box.
    FWebViewInitFailed: Boolean;
    // Count of FBrowserTimer ticks while the WebView2 loader stays uninitialised;
    // bounds the silent retry loop so a missing runtime reports a visible error.
    FWebViewRetryCount: Integer;
    FComboCLI: TComboBox;
  FComboModel: TComboBox;
  FModels: TStringList;
  FModelsLoaded: Boolean;
  // Last selected raw model entry per backend ("provider=modelID=name"). Kept
  // in the form so switching backend and back re-selects each backend's last
  // choice even though CnCLIConfig.ModelProvider/ModelID are global and get
  // overwritten by whichever backend was selected last.
  FLastModelByBackend: array[TCnCLIBackend] of string;
  FSending: Boolean;
  FWasCancelled: Boolean;
    FBtnRegister: TButton;
    FBtnSend: TButton;
    FMemoInput: TMemo;
    FPopupMenu: TPopupMenu;
    FPopupPaste: TMenuItem;
    FPopupCut: TMenuItem;
    FPopupCopy: TMenuItem;
    FPopupSelectAll: TMenuItem;
    FPanelToolbar: TPanel;
    FPanelInput: TPanel;
    FAttachPanel: TPanel;
    FAttachmentList: TList;
    FViewForm: TForm;
    FViewImage: TImage;
    FOrchestrator: TCnCLIOrchestrator;
    FTimerCheckProject: TTimer;
    FLastProjectPath: string;
    FProjectNotifierAdded: Boolean;
    FListBoxFiles: TListBox;
    FAtPopupActive: Boolean;
    FTextBuffer: string;
    FLastReasoning: string;
    FSuccessBuffer: Boolean;
    FMenuClearCommandId: Integer;
    FMenuHandler: ICoreWebView2CustomItemSelectedEventHandler;
    FMenuToken: EventRegistrationToken;
    FChatHTML: string;
    FBrowserReady: Boolean;
    FWelcomeShown: Boolean;
    FDockTimer: TTimer;
    FChatReady: Boolean;
    FTimerChatReady: TTimer;
    FHistoryFile: string;
    FAppEvents: TApplicationEvents;
    procedure DoAppendMessage(const AText: string; AIsDelta, AIsReasoning: Boolean;
      const AReasoningId: string = '');
    procedure DoEnableSend;
    procedure UpdateBackendUI;
    procedure ShowMCPRegisterPrompt(const ADisplayName: string);
    procedure InitializeChatPage;
    procedure SaveHistoryMessage(const Role, Content: string; const ImagesJson: string = '');
    procedure ReloadChatHistory;
    procedure LoadHistoryLines(ALines: TStringList);
    procedure OnTimerCheckProject(Sender: TObject);
    procedure OnFileNotify(NotifyCode: TOTAFileNotification; const FileName: string);
    procedure OnBrowserTimer(Sender: TObject);
    procedure OnChatReadyTimer(Sender: TObject);
    procedure OnDockTimer(Sender: TObject);
    procedure OnAppMessage(var Msg: TMsg; var Handled: Boolean);
    procedure OnMemoKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure OnMemoKeyPress(Sender: TObject; var Key: Char);
    procedure OnListBoxDblClick(Sender: TObject);
    procedure OnImgClick(Sender: TObject);
    procedure OnRemoveClick(Sender: TObject);
    procedure OnContextMenuRequested(Sender: TObject;
      const aWebView: ICoreWebView2; const aArgs: ICoreWebView2ContextMenuRequestedEventArgs);
    procedure OnCustomItemSelected(Sender: TObject;
      const aMenuItem: ICoreWebView2ContextMenuItem);
    procedure SetupUI;
    procedure BtnSendClick(Sender: TObject);
    procedure BtnRegisterClick(Sender: TObject);
    procedure ComboCLIChange(Sender: TObject);
    procedure ComboModelChange(Sender: TObject);
    procedure ComboModelKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ParseModelEntry(const Entry: string; out Prov, Mid: string);
    function FindModelEntry(const DisplayText: string): string;
    procedure LoadModels;
    procedure RestoreSelectedModel;
    procedure SeedLastModelMemory;
    function FormatModelDisplay(const Entry: string): string;
    function MatchesModelEntry(const Entry, Prov, Mid: string): Boolean;
    procedure OnPromptProgress(const Text: string; IsDelta, IsReasoning: Boolean;
      const ReasoningId: string = '');
    procedure OnPromptComplete(const Response: string; Success: Boolean);
    procedure AppendMessage(const Role, Content: string; IsDelta: Boolean = False;
      SaveToHistory: Boolean = True; const ImagesJson: string = '';
      const ExtraClass: string = ''; const StreamId: string = '');
    procedure AppendThinking(const Text: string; IsDelta: Boolean;
      const ReasoningId: string = '');
    procedure AppendTodos(const TodosJson: string);
    procedure AppendToolUse(const ToolDesc: string);
    procedure SetChatStatus(const AText: string; const ACls: string = '');
    procedure LoadChatHTML;
    function EscapeHTML(const S: string): string;
    function ClipboardHasImage: Boolean;
    function ReadClipboardPng(const PngFormat: UINT): Boolean;
    procedure PasteImage;
    procedure OnMemoPopup(Sender: TObject);
    procedure PopupPasteClick(Sender: TObject);
    procedure PopupCutClick(Sender: TObject);
    procedure PopupCopyClick(Sender: TObject);
    procedure PopupSelectAllClick(Sender: TObject);
    procedure AddAttachment(ABitmap: TBitmap; const ABase64, AMimeType: string);
    procedure RemoveAttachment(Index: Integer);
    procedure ShowAttachment(Index: Integer);
    procedure UpdateAttachPanel;
    procedure WVBrowserAfterCreated(Sender: TObject);
    procedure WVBrowserNavigationCompleted(Sender: TObject;
      const aWebView: ICoreWebView2;
      const aArgs: ICoreWebView2NavigationCompletedEventArgs);
    procedure WVBrowserInitializationError(Sender: TObject; aErrorCode: HRESULT;
      const aErrorMessage: wvstring);
    procedure ShowWebViewInitError(const aErrorMessage: string);
    procedure WVBLoaderInitializationError(Sender: TObject);
  protected
    procedure DoCreate; override;
    procedure DoDestroy; override;
    procedure DoShow; override;
    procedure DestroyWnd; override;
    procedure DoLanguageChanged(Sender: TObject); override;
    procedure WMMove(var aMessage: TWMMove); message WM_MOVE;
    procedure WMMoving(var aMessage: TMessage); message WM_MOVING;
    procedure WMSize(var aMessage: TWMSize); message WM_SIZE;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure ClearChat;
    procedure ApplyConfig;
  end;

var
  CnDelphiCodeChatForm: TCnDelphiCodeChatForm = nil;

implementation

uses
  CnWizMultiLang, CnDelphiCodeMCPTypes;

type
  // Helper to access protected TWVBrowserBase methods for clean browser reset
  TWVBrowserHelper = class(TWVBrowser);

{ TCnCustomItemSelectedHandler }

constructor TCnCustomItemSelectedHandler.Create(const AOnSelect: TProc);
begin
  inherited Create;
  FOnSelect := AOnSelect;
end;

function TCnCustomItemSelectedHandler.Invoke(const sender: ICoreWebView2ContextMenuItem;
  const args: IUnknown): HResult;
begin
  Result := S_OK;
  if Assigned(FOnSelect) then
    FOnSelect;
end;

{ TCnDelphiCodeChatForm }

constructor TCnDelphiCodeChatForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  // This form has no DFM (all controls are created in code), so its Name would
  // normally be empty. The IDE desktop layout system keys every dockable form's
  // saved window state off DeskSection (set to Name by the base class), so a
  // blank name means the IDE cannot remember the dock position across
  // restarts. Give it a stable name matching the one used by
  // RegisterDockableForm (csDelphiCodeForm) so the dock state persists.
  Name := 'CnDelphiCodeChatForm';
  DeskSection := 'CnDelphiCodeChatForm';
  CnMCPLogger.Log('ChatForm.Create: start');
  FAttachmentList := TList.Create;
  FOrchestrator := TCnCLIOrchestrator.Create;
  FBrowserReady := False;
  FWelcomeShown := False;
  FChatReady := False;
  FHistoryFile := IncludeTrailingPathDelimiter(
    GetEnvironmentVariable('LOCALAPPDATA')) + 'DelphiCode\chat_history.txt';
  FAppEvents := TApplicationEvents.Create(Self);
  FAppEvents.OnMessage := OnAppMessage;
  FModels := TStringList.Create;
  FModelsLoaded := False;
  SetupUI;
  // Apply the persisted CLI backend selection (combobox + orchestrator)
  ApplyConfig;
  CnMCPLogger.Log('ChatForm.Create: SetupUI done');
end;

destructor TCnDelphiCodeChatForm.Destroy;
var
  I: Integer;
begin
  for I := 0 to FAttachmentList.Count - 1 do
    TCnImageAttachment(FAttachmentList[I]).Free;
  FAttachmentList.Free;
  FModels.Free;
  FMenuHandler := nil;
  FreeAndNil(FOrchestrator);
  inherited;
end;

procedure TCnDelphiCodeChatForm.DoCreate;
begin
  inherited;
  // Load the Delphi Code icon from the DLL resource.
  try
    Icon.LoadFromResourceName(HInstance, 'delphicode');
  except
  end;
  // Watch for ofnActiveProjectChanged so long-lived backends (opencode/codex)
  // are reset when the user switches projects.
  CnWizNotifierServices.AddFileNotifier(OnFileNotify);
  FProjectNotifierAdded := True;
end;

procedure TCnDelphiCodeChatForm.DoDestroy;
begin
  CnMCPLogger.Log('ChatForm.DoDestroy');
  if FProjectNotifierAdded then
  begin
    CnWizNotifierServices.RemoveFileNotifier(OnFileNotify);
    FProjectNotifierAdded := False;
  end;
  // Release the loader error hook; the shared loader outlives the form and would
  // otherwise call a destroyed method on a later failure.
  if GlobalWebView2Loader <> nil then
    GlobalWebView2Loader.OnInitializationError := nil;
  FBrowserReady := False;
  FChatReady := False;
  inherited;
end;

procedure TCnDelphiCodeChatForm.DoShow;
var
  CurInfo: TCnCLIInfo;
begin
  inherited;
  CnMCPLogger.Log('ChatForm.DoShow: ready=%s', [BoolToStr(FBrowserReady, True)]);
  // The open-source build has no licensing gate: every feature is available to
  // everyone, so there is no trial banner or registration prompt here.
  // Populate the model dropdown the first time the panel is shown. Loading may
  // start the opencode server, so avoid doing it in the constructor.
  if not FModelsLoaded then
  begin
    FModelsLoaded := True;
    try
      LoadModels;
      CnMCPLogger.Log('DoShow: loaded %d models', [FComboModel.Items.Count]);
    except
      on E: Exception do
        CnMCPLogger.Log('DoShow: LoadModels failed: %s', [E.Message]);
    end;
  end;

  // Refresh backend availability/MCP state and, whenever the selected backend's
  // MCP server is not registered, tell the user (re-checked on every show so a
  // later registration/unregistration is reflected).
  UpdateBackendUI;
  if not CnCLIConfig.IsMCPRegistered(CnCLIConfig.SelectedBackend) then
  begin
    CurInfo := CnCLIConfig.GetCLIInfo(CnCLIConfig.SelectedBackend);
    ShowMCPRegisterPrompt(CurInfo.DisplayName);
  end;
  if (FWVWindowParent <> nil) then
  begin
    FWVWindowParent.UpdateSize;
    if (FWVBrowser <> nil) then
      FWVBrowser.NotifyParentWindowPositionChanged;
  end;
end;

procedure TCnDelphiCodeChatForm.DestroyWnd;
begin
  CnMCPLogger.Log('ChatForm.DestroyWnd: ready=%s', [BoolToStr(FBrowserReady, True)]);
  // After window recreation (dock), we need to fully recreate the browser.
  // Start a timer to do this after CM_RECREATEWND settles.
  if FBrowserReady then
    FDockTimer.Enabled := True;
  inherited;
end;

procedure TCnDelphiCodeChatForm.DoLanguageChanged(Sender: TObject);
begin
  inherited;
end;

procedure TCnDelphiCodeChatForm.WVBrowserAfterCreated(Sender: TObject);
begin
  FWVWindowParent.UpdateSize;
  FWVWindowParent.SetFocus;
  FBrowserReady := True;
  CnMCPLogger.Log('WebView2 browser created successfully');
  if FChatHTML <> '' then
    FWVBrowser.NavigateToString(FChatHTML);
  // OnNavigationCompleted fires when the document has actually loaded; only then
  // is it safe to run ExecuteScript. The old 2s timer raced the navigation and
  // caused scripts (welcome message, history) to be silently dropped, leaving a
  // blank grey page.
end;

procedure TCnDelphiCodeChatForm.OnContextMenuRequested(Sender: TObject;
  const aWebView: ICoreWebView2;
  const aArgs: ICoreWebView2ContextMenuRequestedEventArgs);
var
  Items: ICoreWebView2ContextMenuItemCollection;
  MenuItem: ICoreWebView2ContextMenuItem;
  Env: ICoreWebView2Environment;
  Env9: ICoreWebView2Environment9;
  WebView2: ICoreWebView2_2;
  Hr: HRESULT;
  Count: SYSUINT;
begin
  // Append a "Clear Chat" item to the default context menu. The default items
  // are kept so the menu never ends up empty even if the custom item cannot be
  // created (e.g. older WebView2 runtime without ICoreWebView2Environment9).
  try
    FMenuClearCommandId := -1;
    if aArgs.Get_MenuItems(Items) <> S_OK then Exit;
    // Create a custom item (needs ICoreWebView2Environment9).
    Env9 := nil;
    if not Supports(aWebView, ICoreWebView2_2, WebView2) then Exit;
    if WebView2.Get_Environment(Env) <> S_OK then Exit;
    if not Supports(Env, ICoreWebView2Environment9, Env9) then Exit;
    Hr := Env9.CreateContextMenuItem(PWideChar('Clear Chat'), nil,
      COREWEBVIEW2_CONTEXT_MENU_ITEM_KIND_COMMAND, MenuItem);
    if Hr <> S_OK then Exit;
    if MenuItem = nil then Exit;
    MenuItem.Get_CommandId(FMenuClearCommandId);
    // Register a custom item selected handler directly on the menu item.
    // WebView4Delphi never calls ICoreWebView2ContextMenuItem.add_CustomItemSelected,
    // so without this the OnCustomItemSelected event can never fire.
    // The handler is kept as an INTERFACE reference: add_CustomItemSelected
    // holds it from the WebView2 side, and refcounting frees it once both the
    // menu item and this field release it. Never Free() it manually, or the
    // WebView2 runtime dereferences a destroyed object (AV) on menu close.
    FMenuHandler := TCnCustomItemSelectedHandler.Create(
      procedure begin ClearChat; end);
    Hr := MenuItem.add_CustomItemSelected(FMenuHandler, FMenuToken);
    if Hr <> S_OK then
      CnMCPLogger.Log('OnContextMenuRequested: add_CustomItemSelected failed %x', [Hr]);
    // Append a separator then the custom item.
    Items.Get_Count(Count);
    Items.InsertValueAtIndex(Integer(Count), MenuItem);
  except
    CnMCPLogger.Log('OnContextMenuRequested error: %s', [Exception(ExceptObject).Message]);
  end;
end;

procedure TCnDelphiCodeChatForm.OnCustomItemSelected(Sender: TObject;
  const aMenuItem: ICoreWebView2ContextMenuItem);
var
  CmdId: SYSINT;
begin
  if aMenuItem = nil then Exit;
  if aMenuItem.Get_CommandId(CmdId) <> S_OK then Exit;
  if CmdId = FMenuClearCommandId then
    ClearChat;
end;

procedure TCnDelphiCodeChatForm.OnChatReadyTimer(Sender: TObject);
begin
  // Fallback: if OnNavigationCompleted never fires (rare), still initialise.
  FTimerChatReady.Enabled := False;
  if not FChatReady then
    InitializeChatPage;
end;

procedure TCnDelphiCodeChatForm.WVBrowserNavigationCompleted(Sender: TObject;
  const aWebView: ICoreWebView2;
  const aArgs: ICoreWebView2NavigationCompletedEventArgs);
begin
  // The document is fully loaded now; ExecuteScript is safe.
  CnMCPLogger.Log('WebView2 navigation completed');
  if (FWVBrowser <> nil) and FBrowserReady and not FChatReady then
  begin
    FTimerChatReady.Enabled := False;
    InitializeChatPage;
  end;
end;

procedure TCnDelphiCodeChatForm.InitializeChatPage;
begin
  // The page has already been navigated by WVBrowserAfterCreated (or the dock
  // recreation path). Just mark it ready and populate the DOM. Navigating again
  // here would retrigger OnNavigationCompleted.
  FChatReady := True;
  CnMCPLogger.Log('Chat HTML ready');
  // Restore the persisted chat history into the page. This must run on every
  // load, because after a dock-triggered browser recreation the page is brand
  // new and all DOM messages are gone. The welcome line below is gated by
  // FWelcomeShown which stays true after the first show.
  ReloadChatHistory;
  if not FWelcomeShown then
  begin
    FWelcomeShown := True;
    AppendMessage('assistant', 'Chat ready. Type your message below and click Send.', False, False, '', 'welcome');
  end;
end;

procedure TCnDelphiCodeChatForm.OnDockTimer(Sender: TObject);
begin
  FDockTimer.Enabled := False;
  CnMCPLogger.Log('OnDockTimer: resetting and recreating browser after dock');
  FBrowserReady := False;
  FChatReady := False;
  // After a dock/un-dock the parent window was recreated, so the WebView2
  // browser must be fully recreated too (see f783a4dc0 "fix recreate browser
  // problems"). Destroy the old WebView and create a fresh one. Navigation and
  // history restore are handled by WVBrowserAfterCreated / OnChatReadyTimer.
  TWVBrowserHelper(FWVBrowser).DestroyWebView;
  TWVBrowserHelper(FWVBrowser).DestroyController;
  TWVBrowserHelper(FWVBrowser).DestroyEnvironment;
  if GlobalWebView2Loader.Initialized then
  begin
    FWVWindowParent.UpdateSize;
    FWVBrowser.CreateBrowser(FWVWindowParent.Handle);
  end
  else
    FBrowserTimer.Enabled := True;
end;

procedure TCnDelphiCodeChatForm.WVBrowserInitializationError(Sender: TObject;
  aErrorCode: HRESULT; const aErrorMessage: wvstring);
begin
  // WebView2 controller/browser creation failed. This fires on a WebView2 COM
  // callback thread. NOT every failure here means a missing runtime: when the
  // docked chat panel's host window is recreated (dock/un-dock), the in-flight
  // async controller creation aborts with 0x80004004 "The parent window was
  // destroyed before the controller creation was finished". The dock timer
  // (OnDockTimer) then recreates the browser and it succeeds a few seconds
  // later — observed repeatedly in the log (error then "browser created
  // successfully"). Popping the "install runtime" dialog on that transient race
  // is wrong and confusing. So only surface a visible error when the shared
  // loader is genuinely in the error state (missing/broken runtime): that is
  // the case where the environment cannot be created at all.
  CnMCPLogger.Log('WebView2 initialization error: %s', [aErrorMessage]);
  if (GlobalWebView2Loader <> nil) and (GlobalWebView2Loader.Status = wvlsError) then
    ShowWebViewInitError(GlobalWebView2Loader.ErrorMessage);
end;

procedure TCnDelphiCodeChatForm.ShowWebViewInitError(const aErrorMessage: string);
begin
  // Surface a WebView2 init failure to the user instead of silently leaving the
  // chat panel blank. The event fires on a COM callback thread, so marshal to the
  // main thread with TThread.Queue; the modal MessageBox then blocks the IDE
  // message loop until dismissed, which is fine here (the panel is unusable
  // anyway until the runtime is fixed). FWebViewInitFailed guards so the retry
  // timer and repeated COM error callbacks only show ONE dialog per panel open.
  TThread.Queue(nil, procedure
    begin
      if FWebViewInitFailed then Exit;
      FWebViewInitFailed := True;
      // Stop the silent 100ms retry loop: with no runtime installed it would
      // spin forever producing identical errors.
      FBrowserTimer.Enabled := False;
      // Keep the chat panel honest: the WebView cannot render, so send stays
      // disabled and the status bar explains why.
      FBtnSend.Enabled := False;
      FBtnSend.Caption := 'Send';
      MessageBox(0, PChar('Microsoft Edge WebView2 failed to initialize.' + #13#10#13#10 +
        'The DelphiCode chat panel needs the WebView2 Runtime (Evergreen).' + #13#10 +
        'Please install it from https://developer.microsoft.com/microsoft-edge/webview2/' + #13#10 +
        'and restart the IDE.' + #13#10#13#10 +
        'Details: ' + aErrorMessage),
        PChar('DelphiCode - WebView2 Error'), MB_OK or MB_ICONERROR);
    end);
end;

procedure TCnDelphiCodeChatForm.WVBLoaderInitializationError(Sender: TObject);
begin
  // The shared WebView2 loader failed to create its environment (e.g. runtime
  // missing entirely). Surface the same visible error as the per-browser path.
  if GlobalWebView2Loader = nil then Exit;
  ShowWebViewInitError(GlobalWebView2Loader.ErrorMessage);
end;

procedure TCnDelphiCodeChatForm.OnBrowserTimer(Sender: TObject);
begin
  if GlobalWebView2Loader.Initialized then
  begin
    FBrowserTimer.Enabled := False;
    FWebViewRetryCount := 0;
    FWVBrowser.CreateBrowser(FWVWindowParent.Handle);
  end
  else
  begin
    // The loader is still starting up (or failed). Bound the silent retry loop:
    // a missing/uninstallable WebView2 runtime would otherwise retry forever
    // with no visible feedback. After ~5s of failed loader init, surface the
    // error once — but only if the loader is genuinely in the error state
    // (wvlsError). A merely slow loader (still loading/importing the runtime)
    // must not pop a dialog; it usually finishes and CreateBrowser proceeds.
    Inc(FWebViewRetryCount);
    if (FWebViewRetryCount > 50) and not FWebViewInitFailed and
       (GlobalWebView2Loader <> nil) and (GlobalWebView2Loader.Status = wvlsError) then
    begin
      FBrowserTimer.Enabled := False;
      ShowWebViewInitError(GlobalWebView2Loader.ErrorMessage);
    end;
  end;
end;

procedure TCnDelphiCodeChatForm.SetupUI;
begin
  Caption := 'Delphi Code AI';
  Width := 700;
  Height := 500;
  Position := poScreenCenter;

  FPanelToolbar := TPanel.Create(Self);
  FPanelToolbar.Parent := Self;
  FPanelToolbar.Align := alTop;
  FPanelToolbar.Height := 32;
  FPanelToolbar.BevelOuter := bvNone;

  with TLabel.Create(Self) do
  begin
    Parent := FPanelToolbar;
    Left := 8;
    Top := 8;
    Caption := 'CLI:';
  end;

  FComboCLI := TComboBox.Create(Self);
  FComboCLI.Parent := FPanelToolbar;
  FComboCLI.Left := 36;
  FComboCLI.Top := 4;
  FComboCLI.Width := 120;
  FComboCLI.Style := csDropDownList;
  FComboCLI.Items.Add('OpenCode');
  FComboCLI.Items.Add('Claude Code');
  FComboCLI.Items.Add('Codex CLI');
  FComboCLI.ItemIndex := 0;
  FComboCLI.OnChange := ComboCLIChange;

  with TLabel.Create(Self) do
  begin
    Parent := FPanelToolbar;
    Left := 164;
    Top := 8;
    Caption := 'Model:';
  end;
  FComboModel := TComboBox.Create(Self);
  FComboModel.Parent := FPanelToolbar;
  FComboModel.Left := 208;
  FComboModel.Top := 4;
  FComboModel.Width := 360;
  FComboModel.Style := csDropDown;
  // Disable VCL's built-in autocomplete: it fills the edit box with the matched
  // item while typing, which corrupts the user's input (e.g. typing "mimo"
  // showed "omim"). We filter the dropdown manually in OnKeyUp instead.
  FComboModel.AutoComplete := False;
  FComboModel.OnChange := ComboModelChange;
  FComboModel.OnKeyUp := ComboModelKeyUp;

  FBtnRegister := TButton.Create(Self);
  FBtnRegister.Parent := FPanelToolbar;
  FBtnRegister.Left := 576;
  FBtnRegister.Top := 4;
  FBtnRegister.Caption := 'Register MCP';
  FBtnRegister.OnClick := BtnRegisterClick;

  FWVWindowParent := TWVWindowParent.Create(Self);
  FWVWindowParent.Parent := Self;
  FWVWindowParent.Align := alClient;

  FWVBrowser := TWVBrowser.Create(Self);
  FWVBrowser.OnAfterCreated := WVBrowserAfterCreated;
  FWVBrowser.OnInitializationError := WVBrowserInitializationError;
  FWVBrowser.OnNavigationCompleted := WVBrowserNavigationCompleted;
  FWVBrowser.OnContextMenuRequested := OnContextMenuRequested;
  FWVBrowser.OnCustomItemSelected := OnCustomItemSelected;
  FWVWindowParent.Browser := FWVBrowser;
  // The shared loader (GlobalWebView2Loader) creates the environment; if that
  // fails (e.g. no runtime installed) it has its own OnInitializationError that
  // the browser's event would never see. Hook it so a missing runtime is also
  // reported to the user instead of failing silently.
  if GlobalWebView2Loader <> nil then
    GlobalWebView2Loader.OnInitializationError := WVBLoaderInitializationError;

  LoadChatHTML;

  with TSplitter.Create(Self) do
  begin
    Parent := Self;
    Align := alBottom;
    Height := 4;
    ResizeStyle := rsUpdate;
  end;

  FPanelInput := TPanel.Create(Self);
  FPanelInput.Parent := Self;
  FPanelInput.Align := alBottom;
  FPanelInput.Height := 130;
  FPanelInput.BevelOuter := bvNone;

  FAttachPanel := TPanel.Create(Self);
  FAttachPanel.Parent := FPanelInput;
  FAttachPanel.Align := alBottom;
  FAttachPanel.Height := 48;
  FAttachPanel.BevelOuter := bvNone;
  FAttachPanel.Visible := False;

  FBtnSend := TButton.Create(Self);
  FBtnSend.Parent := FPanelInput;
  FBtnSend.Align := alRight;
  FBtnSend.Width := 75;
  FBtnSend.Caption := 'Send';
  FBtnSend.OnClick := BtnSendClick;

  FMemoInput := TMemo.Create(Self);
  FMemoInput.Parent := FPanelInput;
  FMemoInput.Align := alClient;
  FMemoInput.ScrollBars := ssVertical;
  FMemoInput.OnKeyDown := OnMemoKeyDown;
  FMemoInput.OnKeyPress := OnMemoKeyPress;

  // Custom right-click menu: the default memo menu disables Paste whenever the
  // clipboard holds an image (it only knows text formats). Ours also enables
  // Paste for images so screenshots can be pasted via the context menu too.
  FPopupMenu := TPopupMenu.Create(Self);
  FPopupMenu.OnPopup := OnMemoPopup;
  FPopupCut := TMenuItem.Create(FPopupMenu);
  FPopupCut.Caption := 'Cut';
  FPopupCut.OnClick := PopupCutClick;
  FPopupMenu.Items.Add(FPopupCut);
  FPopupCopy := TMenuItem.Create(FPopupMenu);
  FPopupCopy.Caption := 'Copy';
  FPopupCopy.OnClick := PopupCopyClick;
  FPopupMenu.Items.Add(FPopupCopy);
  FPopupPaste := TMenuItem.Create(FPopupMenu);
  FPopupPaste.Caption := 'Paste';
  FPopupPaste.OnClick := PopupPasteClick;
  FPopupMenu.Items.Add(FPopupPaste);
  FPopupSelectAll := TMenuItem.Create(FPopupMenu);
  FPopupSelectAll.Caption := 'Select All';
  FPopupSelectAll.OnClick := PopupSelectAllClick;
  FPopupMenu.Items.Add(FPopupSelectAll);
  FMemoInput.PopupMenu := FPopupMenu;

  FListBoxFiles := TListBox.Create(Self);
  FListBoxFiles.Parent := Self;
  FListBoxFiles.Visible := False;
  FListBoxFiles.Width := 200;
  FListBoxFiles.Height := 120;
  FListBoxFiles.OnDblClick := OnListBoxDblClick;

  FBtnSend.Enabled := False;
  FTimerCheckProject := TTimer.Create(Self);
  FTimerCheckProject.Interval := 1000;
  FTimerCheckProject.OnTimer := OnTimerCheckProject;
  FTimerCheckProject.Enabled := True;

  FBrowserTimer := TTimer.Create(Self);
  FBrowserTimer.Interval := 100;
  FBrowserTimer.OnTimer := OnBrowserTimer;
  if GlobalWebView2Loader.Initialized then
    FWVBrowser.CreateBrowser(FWVWindowParent.Handle)
  else
    FBrowserTimer.Enabled := True;

  FTimerChatReady := TTimer.Create(Self);
  FTimerChatReady.Interval := 2000;
  FTimerChatReady.OnTimer := OnChatReadyTimer;
  FTimerChatReady.Enabled := False;

  FDockTimer := TTimer.Create(Self);
  FDockTimer.Interval := 500;
  FDockTimer.OnTimer := OnDockTimer;
  FDockTimer.Enabled := False;

  DoLanguageChanged(nil);
end;

function TCnDelphiCodeChatForm.EscapeHTML(const S: string): string;
begin
  // NOTE: Delphi string literals do NOT use backslash escapes. In Pascal,
  // '\n' is the two characters backslash+n (what JS needs for a newline),
  // and '\\' is two backslashes. Do not "fix" these into '\\n' - that would
  // produce backslash+backslash+n which JS renders as a literal \n.
  Result := StringReplace(S, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '\"', [rfReplaceAll]);
  Result := StringReplace(Result, #10, '\n', [rfReplaceAll]);
  Result := StringReplace(Result, #13, '', [rfReplaceAll]);
  UpdateBackendUI;
end;

procedure TCnDelphiCodeChatForm.LoadChatHTML;
begin
  FChatHTML :=
    '<!DOCTYPE html>'#13#10 +
    '<html>'#13#10 +
    '<head>'#13#10 +
    '<meta charset="utf-8">'#13#10 +
    '<meta name="viewport" content="width=device-width,initial-scale=1.0">'#13#10 +
    '<style>'#13#10 +
     '*{margin:0;padding:0;box-sizing:border-box}'#13#10 +
    'body{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;'#13#10 +
    '  background:#ffffff;color:#333;height:100vh;display:flex;flex-direction:column}'#13#10 +
    '#messages{flex:1;overflow-y:auto;padding:12px;background:#ffffff;transform:translateZ(0)}'#13#10 +
    '.msg{margin-bottom:12px;animation:fadeIn .2s}'#13#10 +
    '.msg-user{text-align:right}'#13#10 +
    '.msg-user .bubble{background:#094771;color:#fff;display:inline-block;'#13#10 +
    '  padding:8px 14px;border-radius:12px 12px 4px 12px;max-width:80%;'#13#10 +
    '  text-align:left;white-space:pre-wrap;font-size:13px}'#13#10 +
    '.msg-assistant .bubble{background:#e8e8e8;color:#333;display:inline-block;'#13#10 +
    '  padding:8px 14px;border-radius:12px 12px 12px 4px;max-width:92%;'#13#10 +
    '  text-align:left;white-space:pre-wrap;font-size:13px;line-height:1.5}'#13#10 +
    // A bubble holding a diff should fill the available width (not shrink-wrap).
    '.msg-assistant .bubble:has(>.diff-view){display:block;width:auto;max-width:100%}'#13#10 +
    '.msg-welcome{text-align:center}'#13#10 +
    '.msg-welcome .bubble{background:#fff8e1;color:#8a6d1d;border:1px dashed #e0c46a;'#13#10 +
    '  display:inline-block;padding:6px 16px;border-radius:16px;max-width:90%;'#13#10 +
    '  text-align:center;font-size:12px;font-style:italic;line-height:1.5}'#13#10 +
    '.bubble p{margin:4px 0}'#13#10 +
    '.bubble code{background:#f0f0f0;padding:1px 4px;border-radius:3px;font-size:0.9em}'#13#10 +
    '.bubble pre{background:#f5f5f5;padding:10px;border-radius:6px;overflow-x:auto;'#13#10 +
    '  margin:6px 0;border:1px solid #ddd}'#13#10 +
    '.bubble pre code{background:transparent;padding:0;font-size:12px}'#13#10 +
    '.attach-img{display:block;max-width:220px;max-height:180px;margin-top:8px;'#13#10 +
    '  border-radius:6px;cursor:zoom-in;border:1px solid rgba(0,0,0,0.15)}'#13#10 +
    '.bubble table{border-collapse:collapse;margin:6px 0;width:100%}'#13#10 +
    '.bubble td,.bubble th{border:1px solid #ccc;padding:4px 8px;text-align:left}'#13#10 +
    '.bubble th{background:#f0f0f0}'#13#10 +
    '.thinking{border:1px solid #e0e0e0;background:#f7f7f7;border-radius:8px;'#13#10 +
    '  margin:4px 0 8px 16px;font-size:12px;overflow:hidden}'#13#10 +
    '.thinking-head{color:#888;font-style:italic;padding:4px 10px;cursor:pointer;'#13#10 +
    '  user-select:none;-webkit-user-select:none}'#13#10 +
    '.thinking-head:hover{background:#f0f0f0}'#13#10 +
    '.thinking-detail{color:#666;font-size:11px;padding:0 10px 6px 10px;'#13#10 +
    '  max-height:200px;overflow-y:auto;white-space:pre-wrap}'#13#10 +
    '.thinking.collapsed .thinking-detail{display:none}'#13#10 +
    // Todo list rendered for opencode's todowrite tool (todo.updated event).
    // A bubble carries a checkbox list: checked = completed, indeterminate dot =
    // in_progress, strikethrough for completed/cancelled. Uses the same
    // background as the thinking block so it reads as a status widget.
    '.todo-list{border:1px solid #e0e0e0;background:#fafafa;border-radius:8px;'#13#10 +
    '  margin:4px 0 8px 0;padding:8px 10px;font-size:12px}'#13#10 +
    '.todo-list .todo-head{color:#888;font-style:italic;margin-bottom:6px}'#13#10 +
    '.todo-item{display:flex;align-items:flex-start;gap:6px;padding:2px 0}'#13#10 +
    '.todo-item input[type=checkbox]{margin-top:2px}'#13#10 +
    '.todo-item .todo-check{width:13px;height:13px;border:1px solid #999;border-radius:3px;'#13#10 +
    '  flex:0 0 13px;margin-top:2px;position:relative;background:#fff}'#13#10 +
    '.todo-item .todo-check.done{background:#4caf50;border-color:#4caf50}'#13#10 +
    '.todo-item .todo-check.done::after{content:"";position:absolute;left:3px;top:1px;'#13#10 +
    '  width:4px;height:8px;border:solid #fff;border-width:0 2px 2px 0;transform:rotate(45deg)}'#13#10 +
    '.todo-item .todo-check.progress{background:#fff;border-color:#4caf50}'#13#10 +
    '.todo-item .todo-check.progress::after{content:"";position:absolute;left:4px;top:4px;'#13#10 +
    '  width:3px;height:3px;border-radius:50%;background:#4caf50}'#13#10 +
    '.todo-item .todo-text{flex:1;min-width:0;word-wrap:break-word}'#13#10 +
    '.todo-item .todo-text.done{text-decoration:line-through;color:#999}'#13#10 +
    // Tool-use chip rendered for opencode tool parts (read/write/edit/bash/...)
    // mirroring opencode's GenericTool: a compact row with the tool name, an
    // optional file/path title and a few key=value args. Completed tools are
    // muted; running tools get a pulsing dot.
    '.tool-use{display:flex;align-items:center;gap:8px;background:#f7f7f7;border:1px solid #e6e6e6;'#13#10 +
    '  border-radius:6px;margin:2px 0 2px 12px;padding:3px 10px;font-size:12px;color:#555}'#13#10 +
    '.tool-use .tu-name{font-weight:600;color:#333}'#13#10 +
    '.tool-use .tu-title{color:#888;max-width:40%;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}'#13#10 +
    '.tool-use .tu-args{color:#999;max-width:30%;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}'#13#10 +
    '.tool-use .tu-dot{width:7px;height:7px;border-radius:50%;background:#4caf50;flex:0 0 7px}'#13#10 +
    '.tool-use .tu-dot.running{background:#ff9800;animation:pulse 1s infinite}'#13#10 +
    '@keyframes pulse{0%,100%{opacity:1}50%{opacity:.3}}'#13#10 +
    '.status-bar{padding:2px 12px;background:#f0f0f0;font-size:11px;color:#666;'#13#10 +
    '  border-top:1px solid #ddd;display:flex;align-items:center;gap:6px}'#13#10 +
    // Live agent-status bar: a colored dot + text that reflects what the agent
    // is doing (Ready/Thinking/Running tool/...). Green = idle, orange pulsing =
    // busy, red = error.
    '.status-dot{width:8px;height:8px;border-radius:50%;background:#4caf50;flex:0 0 8px}'#13#10 +
    '.status-dot.busy{background:#ff9800;animation:pulse 1s infinite}'#13#10 +
    '.status-dot.error{background:#e53935}'#13#10 +
    '.status-text{flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}'#13#10 +
    '@keyframes fadeIn{from{opacity:0;transform:translateY(6px)}to{opacity:1;transform:translateY(0)}}'#13#10 +
    '</style>'#13#10 +
    // diff2html renders git diffs nicely. Served from CDN (models require an
    // internet connection anyway). highlight.js + the delphi language add
    // syntax colours to the diff code lines.
    '<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/diff2html/bundles/css/diff2html.min.css">'#13#10 +
    // Override diff2html defaults. Must load AFTER the d2h css so these win.
    '<style>'#13#10 +
    '.diff-view{white-space:normal;display:block;width:100%;overflow-x:auto;margin:4px 0}'#13#10 +
    '.diff-view .d2h-diff-table{width:100%;margin:0;border-collapse:collapse;table-layout:auto}'#13#10 +
    '.diff-view .d2h-code-side-line{white-space:nowrap;font-family:Consolas,Menlo,monospace;font-size:11px;line-height:14px!important;height:14px!important;padding:0!important}'#13#10 +
    '.diff-view .d2h-code-side-linenumber{white-space:nowrap;width:1%;min-width:28px;padding:0!important}'#13#10 +
    '.diff-view .d2h-file-wrapper{border:1px solid #ddd;border-radius:6px;overflow:hidden}'#13#10 +
    '.diff-view .d2h-code-wrapper{overflow-x:auto}'#13#10 +
    '.diff-view .d2h-diff-table td{border:none!important;padding:0!important}'#13#10 +
    '.diff-view .d2h-diff-tbody tr,.diff-view .d2h-diff-table td{font-size:11px;line-height:14px!important;height:14px!important}'#13#10 +
    // Prevent WebView2 scroll artifacts: the diff renders inside nested
    // horizontal scrollers (d2h) under the page's vertical scroller, and the
    // GPU compositor can leave stale "ghost" layers on the previous paint when
    // the page scrolls. Force the diff subtree into its own opaque, stable
    // composited layer (translateZ(0)) so scrolling repaints it cleanly.
    '.diff-view,.diff-view .d2h-file-wrapper,.diff-view .d2h-code-wrapper{transform:translateZ(0);-webkit-transform:translateZ(0)}'#13#10 +
    '.diff-view .d2h-file-wrapper{background:#ffffff}'#13#10 +
    // Markdown-rendered assistant content. White-space is normal so markdown
    // block elements stack naturally; inline spacing and lists come from the
    // generated <p>/<ul>/<li>/<pre> tags instead of pre-wrap.
    '.msg-assistant .bubble.md{white-space:normal;line-height:1.6}'#13#10 +
    '.md p{margin:4px 0}'#13#10 +
    '.md h1,.md h2,.md h3,.md h4,.md h5,.md h6{margin:8px 0 4px;font-weight:600;line-height:1.3}'#13#10 +
    '.md h1{font-size:1.4em}.md h2{font-size:1.3em}.md h3{font-size:1.15em}.md h4{font-size:1.05em}'#13#10 +
    '.md ul,.md ol{margin:4px 0;padding-left:24px}'#13#10 +
    '.md li{margin:2px 0}'#13#10 +
    '.md blockquote{border-left:3px solid #ccc;margin:6px 0;padding:2px 12px;color:#555;background:#fafafa}'#13#10 +
    '.md pre{background:#f5f5f5;padding:10px;border-radius:6px;overflow-x:auto;margin:6px 0;border:1px solid #ddd}'#13#10 +
    '.md pre code{background:transparent;padding:0;font-size:12px;font-family:Consolas,Menlo,monospace}'#13#10 +
    '.md code{background:#f0f0f0;padding:1px 4px;border-radius:3px;font-size:0.9em}'#13#10 +
    '.md table{border-collapse:collapse;margin:6px 0;width:100%}'#13#10 +
    '.md th,.md td{border:1px solid #ccc;padding:4px 8px;text-align:left}'#13#10 +
    '.md th{background:#f0f0f0}'#13#10 +
    '.md a{color:#094771;text-decoration:underline}'#13#10 +
    '.md img{max-width:100%;border-radius:4px}'#13#10 +
    '.md hr{border:none;border-top:1px solid #ddd;margin:8px 0}'#13#10 +
    '</style>'#13#10 +
    '<script src="https://cdn.jsdelivr.net/npm/diff2html/bundles/js/diff2html.min.js"></script>'#13#10 +
    '<link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/styles/github.min.css">'#13#10 +
    '<script src="https://cdnjs.cloudflare.com/ajax/libs/highlight.js/11.9.0/highlight.min.js"></script>'#13#10 +
    '<script src="https://cdn.jsdelivr.net/gh/highlightjs/cdn-release@11.9.0/build/languages/delphi.min.js"></script>'#13#10 +
    // marked renders full GitHub-flavoured markdown (tables, lists, code
    // fences, blockquotes) in assistant replies; DOMPurify strips any raw HTML
    // the model might emit so the chat stays safe.
    '<script src="https://cdn.jsdelivr.net/npm/marked/marked.min.js"></script>'#13#10 +
    '<script src="https://cdn.jsdelivr.net/npm/dompurify@3/dist/purify.min.js"></script>'#13#10 +
    '</head>'#13#10 +
    '<body>'#13#10 +
    '<div id="messages"></div>'#13#10 +
    '<div class="status-bar"><span class="status-dot" id="statusDot"></span><span class="status-text" id="statusBar">Ready</span></div>'#13#10 +
    '<script>'#13#10 +
    'var msgCount=0,autoScroll=true,lastMsgId="",streamingMsgId="",lastStreamId="";'#13#10 +
    'document.getElementById("messages").addEventListener("scroll",function(){'#13#10 +
    '  var m=this;autoScroll=(m.scrollHeight-m.scrollTop-m.clientHeight)<50;'#13#10 +
    '});'#13#10 +
    'function scrollToBottom(){var m=document.getElementById("messages");m.scrollTop=m.scrollHeight}'#13#10 +
    'function escapeHTML(s){return s.replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;")}'#13#10 +
    // Render GitHub-flavoured markdown with marked, then sanitize the output
    // with DOMPurify so raw HTML from the model cannot break the page. Falls
    // back to the escaped plain-text view if marked/DOMPurify failed to load.
    'function renderMD(text){'#13#10 +
    '  if(!text)return"";'#13#10 +
    '  if(window.marked&&window.DOMPurify){'#13#10 +
    '    try{var md=marked.parse(text,{gfm:true,breaks:true});return DOMPurify.sanitize(md)}catch(e){}}'#13#10 +
    '  return escapeHTML(text)'#13#10 +
    '}'#13#10 +
    // Highlight <pre><code> blocks produced by marked. The language is the
    // class set by marked (language-xxx); highlight.js applies delphi/js/etc.
    'function highlightMarkdownIn(root){'#13#10 +
    '  try{if(!root||!window.hljs)return;'#13#10 +
    '  root.querySelectorAll("pre code").forEach(function(el){'#13#10 +
    '    var cls=el.className||"";var m=cls.match(/language-([\\w-]+)/);var lang=m?m[1]:null;'#13#10 +
    '    if(lang&&!hljs.getLanguage(lang))lang=null;'#13#10 +
    '    if(lang){try{hljs.highlightElement(el)}catch(e){}}'#13#10 +
    '  });}catch(e){}}'#13#10 +
    // Live status bar. cls: "" (idle) | "busy" | "error". setStatus(text) keeps
    // the current dot class; setStatusFull(text, cls) sets both. The status bar
    // shows what the agent is doing (Ready / Thinking... / Running tool: X / ...)
    'function setStatus(t){var el=document.getElementById("statusBar");if(el)el.textContent=t}'#13#10 +
    'function setStatusFull(t,cls){setStatus(t);var d=document.getElementById("statusDot");if(d)d.className="status-dot"+(cls?" "+cls:"")}'#13#10 +
    'window.onerror=function(msg,src,line){var sb=document.getElementById("statusBar");if(sb)sb.textContent="JSERR:"+msg+"@"+line;return false;};'#13#10 +
    // Detect a git diff (unified) and render it with diff2html; everything else
    // goes through renderMD.
    'function isDiffText(t){t=(t||"").replace(/\\r/g,"");return (t.indexOf("@@ -")>=0)&&((/^(diff --git|--- [ab]\/|\\+\\+\\+ [ab]\/|@@ -|Index: )/.test(t))||(t.indexOf("Index: ")==0))}'#13#10 +
    'function renderContent(t){if(!t)return"";if(isDiffText(t)){try{if(window.Diff2Html)return "<div class=\"diff-view\">"+Diff2Html.html(t,{drawFileList:false,matching:"lines",outputFormat:"side-by-side"})+"</div>"}catch(e){}}return renderMD(t)}'#13#10 +
    // After a diff is injected into the DOM, colour the code lines with
    // highlight.js. The language is chosen from the diff file extension
    // (diff2html sets data-lang on each .d2h-file-wrapper, e.g. pas/c/cpp/js),
    // so Delphi files get delphi highlighting and C/C++/JS/etc. get theirs.
    'function diffLangFor(ext){'#13#10 +
    '  var m={pas:"delphi",pascal:"delphi",dfm:"delphi",dpr:"delphi",inc:"delphi",'#13#10 +
    '         h:"c",c:"c",cc:"cpp",cpp:"cpp",hpp:"cpp",cxx:"cpp",'#13#10 +
    '         js:"javascript",mjs:"javascript",cjs:"javascript",jsx:"javascript",'#13#10 +
    '         ts:"typescript",tsx:"typescript",json:"json",py:"python",pyw:"python",'#13#10 +
    '         java:"java",cs:"csharp",go:"go",rs:"rust",rb:"ruby",php:"php",'#13#10 +
    '         sh:"bash",bash:"bash",bat:"dos",ps1:"powershell",sql:"sql",'#13#10 +
    '         xml:"xml",html:"xml",htm:"xml",css:"css",less:"less",scss:"scss",'#13#10 +
    '         md:"markdown",yml:"yaml",yaml:"yaml",ini:"ini",cfg:"ini",toml:"ini"};'#13#10 +
    '  return m[(ext||"").toLowerCase()]||null;}'#13#10 +
    'function highlightDiffIn(root){'#13#10 +
    '  try{if(!root||!window.hljs)return;var d=root.querySelector(".diff-view");if(!d)return;'#13#10 +
    '  d.querySelectorAll(".d2h-file-wrapper").forEach(function(fw){'#13#10 +
    '    var lang=diffLangFor(fw.getAttribute("data-lang"));'#13#10 +
    '    if(lang&&!hljs.getLanguage(lang))lang=null;'#13#10 +
    '    fw.querySelectorAll(".d2h-code-line-ctn").forEach(function(el){'#13#10 +
    '      var txt=el.textContent;if(!txt||!txt.trim())return;'#13#10 +
    '      var out=lang?hljs.highlight(txt,{language:lang,ignoreIllegals:true}):{value:""};'#13#10 +
    '      if(out.value)el.innerHTML=out.value;'#13#10 +
    '    });'#13#10 +
    '  });}catch(e){}}'#13#10 +
    'function appendMessage(role,content,isDelta,images,extraClass,streamId){'#13#10 +
    '  var m=document.getElementById("messages");'#13#10 +
    '  var sid=streamId||"";'#13#10 +
    '  if(!isDelta||!streamingMsgId||(sid&&sid!==lastStreamId)){'#13#10 +
    '    var div=document.createElement("div");'#13#10 +
    '    div.className="msg msg-"+role+(extraClass?(" "+extraClass):"");'#13#10 +
    '    msgCount++;lastMsgId="msg-"+msgCount;div.id=lastMsgId;'#13#10 +
    '    var bubble=document.createElement("div");'#13#10 +
    '    bubble.className="bubble"+(role==="assistant"?" md":"");bubble.innerHTML=renderContent(content);'#13#10 +
    '    highlightDiffIn(bubble);highlightMarkdownIn(bubble);'#13#10 +
    '    if(images&&images.length){for(var i=0;i<images.length;i++){'#13#10 +
    '      var img=document.createElement("img");'#13#10 +
    '      img.src=images[i];'#13#10 +
    '      img.className="attach-img";'#13#10 +
    '      img.addEventListener("click",function(){window.open(this.src,"_blank")});'#13#10 +
    '      bubble.appendChild(img);'#13#10 +
    '    }}'#13#10 +
    '    div.appendChild(bubble);m.appendChild(div);'#13#10 +
    '    if(isDelta){streamingMsgId=lastMsgId;lastStreamId=sid}else{streamingMsgId="";lastStreamId=""}'#13#10 +
    '  }else{'#13#10 +
    '    var el=document.getElementById(streamingMsgId);'#13#10 +
    '    if(el){var b=el.querySelector(".bubble");if(b){b.innerHTML=renderContent(content);highlightDiffIn(b);highlightMarkdownIn(b)}}'#13#10 +
    '  }'#13#10 +
    '  if(autoScroll)scrollToBottom()'#13#10 +
    '}'#13#10 +
    'function appendThinking(text,isDelta,rid){'#13#10 +
    '  try{'#13#10 +
    '  var m=document.getElementById("messages");'#13#10 +
    '  var line=null;'#13#10 +
    '  if(rid&&rid!==""){line=document.getElementById("thinking-"+rid)}else{line=document.getElementById("thinking-line")}'#13#10 +
    '  if(!line){'#13#10 +
    '    line=document.createElement("div");'#13#10 +
    '    if(rid&&rid!==""){line.id="thinking-"+rid}else{line.id="thinking-line"}'#13#10 +
    '    line.className="thinking";'#13#10 +
    '    var head=document.createElement("div");'#13#10 +
    '    head.className="thinking-head";'#13#10 +
    '    head.textContent="Thinking...";'#13#10 +
    '    head.addEventListener("click",function(){'#13#10 +
    '      line.classList.toggle("collapsed");'#13#10 +
    '    });'#13#10 +
    '    line.appendChild(head);'#13#10 +
    '    line._detail=document.createElement("div");'#13#10 +
    '    line._detail.className="thinking-detail";'#13#10 +
    '    line.appendChild(line._detail);'#13#10 +
    '    m.appendChild(line);'#13#10 +
    '  }'#13#10 +
    '  // isDelta=true: append a streamed chunk; isDelta=false: replace with a full'#13#10 +
    '  // snapshot (polling backends resend the whole text on each poll).'#13#10 +
    '  line._detail.textContent = isDelta ? line._detail.textContent + text : text;'#13#10 +
    '  if(line.classList.contains("collapsed"))line.classList.remove("collapsed");'#13#10 +
    '  if(autoScroll)scrollToBottom()'#13#10 +
    '  }catch(e){var sb=document.getElementById("statusBar");if(sb)sb.textContent="THINKERR:"+e.message;}'#13#10 +
    '}'#13#10 +
    // Render opencode's todos array as a checkbox list bubble. Todos is a JSON
    // array of {content,status,pending|in_progress|completed|cancelled,
    // priority}. Called from the Delphi side (AppendTodos) when a todo.updated
    // event arrives. Replaces any existing todo bubble so the list stays in sync
    // with the latest snapshot (opencode replaces, not merges).
    'function renderTodos(todos){'#13#10 +
    '  var wrap=document.createElement("div");wrap.className="todo-list";'#13#10 +
    '  var head=document.createElement("div");head.className="todo-head";'#13#10 +
    '  var done=0;for(var i=0;i<todos.length;i++)if(todos[i].status==="completed")done++;'#13#10 +
    '  head.textContent="Tasks: "+done+"/"+todos.length;wrap.appendChild(head);'#13#10 +
    '  for(var i=0;i<todos.length;i++){'#13#10 +
    '    var t=todos[i];var row=document.createElement("div");row.className="todo-item";'#13#10 +
    '    var box=document.createElement("span");box.className="todo-check";'#13#10 +
    '    if(t.status==="completed"||t.status==="cancelled")box.className+=" done";'#13#10 +
    '    else if(t.status==="in_progress")box.className+=" progress";'#13#10 +
    '    row.appendChild(box);'#13#10 +
    '    var txt=document.createElement("span");txt.className="todo-text";'#13#10 +
    '    if(t.status==="completed"||t.status==="cancelled")txt.className+=" done";'#13#10 +
    '    txt.textContent=t.content;row.appendChild(txt);wrap.appendChild(row);'#13#10 +
    '  }'#13#10 +
    '  return wrap;'#13#10 +
    '}'#13#10 +
    'function appendTodos(todosJson){'#13#10 +
    '  try{'#13#10 +
    '    var todos=JSON.parse(todosJson);'#13#10 +
    '    var m=document.getElementById("messages");'#13#10 +
    '    var old=document.getElementById("todo-bubble");'#13#10 +
    '    if(old)old.remove();'#13#10 +
    '    var div=document.createElement("div");div.id="todo-bubble";div.className="msg msg-assistant";'#13#10 +
    '    var b=document.createElement("div");b.className="bubble md";'#13#10 +
    '    b.appendChild(renderTodos(todos));'#13#10 +
    '    div.appendChild(b);m.appendChild(div);'#13#10 +
    '    if(autoScroll)scrollToBottom();'#13#10 +
    '  }catch(e){var sb=document.getElementById("statusBar");if(sb)sb.textContent="TODOERR:"+e.message;}'#13#10 +
    '}'#13#10 +
    'function clearChat(){document.getElementById("messages").innerHTML="";msgCount=0;lastMsgId="";streamingMsgId="";lastStreamId=""}'#13#10 +
    // Render a compact tool-use chip. desc is "name|status|title|key=value;..."
    // (opencode GenericTool payload, see JsonExtractToolUses). Split on '|' and
    // build a small row: tool name, optional file/path title, and args. A green
    // dot marks completed, an orange pulsing dot marks running.
    'function appendToolUse(desc){'#13#10 +
    '  try{'#13#10 +
    '    var parts=String(desc).split("|");'#13#10 +
    '    if(parts.length<2)return;'#13#10 +
    '    var name=parts[0]||"";var status=parts[1]||"";'#13#10 +
    '    var title=parts.length>2?parts[2]:"";'#13#10 +
    '    var args=parts.length>3?parts[3]:"";'#13#10 +
    '    var m=document.getElementById("messages");'#13#10 +
    '    var div=document.createElement("div");div.className="msg msg-assistant";'#13#10 +
    '    var b=document.createElement("div");b.className="bubble md";'#13#10 +
    '    var chip=document.createElement("div");chip.className="tool-use";'#13#10 +
    '    var dot=document.createElement("span");dot.className="tu-dot"+(status==="running"||status==="pending"?" running":"");'#13#10 +
    '    chip.appendChild(dot);'#13#10 +
    '    var nm=document.createElement("span");nm.className="tu-name";nm.textContent=name;chip.appendChild(nm);'#13#10 +
    '    if(title){var tt=document.createElement("span");tt.className="tu-title";tt.textContent=title;chip.appendChild(tt)}'#13#10 +
    '    if(args){var ar=document.createElement("span");ar.className="tu-args";ar.textContent=args;chip.appendChild(ar)}'#13#10 +
    '    b.appendChild(chip);div.appendChild(b);m.appendChild(div);'#13#10 +
    '    if(autoScroll)scrollToBottom();'#13#10 +
    '  }catch(e){var sb=document.getElementById("statusBar");if(sb)sb.textContent="TOOLERR:"+e.message;}'#13#10 +
    '}'#13#10 +
    'function resetThinking(){var l=document.getElementById("thinking-line");if(l){l._detail.textContent="";if(l.classList.contains("collapsed"))l.classList.remove("collapsed")}}'#13#10 +
    '</script>'#13#10 +
    '</body>'#13#10 +
    '</html>';
  if FChatReady then
    FWVBrowser.NavigateToString(FChatHTML);
end;

procedure TCnDelphiCodeChatForm.SaveHistoryMessage(const Role, Content: string;
  const ImagesJson: string = '');
var
  SL: TStringList;
  Line: string;
  JSONContent: string;
begin
  // Append one message to the history file in JSONL format (one JSON object per
  // line). The content is escaped as a JSON string so it survives reload.
  // ImagesJson is an optional JS array literal of image data-URIs shown inline
  // in the bubble; stored verbatim so the images reappear after a reload.
  try
    if FHistoryFile = '' then Exit;
    ForceDirectories(ExtractFilePath(FHistoryFile));
    JSONContent := TJSONString.Create(Content).ToString;
    Line := '{"role":"' + Role + '","content":' + JSONContent;
    if ImagesJson <> '' then
      Line := Line + ',"images":' + ImagesJson;
    Line := Line + '}';
    SL := TStringList.Create;
    try
      if FileExists(FHistoryFile) then
        SL.LoadFromFile(FHistoryFile, TEncoding.UTF8);
      SL.Add(Line);
      SL.SaveToFile(FHistoryFile, TEncoding.UTF8);
    finally
      SL.Free;
    end;
  except
    // History persistence must never break the chat UI
    CnMCPLogger.Log('SaveHistoryMessage failed: %s', [Exception(ExceptObject).Message]);
  end;
end;

procedure TCnDelphiCodeChatForm.LoadHistoryLines(ALines: TStringList);
var
  FS: TFileStream;
  Buf: TBytes;
  OutBuf: TBytes;
  Text: string;
  StrictUTF8: TUTF8Encoding;
  FOut: TFileStream;
begin
  // The history file is written as UTF-8. Older versions (before the encoding
  // was pinned) wrote it without an explicit encoding, so on Chinese Windows it
  // became GBK/ANSI. Detect the real encoding by attempting a strict UTF-8
  // decode; if it fails, decode with the ANSI code page AND immediately rewrite
  // the file as UTF-8 so the legacy GBK file is migrated permanently and the
  // fallback branch is only ever needed once.
  if not FileExists(FHistoryFile) then Exit;
  FS := TFileStream.Create(FHistoryFile, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Buf, FS.Size);
    if FS.Size > 0 then
      FS.ReadBuffer(Buf[0], FS.Size);
  finally
    FS.Free;
  end;
{$IF CompilerVersion >= 36.0}
  StrictUTF8 := TUTF8Encoding.Create(True);
{$ELSE}
  StrictUTF8 := TUTF8Encoding.Create;
{$IFEND}
  try
    try
      StrictUTF8.GetString(Buf);
      Text := TEncoding.UTF8.GetString(Buf);
    except
      // Not valid UTF-8: decode with the ANSI code page (e.g. GBK for Chinese
      // locale) and migrate the file to UTF-8 so it stays readable forever.
      Text := TEncoding.GetEncoding(CP_ACP).GetString(Buf);
      OutBuf := TEncoding.UTF8.GetBytes(Text);
      try
        FOut := TFileStream.Create(FHistoryFile, fmCreate or fmShareDenyNone);
        try
          if Length(OutBuf) > 0 then
            FOut.WriteBuffer(OutBuf[0], Length(OutBuf));
        finally
          FOut.Free;
        end;
        CnMCPLogger.Log('LoadHistoryLines: migrated legacy history file to UTF-8');
      except
        // Migration is best-effort; reading still works for this session.
        CnMCPLogger.Log('LoadHistoryLines: failed to migrate history to UTF-8: %s',
          [Exception(ExceptObject).Message]);
      end;
    end;
  finally
    StrictUTF8.Free;
  end;
  ALines.Text := Text;
end;

procedure TCnDelphiCodeChatForm.ReloadChatHistory;
var
  SL: TStringList;
  I: Integer;
  Line: string;
  Role: string;
  Content: string;
  ImagesJson: string;
  Val: TJSONValue;
  Obj: TJSONObject;
  Script: string;
begin
  // Reload previously saved messages into the web page. Runs after the browser
  // is created (including after dock-triggered recreation) so history reappears.
  if (FHistoryFile = '') or not FileExists(FHistoryFile) then Exit;
  try
    SL := TStringList.Create;
    try
      LoadHistoryLines(SL);
      for I := 0 to SL.Count - 1 do
      begin
        Line := Trim(SL[I]);
        if Line = '' then Continue;
        Role := '';
        Content := '';
        ImagesJson := '';
        // Each line is a JSON object: {"role":"...","content":"...","images":[...]}
        Val := TJSONObject.ParseJSONValue(Line);
        if Val = nil then Continue;
        try
          if not (Val is TJSONObject) then Continue;
          Obj := TJSONObject(Val);
          if Obj.GetValue('role') <> nil then
            Role := Obj.GetValue('role').Value;
          if Obj.GetValue('content') <> nil then
            Content := Obj.GetValue('content').Value;
          if Obj.GetValue('images') <> nil then
            ImagesJson := Obj.GetValue('images').Value;
        finally
          Val.Free;
        end;
        if (Role <> '') and (Content <> '') and FChatReady then
        begin
          // Skip persisted thinking blocks on reload. The thinking-line is
          // created by the live reasoning stream at the bottom of the current
          // conversation; restoring old thinking here puts the block in the
          // middle of the history (multiple entries overwrite each other via
          // appendThinking(...,false)) and buries it out of view.
          if Role = 'thinking' then
            Continue;
          // Use the page's appendMessage with isDelta=false so each entry is a
          // new bubble. Content is a JSON string, safe to embed in JS. If the
          // entry has inline images, pass them through as well.
          if ImagesJson = '' then
            Script := 'appendMessage("' + Role + '", ' + TJSONString.Create(Content).ToString + ', false)'
          else
            Script := 'appendMessage("' + Role + '", ' + TJSONString.Create(Content).ToString + ', false, ' + ImagesJson + ')';
          FWVBrowser.ExecuteScript(Script);
        end;
      end;
    finally
      SL.Free;
    end;
  except
    CnMCPLogger.Log('ReloadChatHistory failed: %s', [Exception(ExceptObject).Message]);
  end;
end;

procedure TCnDelphiCodeChatForm.AppendMessage(const Role, Content: string; IsDelta: Boolean = False;
  SaveToHistory: Boolean = True; const ImagesJson: string = '';
  const ExtraClass: string = ''; const StreamId: string = '');
var
  Escaped: string;
  Script: string;
begin
  CnMCPLogger.Log('AppendMessage: role=%s, len=%d, delta=%s, ready=%s',
    [Role, Length(Content), BoolToStr(IsDelta, True), BoolToStr(FChatReady, True)]);
  if not FChatReady then Exit;
  // Persist only complete (non-streaming) conversation messages so the history
  // file holds final text, not a series of deltas. System lines such as the
  // welcome message are excluded via SaveToHistory=False. Inline images are
  // persisted with the message so they survive a reload.
  if (not IsDelta) and SaveToHistory then
    SaveHistoryMessage(Role, Content, ImagesJson);
  // EscapeHTML produces text safe to embed inside a JS double-quoted string
  // (backslash, double quote and newline are handled). We then call the page's
  // appendMessage() which renders Markdown and supports the isDelta flag:
  //   - IsDelta=True reuses the last message DOM (streaming updates, no duplicates)
  //   - IsDelta=False appends a brand new message
  // ImagesJson is an optional JS array literal of image data-URIs rendered as
  // inline <img> thumbnails inside the bubble (click to open full size).
  // ExtraClass is an optional CSS class applied to the message element (e.g.
  // "welcome" for a distinct system message).
  Escaped := EscapeHTML(Content);
  // BoolToStr(..., True) returns 'True'/'False' (capital first letter), but
  // JavaScript booleans are 'true'/'false' (lowercase). Using the capital form
  // makes 'False' an undefined identifier in JS, throwing a ReferenceError that
  // silently drops the whole script (message never rendered). Emit lowercase.
  // StreamId (6th JS arg) lets delta updates target a specific message element:
  // when it differs from the last streamed id, a new block is created. An empty
  // StreamId keeps the legacy behaviour (opencode/replay), so no regression.
  if StreamId <> '' then
  begin
    if ExtraClass <> '' then
    begin
      if ImagesJson = '' then
        Script := Format('appendMessage(%s, "%s", %s, null, "%s", %s)',
          [QuotedStr(Role), Escaped, LowerCase(BoolToStr(IsDelta, True)), ExtraClass,
           TJSONString.Create(StreamId).ToString])
      else
        Script := Format('appendMessage(%s, "%s", %s, %s, "%s", %s)',
          [QuotedStr(Role), Escaped, LowerCase(BoolToStr(IsDelta, True)), ImagesJson, ExtraClass,
           TJSONString.Create(StreamId).ToString]);
    end
    else if ImagesJson = '' then
      Script := Format('appendMessage(%s, "%s", %s, null, null, %s)',
        [QuotedStr(Role), Escaped, LowerCase(BoolToStr(IsDelta, True)),
         TJSONString.Create(StreamId).ToString])
    else
      Script := Format('appendMessage(%s, "%s", %s, %s, null, %s)',
        [QuotedStr(Role), Escaped, LowerCase(BoolToStr(IsDelta, True)), ImagesJson,
         TJSONString.Create(StreamId).ToString]);
  end
  else if ExtraClass <> '' then
  begin
    if ImagesJson = '' then
      Script := Format('appendMessage(%s, "%s", %s, null, "%s")',
        [QuotedStr(Role), Escaped, LowerCase(BoolToStr(IsDelta, True)), ExtraClass])
    else
      Script := Format('appendMessage(%s, "%s", %s, %s, "%s")',
        [QuotedStr(Role), Escaped, LowerCase(BoolToStr(IsDelta, True)), ImagesJson, ExtraClass]);
  end
  else if ImagesJson = '' then
    Script := Format('appendMessage(%s, "%s", %s)',
      [QuotedStr(Role), Escaped, LowerCase(BoolToStr(IsDelta, True))])
  else
    Script := Format('appendMessage(%s, "%s", %s, %s)',
      [QuotedStr(Role), Escaped, LowerCase(BoolToStr(IsDelta, True)), ImagesJson]);
  CnMCPLogger.Log('ExecuteScript: %s', [Script]);
  FWVBrowser.ExecuteScript(Script);
end;

procedure TCnDelphiCodeChatForm.AppendThinking(const Text: string; IsDelta: Boolean;
  const ReasoningId: string);
var
  Escaped: string;
  IdArg: string;
begin
  if not FChatReady then Exit;
  // appendThinking renders one collapsible block per reasoning part (keyed by
  // ReasoningId, the opencode messageID). When ReasoningId is empty it falls
  // back to a single "Thinking..." line for streaming backends that do not
  // supply an id. Escaping rules match AppendMessage.
  Escaped := EscapeHTML(Text);
  if ReasoningId <> '' then
    IdArg := TJSONString.Create(ReasoningId).ToString
  else
    IdArg := '""';
  Escaped := EscapeHTML(Text);
  CnMCPLogger.Log('AppendThinking: delta=%s, len=%d, id=%s', [LowerCase(BoolToStr(IsDelta, True)), Length(Text), ReasoningId]);
  FWVBrowser.ExecuteScript(Format('appendThinking("%s", %s, %s)',
    [Escaped, LowerCase(BoolToStr(IsDelta, True)), IdArg]));
end;

procedure TCnDelphiCodeChatForm.AppendTodos(const TodosJson: string);
begin
  // Render an opencode todos array as a checkbox list in the page. The JSON is
  // passed to the frontend renderTodos() which produces the todo widget (a
  // bubble containing a TodoList div). TJSONString creates a valid JS string
  // literal so the payload survives the ExecuteScript call.
  if not FChatReady then Exit;
  CnMCPLogger.Log('AppendTodos: len=%d', [Length(TodosJson)]);
  FWVBrowser.ExecuteScript(Format('appendTodos(%s)', [TJSONString.Create(TodosJson).ToString]));
end;

procedure TCnDelphiCodeChatForm.AppendToolUse(const ToolDesc: string);
begin
  // Render a compact tool-use chip (opencode GenericTool style). ToolDesc is
  // "name|status|title|key=value;..."; the frontend appendToolUse parses it and
  // appends a small tool row (name + file/path title + args) to the timeline.
  if not FChatReady then Exit;
  CnMCPLogger.Log('AppendToolUse: %s', [Copy(ToolDesc, 1, 200)]);
  FWVBrowser.ExecuteScript(Format('appendToolUse(%s)', [TJSONString.Create(ToolDesc).ToString]));
  // Surface the running tool in the status bar so it is obvious what the agent
  // is doing (not just "Thinking..."). The chip text is "name|status|...".
  if Copy(ToolDesc, 1, 8) = 'bash|run' then
    SetChatStatus('Running shell command...', 'busy')
  else
    SetChatStatus('Running tool: ' + Copy(ToolDesc, 1, Pos('|', ToolDesc) - 1), 'busy');
end;

procedure TCnDelphiCodeChatForm.SetChatStatus(const AText: string; const ACls: string);
begin
  // Update the live status bar (dot + text). ACls maps to a CSS class on the
  // dot: ''=idle(green), 'busy'=orange pulsing, 'error'=red.
  if not FChatReady then Exit;
  if ACls <> '' then
    FWVBrowser.ExecuteScript(Format('setStatusFull(%s, %s)',
      [TJSONString.Create(AText).ToString, TJSONString.Create(ACls).ToString]))
  else
    FWVBrowser.ExecuteScript(Format('setStatusFull(%s, "")',
      [TJSONString.Create(AText).ToString]));
end;

procedure TCnDelphiCodeChatForm.ClearChat;
var
  I: Integer;
begin
  if FChatReady then
    FWVBrowser.ExecuteScript('clearChat()');
  FLastReasoning := '';
  // Clear the persisted history too so "New Chat" starts truly empty.
  try
    if FHistoryFile <> '' then
      DeleteFile(FHistoryFile);
  except
  end;
  for I := 0 to FAttachmentList.Count - 1 do
    TCnImageAttachment(FAttachmentList[I]).Free;
  FAttachmentList.Clear;
  while FAttachPanel.ControlCount > 0 do
    FAttachPanel.Controls[FAttachPanel.ControlCount - 1].Free;
  FAttachPanel.Visible := False;
end;

function StreamToBase64(Stream: TStream): string;
const
  B64Table: array[0..63] of Char =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
var
  Bytes: array[0..2] of Byte;
  B: Byte;
  I, ReadCount: Integer;
begin
  Result := '';
  Stream.Position := 0;
  while Stream.Position < Stream.Size do
  begin
    FillChar(Bytes, 3, 0);
    ReadCount := 0;
    for I := 0 to 2 do
    begin
      if Stream.Position >= Stream.Size then Break;
      Stream.Read(B, 1);
      Bytes[I] := B;
      Inc(ReadCount);
    end;
    Result := Result + B64Table[Bytes[0] shr 2];
    Result := Result + B64Table[((Bytes[0] and $03) shl 4) or (Bytes[1] shr 4)];
    if ReadCount > 1 then
      Result := Result + B64Table[((Bytes[1] and $0F) shl 2) or (Bytes[2] shr 6)]
    else
      Result := Result + '=';
    if ReadCount > 2 then
      Result := Result + B64Table[Bytes[2] and $3F]
    else
      Result := Result + '=';
  end;
end;

function TCnDelphiCodeChatForm.ClipboardHasImage: Boolean;
var
  PngFormat: UINT;
begin
  Result := False;
  // Windows screen-capture tools (Win+Shift+S, Snipping Tool, etc.) put the
  // image on the clipboard as PNG or CF_DIB, not as the traditional CF_BITMAP
  // (which many of them no longer provide). Check all common image formats.
  if Clipboard.HasFormat(CF_BITMAP) then Exit(True);
  if Clipboard.HasFormat(CF_DIB) then Exit(True);
  PngFormat := RegisterClipboardFormat('PNG');
  if PngFormat <> 0 then
    Result := Clipboard.HasFormat(PngFormat);
  CnMCPLogger.Log('ClipboardHasImage: result=%s', [BoolToStr(Result, True)]);
end;

function TCnDelphiCodeChatForm.ReadClipboardPng(const PngFormat: UINT): Boolean;
var
  Data: THandle;
  Ptr: PByte;
  Size: NativeUInt;
  MS: TMemoryStream;
  PNG: TPngImage;
  Bitmap: TBitmap;
begin
  Result := False;
  if PngFormat = 0 then Exit;
  if not Clipboard.HasFormat(PngFormat) then Exit;
  if not OpenClipboard(0) then Exit;
  try
    Data := GetClipboardData(PngFormat);
    if Data = 0 then Exit;
    Ptr := GlobalLock(Data);
    if Ptr = nil then Exit;
    try
      Size := GlobalSize(Data);
      if Size = 0 then Exit;
      MS := TMemoryStream.Create;
      try
        MS.WriteBuffer(Ptr^, Size);
        MS.Position := 0;
        PNG := TPngImage.Create;
        try
          PNG.LoadFromStream(MS);
          // AddAttachment needs a TBitmap for the thumbnail; the base64 is
          // built from the original PNG bytes so it stays lossless.
          Bitmap := TBitmap.Create;
          try
            Bitmap.Assign(PNG);
            AddAttachment(Bitmap, StreamToBase64(MS), 'image/png');
          finally
            Bitmap.Free;
          end;
        finally
          PNG.Free;
        end;
      finally
        MS.Free;
      end;
      Result := True;
    finally
      GlobalUnlock(Data);
    end;
  finally
    CloseClipboard;
  end;
end;

procedure TCnDelphiCodeChatForm.PasteImage;
var
  Bitmap: TBitmap;
  PNG: TPngImage;
  MS: TMemoryStream;
  Base64: string;
  PngFormat: UINT;
begin
  if not ClipboardHasImage then Exit;
  // Prefer the PNG clipboard format when available (screen capture tools).
  // It holds the original compressed bytes, so it is the fastest path and
  // avoids a bitmap round-trip.
  PngFormat := RegisterClipboardFormat('PNG');
  if ReadClipboardPng(PngFormat) then Exit;
  // Fallback: decode CF_BITMAP / CF_DIB via a TBitmap.
  Bitmap := TBitmap.Create;
  try
    Bitmap.Assign(Clipboard);
    if Bitmap.Empty then Exit;
    MS := TMemoryStream.Create;
    try
      // The clipboard bitmap may be BMP/DIB/PNG data, but it is sent to the AI
      // as image/png, so always encode a real PNG. Previously the BMP bytes
      // were passed with a PNG mime type, which AI backends cannot decode.
      PNG := TPngImage.Create;
      try
        PNG.Assign(Bitmap);
        PNG.SaveToStream(MS);
      finally
        PNG.Free;
      end;
      Base64 := StreamToBase64(MS);
    finally
      MS.Free;
    end;
    AddAttachment(Bitmap, Base64, 'image/png');
  finally
    Bitmap.Free;
  end;
end;

procedure TCnDelphiCodeChatForm.AddAttachment(ABitmap: TBitmap; const ABase64, AMimeType: string);
var
  Attach: TCnImageAttachment;
  TempDir, TempFile: string;
  Panel: TPanel;
  Img: TImage;
  Btn: TSpeedButton;
  Idx: Integer;
  PNG: TPngImage;
begin
  TempDir := IncludeTrailingPathDelimiter(GetEnvironmentVariable('TEMP')) + 'DelphiCode';
  ForceDirectories(TempDir);
  TempFile := TempDir + Format('\img_%d_%d.png', [GetCurrentProcessId, FAttachmentList.Count]);

  Idx := FAttachmentList.Count;
  Attach := TCnImageAttachment.Create(TempFile, ABase64, AMimeType,
    Format('Image %d', [Idx + 1]));
  // Write a real PNG file: the Claude backend passes --image <file.png>, and a
  // .png file containing BMP bytes cannot be decoded by the AI.
  PNG := TPngImage.Create;
  try
    PNG.Assign(ABitmap);
    PNG.SaveToFile(TempFile);
  finally
    PNG.Free;
  end;

  Panel := TPanel.Create(FAttachPanel);
  Panel.Parent := FAttachPanel;
  Panel.Left := Idx * 74 + 4;
  Panel.Top := 2;
  Panel.Width := 70;
  Panel.Height := 44;
  Panel.BevelOuter := bvNone;
  Panel.Tag := Idx;

  Img := TImage.Create(Panel);
  Img.Parent := Panel;
  Img.Left := 2;
  Img.Top := 2;
  Img.Width := 32;
  Img.Height := 32;
  Img.Stretch := True;
  Img.Proportional := True;
  Img.Picture.Bitmap.Assign(ABitmap);
  Img.Cursor := crHandPoint;
  Img.Hint := 'Click to view';
  Img.ShowHint := True;
  Img.OnClick := OnImgClick;

  with TLabel.Create(Panel) do
  begin
    Parent := Panel;
    Left := 36;
    Top := 4;
    Width := 32;
    Caption := Format('Img %d', [Idx + 1]);
    Font.Size := 7;
  end;

  Btn := TSpeedButton.Create(Panel);
  Btn.Parent := Panel;
  Btn.Left := 54;
  Btn.Top := 1;
  Btn.Width := 14;
  Btn.Height := 14;
  Btn.Caption := 'X';
  Btn.Font.Size := 7;
  Btn.Font.Style := [fsBold];
  Btn.Flat := True;
  Btn.Tag := Idx;
  Btn.OnClick := OnRemoveClick;

  FAttachmentList.Add(Attach);
  FAttachPanel.Visible := True;
  FMemoInput.SetFocus;
end;

procedure TCnDelphiCodeChatForm.RemoveAttachment(Index: Integer);
begin
  if (Index < 0) or (Index >= FAttachmentList.Count) then Exit;
  TCnImageAttachment(FAttachmentList[Index]).Free;
  FAttachmentList.Delete(Index);
  UpdateAttachPanel;
  if FAttachmentList.Count = 0 then
    FAttachPanel.Visible := False;
end;

procedure TCnDelphiCodeChatForm.ShowAttachment(Index: Integer);
var
  Attach: TCnImageAttachment;
begin
  if (Index < 0) or (Index >= FAttachmentList.Count) then Exit;
  Attach := TCnImageAttachment(FAttachmentList[Index]);
  FViewForm := TForm.Create(Self);
  FViewForm.Caption := Attach.DisplayName;
  FViewForm.Position := poScreenCenter;
  FViewForm.Width := 600;
  FViewForm.Height := 500;
  FViewForm.FormStyle := fsStayOnTop;
  FViewImage := TImage.Create(FViewForm);
  FViewImage.Parent := FViewForm;
  FViewImage.Align := alClient;
  FViewImage.Stretch := True;
  FViewImage.Proportional := True;
  FViewImage.Picture.LoadFromFile(Attach.FilePath);
  FViewForm.ShowModal;
  FViewForm.Free;
  FViewForm := nil;
end;

procedure TCnDelphiCodeChatForm.UpdateAttachPanel;
var
  I: Integer;
  Panel: TPanel;
  Img: TImage;
  Btn: TSpeedButton;
  Attach: TCnImageAttachment;
begin
  while FAttachPanel.ControlCount > 0 do
    FAttachPanel.Controls[FAttachPanel.ControlCount - 1].Free;

  for I := 0 to FAttachmentList.Count - 1 do
  begin
    Attach := TCnImageAttachment(FAttachmentList[I]);
    Panel := TPanel.Create(FAttachPanel);
    Panel.Parent := FAttachPanel;
    Panel.Left := I * 74 + 4;
    Panel.Top := 2;
    Panel.Width := 70;
    Panel.Height := 44;
    Panel.BevelOuter := bvNone;
    Panel.Tag := I;

    Img := TImage.Create(Panel);
    Img.Parent := Panel;
    Img.Left := 2;
    Img.Top := 2;
    Img.Width := 32;
    Img.Height := 32;
    Img.Stretch := True;
    Img.Proportional := True;
    Img.Cursor := crHandPoint;
    Img.Hint := 'Click to view';
    Img.ShowHint := True;
    if FileExists(Attach.FilePath) then
      Img.Picture.LoadFromFile(Attach.FilePath);
    Img.OnClick := OnImgClick;

    with TLabel.Create(Panel) do
    begin
      Parent := Panel;
      Left := 36;
      Top := 4;
      Width := 32;
      Caption := Format('Img %d', [I + 1]);
      Font.Size := 7;
    end;

    Btn := TSpeedButton.Create(Panel);
    Btn.Parent := Panel;
    Btn.Left := 54;
    Btn.Top := 1;
    Btn.Width := 14;
    Btn.Height := 14;
    Btn.Caption := 'X';
    Btn.Font.Size := 7;
    Btn.Font.Style := [fsBold];
    Btn.Flat := True;
    Btn.Tag := I;
    Btn.OnClick := OnRemoveClick;
  end;
  FAttachPanel.Visible := FAttachmentList.Count > 0;
end;

procedure TCnDelphiCodeChatForm.OnTimerCheckProject(Sender: TObject);
begin
  if (BorlandIDEServices as IOTAModuleServices).GetActiveProject <> nil then
  begin
    FBtnSend.Enabled := True;
    FTimerCheckProject.Enabled := False;
  end;
end;

procedure TCnDelphiCodeChatForm.OnFileNotify(NotifyCode: TOTAFileNotification;
  const FileName: string);
var
  ActiveProject: IOTAProject;
  ProjectPath: string;
begin
  if NotifyCode <> ofnActiveProjectChanged then Exit;
  // The user switched the active project. Long-lived opencode/codex servers
  // keep their original working directory, and claude resumes the previous
  // session, so tell the orchestrator to reset the backends for the new project.
  ActiveProject := (BorlandIDEServices as IOTAModuleServices).GetActiveProject;
  if ActiveProject = nil then Exit;
  ProjectPath := ExtractFilePath(ActiveProject.FileName);
  CnMCPLogger.Log('Active project changed (notify): %s -> %s, resetting backends',
    [FLastProjectPath, ProjectPath]);
  FLastProjectPath := ProjectPath;
  FOrchestrator.ProjectPath := ProjectPath;
  FOrchestrator.NotifyProjectChanged;
end;

procedure TCnDelphiCodeChatForm.OnMemoKeyPress(Sender: TObject; var Key: Char);
var
  ModuleServices: IOTAModuleServices;
  AProject: IOTAProject;
  I: Integer;
  ModuleInfo: IOTAModuleInfo;
begin
  CnMCPLogger.Log('OnKeyPress: char=#%d(%s)', [Ord(Key), Key]);
  if Key <> '@' then Exit;
  CnMCPLogger.Log('@ detected, building file list');
  FAtPopupActive := True;
  FListBoxFiles.Items.Clear;
  ModuleServices := BorlandIDEServices as IOTAModuleServices;
  AProject := ModuleServices.GetActiveProject;
  if AProject <> nil then
    for I := 0 to AProject.GetModuleCount - 1 do
    begin
      ModuleInfo := AProject.GetModule(I);
      FListBoxFiles.Items.Add(ExtractFileName(ModuleInfo.FileName));
    end;
  FListBoxFiles.Left := FPanelInput.Left;
  FListBoxFiles.Top := FPanelInput.Top - FListBoxFiles.Height;
  FListBoxFiles.Visible := FListBoxFiles.Items.Count > 0;
end;

procedure TCnDelphiCodeChatForm.OnAppMessage(var Msg: TMsg; var Handled: Boolean);
begin
  // Catch Ctrl+V at the message level. The IDE's main-menu accelerator for
  // Edit > Paste can consume the V key before it ever reaches the memo's
  // OnKeyDown (the log showed key=17/Ctrl arriving but no key=86/'V'), so
  // intercepting in OnMessage is the reliable place. Only act when a real
  // image (PNG/DIB/Bitmap) is on the clipboard, there is no text, and the
  // focus is inside this chat form (so we do not steal paste from other IDE
  // editors). Screen.ActiveCustomForm is unreliable here because a docked
  // panel is never the IDE's active form, so test the focus window instead.
  if Msg.message = WM_KEYDOWN then
    CnMCPLogger.Log('OnAppMessage: WM_KEYDOWN wParam=%d ctrl=%d visible=%d focuschild=%d',
      [Msg.wParam, Ord(GetKeyState(VK_CONTROL) and $8000 <> 0), Ord(IsWindowVisible(Handle)), Ord(IsChild(Handle, GetFocus))]);
  if (Msg.message = WM_KEYDOWN) and (Msg.wParam = Ord('V')) and
     (GetKeyState(VK_CONTROL) and $8000 <> 0) and
     not (Clipboard.HasFormat(CF_TEXT) or Clipboard.HasFormat(CF_UNICODETEXT)) and
     ClipboardHasImage and IsWindowVisible(Handle) and
     IsChild(Handle, GetFocus) then
  begin
    CnMCPLogger.Log('OnAppMessage: intercepting Ctrl+V for image paste');
    PasteImage;
    Handled := True;
  end;
end;

procedure TCnDelphiCodeChatForm.OnMemoKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  PngFormat: UINT;
begin
  CnMCPLogger.Log('OnKeyDown: key=%d, focus=%s', [Key, BoolToStr(GetFocus = FMemoInput.Handle, True)]);
  PngFormat := RegisterClipboardFormat('PNG');
  CnMCPLogger.Log('OnKeyDown: clipboard formats - BITMAP=%d, DIB=%d, PNG=%d, TEXT=%d, UNICODE=%d',
    [Ord(Clipboard.HasFormat(CF_BITMAP)), Ord(Clipboard.HasFormat(CF_DIB)),
     Ord(Clipboard.HasFormat(PngFormat)), Ord(Clipboard.HasFormat(CF_TEXT)),
     Ord(Clipboard.HasFormat(CF_UNICODETEXT))]);
  if (Key = Ord('V')) and (Shift = [ssCtrl]) and ClipboardHasImage then
  begin
    CnMCPLogger.Log('OnKeyDown: Ctrl+V with image, calling PasteImage');
    PasteImage;
    Key := 0;
    Exit;
  end;
  CnMCPLogger.Log('OnKeyDown: not handled as image paste');
  if (Key = VK_ESCAPE) and FAtPopupActive then
  begin
    FListBoxFiles.Visible := False;
    FAtPopupActive := False;
  end
  else if (Key = VK_RETURN) and FAtPopupActive and (FListBoxFiles.ItemIndex >= 0) then
  begin
    OnListBoxDblClick(nil);
    Key := 0;
  end;
end;

procedure TCnDelphiCodeChatForm.OnMemoPopup(Sender: TObject);
begin
  // Enable Cut/Copy only when there is a selection, Paste when the clipboard
  // holds text or an image (screenshots), so the context menu is usable for
  // both normal text and pasted images.
  FPopupCut.Enabled := FMemoInput.SelLength > 0;
  FPopupCopy.Enabled := FMemoInput.SelLength > 0;
  FPopupPaste.Enabled := Clipboard.HasFormat(CF_TEXT) or Clipboard.HasFormat(CF_UNICODETEXT)
    or ClipboardHasImage;
end;

procedure TCnDelphiCodeChatForm.PopupPasteClick(Sender: TObject);
begin
  if Clipboard.HasFormat(CF_TEXT) or Clipboard.HasFormat(CF_UNICODETEXT) then
    FMemoInput.PasteFromClipboard
  else if ClipboardHasImage then
    PasteImage;
end;

procedure TCnDelphiCodeChatForm.PopupCutClick(Sender: TObject);
begin
  FMemoInput.CutToClipboard;
end;

procedure TCnDelphiCodeChatForm.PopupCopyClick(Sender: TObject);
begin
  FMemoInput.CopyToClipboard;
end;

procedure TCnDelphiCodeChatForm.PopupSelectAllClick(Sender: TObject);
begin
  FMemoInput.SelectAll;
end;

procedure TCnDelphiCodeChatForm.OnListBoxDblClick(Sender: TObject);
var
  S, FileName: string;
  P: Integer;
begin
  if FListBoxFiles.ItemIndex < 0 then Exit;
  FileName := FListBoxFiles.Items[FListBoxFiles.ItemIndex];
  FListBoxFiles.Visible := False;
  FAtPopupActive := False;
  S := FMemoInput.Text;
  P := FMemoInput.SelStart;
  if (P > 0) and (S[P] = '@') then
    Insert(FileName, S, P + 1)
  else
    Insert('@' + FileName, S, P);
  FMemoInput.Text := S;
  FMemoInput.SelStart := P + Length(FileName) + 1;
  FMemoInput.SetFocus;
end;

procedure TCnDelphiCodeChatForm.OnImgClick(Sender: TObject);
begin
  ShowAttachment(TImage(Sender).Parent.Tag);
end;

procedure TCnDelphiCodeChatForm.OnRemoveClick(Sender: TObject);
begin
  RemoveAttachment(TSpeedButton(Sender).Tag);
end;

procedure TCnDelphiCodeChatForm.BtnSendClick(Sender: TObject);
var
  Prompt, ProjectPath, FileName, SearchKey: string;
  ModuleServices: IOTAModuleServices;
  ActiveProject: IOTAProject;
  I, J: Integer;
  ModuleInfo: IOTAModuleInfo;
  FileMap: TStringList;
  ImagesJson: string;
  Attach: TCnImageAttachment;
  Prov, Mid: string;
begin
  // If a request is in flight the button becomes "Cancel"; clicking it aborts
  // the current send instead of queuing another one.
  if FSending then
  begin
    CnMCPLogger.Log('BtnSendClick: cancelling in-flight request');
    FOrchestrator.Cancel;
    FWasCancelled := True;
    Exit;
  end;
  FWasCancelled := False;
  Prompt := Trim(FMemoInput.Text);
  CnMCPLogger.Log('BtnSendClick: prompt len=%d', [Length(Prompt)]);
  if Prompt = '' then Exit;

  ModuleServices := BorlandIDEServices as IOTAModuleServices;
  ActiveProject := ModuleServices.GetActiveProject;
  if ActiveProject = nil then
  begin
    AppendMessage('assistant', '*No active project. Please open a project first.*', False, False);
    Exit;
  end;

  FileMap := TStringList.Create;
  try
    for I := 0 to ActiveProject.GetModuleCount - 1 do
    begin
      ModuleInfo := ActiveProject.GetModule(I);
      FileName := '@' + ExtractFileName(ModuleInfo.FileName);
      if FileMap.IndexOfName(FileName) < 0 then
        FileMap.Add(FileName + '=' + ModuleInfo.FileName);
    end;
    for I := 0 to FileMap.Count - 1 do
      for J := FileMap.Count - 1 downto I + 1 do
        if Length(FileMap.Names[J]) > Length(FileMap.Names[I]) then
          FileMap.Exchange(I, J);
    for I := 0 to FileMap.Count - 1 do
    begin
      SearchKey := FileMap.Names[I];
      Prompt := StringReplace(Prompt, SearchKey, FileMap.ValueFromIndex[I], [rfReplaceAll, rfIgnoreCase]);
    end;
  finally
    FileMap.Free;
  end;

  ProjectPath := ExtractFilePath(ActiveProject.FileName);
  FOrchestrator.ProjectPath := ProjectPath;

  // Apply the currently selected model (if any) to the orchestrator so the
  // opencode request carries the explicit model override.
  if FComboModel.ItemIndex >= 0 then
  begin
    ParseModelEntry(FindModelEntry(FComboModel.Items[FComboModel.ItemIndex]), Prov, Mid);
    FOrchestrator.ModelProvider := Prov;
    FOrchestrator.ModelID := Mid;
  end
  else if Trim(FComboModel.Text) <> '' then
  begin
    // Editable combo: user may have typed without picking a list item; still
    // try to resolve it if it matches a known entry.
    ParseModelEntry(FindModelEntry(FComboModel.Text), Prov, Mid);
    FOrchestrator.ModelProvider := Prov;
    FOrchestrator.ModelID := Mid;
  end
  else
  begin
    FOrchestrator.ModelProvider := '';
    FOrchestrator.ModelID := '';
  end;

  // Build a JS array of image data-URIs so the pasted screenshots appear
  // inline in the user bubble (click to open full size).
  ImagesJson := '';
  if FAttachmentList.Count > 0 then
  begin
    ImagesJson := '[';
    for I := 0 to FAttachmentList.Count - 1 do
    begin
      if I > 0 then ImagesJson := ImagesJson + ',';
      Attach := TCnImageAttachment(FAttachmentList[I]);
      ImagesJson := ImagesJson + '"data:' + Attach.MimeType + ';base64,' + Attach.Base64 + '"';
    end;
    ImagesJson := ImagesJson + ']';
  end;

  AppendMessage('user', Prompt, False, True, ImagesJson);
  Prompt := CnDelphiCodeMCPTypes.MCPBuildSystemPrompt(ProjectPath) + #13#10#13#10 + Prompt;
  FMemoInput.Clear;
  // Hide the pasted attachments now that they have been sent, but do NOT free
  // FAttachmentList yet: SendPrompt reads it on a background thread. It is
  // cleared in DoEnableSend once the turn completes.
  FAttachPanel.Visible := False;
  // Reset the thinking block so a new request starts a fresh thinking line
  // instead of appending to the previous request's block.
  if FChatReady then
    FWVBrowser.ExecuteScript('resetThinking()');
  FBtnSend.Caption := 'Cancel';
  FBtnSend.Enabled := True;
  FSending := True;
  FLastReasoning := '';
  // Show the agent started working (before reasoning deltas arrive).
  SetChatStatus('Working...', 'busy');

  FOrchestrator.SendPrompt(Prompt, OnPromptProgress, OnPromptComplete, FAttachmentList);
end;

procedure TCnDelphiCodeChatForm.BtnRegisterClick(Sender: TObject);
begin
  if CnCLIConfig.RegisterMCPWithCurrentCLI then
  begin
    ShowMessage('MCP server registered successfully.');
    UpdateBackendUI;
  end
  else
    ShowMessage('Failed to register MCP server.');
end;

procedure TCnDelphiCodeChatForm.UpdateBackendUI;
var
  Info: TCnCLIInfo;
begin
  Info := CnCLIConfig.GetCLIInfo(CnCLIConfig.SelectedBackend);
  // Register is only possible when the CLI is actually installed.
  FBtnRegister.Enabled := Info.Available;
  // Send requires the backend to exist AND the MCP server to be registered.
  if not Info.Available then
    FBtnSend.Enabled := False
  else
    FBtnSend.Enabled := CnCLIConfig.IsMCPRegistered(CnCLIConfig.SelectedBackend);
end;

procedure TCnDelphiCodeChatForm.ShowMCPRegisterPrompt(const ADisplayName: string);
var
  Config: TTaskDialogConfig;
  Buttons: array[0..2] of TTaskDialogButton;
  Selected: Integer;
begin
  // Native Windows TaskDialog with custom button labels (Register / OK /
  // Cancel) so the dialog renders like a standard OS message box.
  FillChar(Config, SizeOf(Config), 0);
  Config.cbSize := SizeOf(Config);
  Config.dwFlags := TDF_ALLOW_DIALOG_CANCELLATION;
  Config.dwCommonButtons := 0;
  Config.pszWindowTitle := 'MCP Server Not Registered';
  Config.pszMainInstruction := 'MCP server is not registered';
  Config.pszContent := PChar('The MCP server (delphi-code) is not registered for ' +
    ADisplayName + '.'#13#10 +
    'Please register it before sending a message.');
  Config.cButtons := 3;
  Buttons[0].nButtonID := 100;
  Buttons[0].pszButtonText := 'Register';
  Buttons[1].nButtonID := 101;
  Buttons[1].pszButtonText := 'OK';
  Buttons[2].nButtonID := 102;
  Buttons[2].pszButtonText := 'Cancel';
  Config.pButtons := @Buttons;
  Config.nDefaultButton := 101;

  if TaskDialogIndirect(Config, @Selected, nil, nil) = S_OK then
  begin
    if Selected = 100 then // Register
    begin
      if CnCLIConfig.RegisterMCPWithCurrentCLI then
        MessageBox(0, PChar('MCP server registered successfully.'),
          'Delphi Code', MB_OK or MB_ICONINFORMATION)
      else
        MessageBox(0, PChar('Failed to register MCP server.'),
          'Delphi Code', MB_OK or MB_ICONERROR);
      UpdateBackendUI;
    end;
  end;
end;

procedure TCnDelphiCodeChatForm.ComboCLIChange(Sender: TObject);
var
  Info: TCnCLIInfo;
begin
  case FComboCLI.ItemIndex of
    0: begin CnCLIConfig.SelectedBackend := cbOpenCode; FOrchestrator.Backend := cbOpenCode; end;
    1: begin CnCLIConfig.SelectedBackend := cbClaude; FOrchestrator.Backend := cbClaude; end;
    2: begin CnCLIConfig.SelectedBackend := cbCodex; FOrchestrator.Backend := cbCodex; end;
  end;

  Info := CnCLIConfig.GetCLIInfo(CnCLIConfig.SelectedBackend);
  if not Info.Available then
  begin
    ShowMessage(Format('%s is not detected on this system. Please install it first.',
      [Info.DisplayName]));
    UpdateBackendUI;
    Exit;
  end;

  UpdateBackendUI;

  // Each backend has its own model list (opencode pulls from the API, claude
  // and codex use their known models) so the dropdown always matches the
  // active backend. Reload it unconditionally: MCP registration only gates
  // sending, not the model list, so an unregistered backend must still swap
  // the dropdown (the earlier Exit here left the previous backend's models).
  LoadModels;

  if not CnCLIConfig.IsMCPRegistered(CnCLIConfig.SelectedBackend) then
    ShowMCPRegisterPrompt(Info.DisplayName);
end;

procedure TCnDelphiCodeChatForm.ComboModelKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  Filter: string;
  I: Integer;
  Entry, Prov, Mid, MName, Display: string;
  P1, P2: Integer;
  CurIdx: Integer;
begin
  // Autocomplete: as the user types in the editable model combo, filter the
  // dropdown to entries matching the typed text (case-insensitive substring).
  // VCL's built-in autocomplete is disabled (it corrupts the input), so the
  // filtering and text caret are managed here. FModels keeps the full
  // "provider=modelID=name" list; the combo's Items and FModels stay
  // index-aligned so ItemIndex still resolves via ParseModelEntry.
  Filter := Trim(FComboModel.Text);
  if Filter = '' then Exit;
  if Key = VK_RETURN then Exit;
  if Key in [VK_UP, VK_DOWN, VK_LEFT, VK_RIGHT, VK_PRIOR, VK_NEXT, VK_HOME, VK_END] then Exit;
  FComboModel.Items.BeginUpdate;
  try
    FComboModel.Items.Clear;
    for I := 0 to FModels.Count - 1 do
    begin
      Entry := FModels[I];
      P1 := Pos('=', Entry);
      P2 := PosEx('=', Entry, P1 + 1);
      if (P1 <= 0) or (P2 <= 0) then Continue;
      Prov := Copy(Entry, 1, P1 - 1);
      Mid := Copy(Entry, P1 + 1, P2 - P1 - 1);
      MName := Copy(Entry, P2 + 1, MaxInt);
      Display := Prov + '/' + Mid + ' (' + MName + ')';
      if Pos(LowerCase(Filter), LowerCase(Display)) > 0 then
        FComboModel.Items.Add(Display);
    end;
  finally
    FComboModel.Items.EndUpdate;
  end;
  // Restore the user's typed text (replacing Items clears the edit box) and
  // keep the caret at the end so typing continues normally.
  FComboModel.Text := Filter;
  FComboModel.SelStart := Length(Filter);
  FComboModel.SelLength := 0;
  if FComboModel.Items.Count > 0 then
    FComboModel.DroppedDown := True;
end;

procedure TCnDelphiCodeChatForm.ParseModelEntry(const Entry: string; out Prov, Mid: string);
var
  P: Integer;
begin
  Prov := '';
  Mid := '';
  P := Pos('=', Entry);
  if P <= 0 then Exit;
  Prov := Copy(Entry, 1, P - 1);
  Mid := Copy(Entry, P + 1, PosEx('=', Entry, P + 1) - P - 1);
end;

function TCnDelphiCodeChatForm.FindModelEntry(const DisplayText: string): string;
var
  I: Integer;
  Prov, Mid, MName, Entry, Disp: string;
  P1, P2: Integer;
begin
  Result := '';
  if DisplayText = '' then Exit;
  for I := 0 to FModels.Count - 1 do
  begin
    Entry := FModels[I];
    P1 := Pos('=', Entry);
    P2 := PosEx('=', Entry, P1 + 1);
    if (P1 <= 0) or (P2 <= 0) then Continue;
    Prov := Copy(Entry, 1, P1 - 1);
    Mid := Copy(Entry, P1 + 1, P2 - P1 - 1);
    MName := Copy(Entry, P2 + 1, MaxInt);
    Disp := Prov + '/' + Mid + ' (' + MName + ')';
    if SameText(DisplayText, Disp) or SameText(DisplayText, Prov + '/' + Mid) then
    begin
      Result := Entry;
      Exit;
    end;
  end;
end;

procedure TCnDelphiCodeChatForm.ComboModelChange(Sender: TObject);
var
  Prov, Mid: string;
  Entry: string;
begin
  // Resolve the selected model from the combo's current text. Because the
  // dropdown is filtered while typing, ItemIndex may not match FModels, so
  // match by the displayed "provider/modelID (name)" text instead.
  if FComboModel.ItemIndex >= 0 then
    Entry := FComboModel.Items[FComboModel.ItemIndex]
  else
    Entry := FComboModel.Text;
  if Entry <> '' then
  begin
    // Convert the display "provider/modelID (name)" back to "provider=modelID=name"
    // by matching the modelID portion against FModels.
    ParseModelEntry(FindModelEntry(Entry), Prov, Mid);
    if (Prov <> '') and (Mid <> '') then
    begin
      CnCLIConfig.ModelProvider := Prov;
      CnCLIConfig.ModelID := Mid;
      // Remember the model per backend/provider so the next start re-selects it.
      CnCLIConfig.SetModel(FOrchestrator.Backend, Prov, Mid);
      // Remember the exact raw entry in the form so switching backend and back
      // restores this selection immediately (see RestoreSelectedModel).
      FLastModelByBackend[FOrchestrator.Backend] := Prov + '=' + Mid;
      // Persist immediately (the IDE only calls SaveSettings on exit, which may
      // be too late / never for a docked panel).
      try
        CnCLIConfig.SaveSettings(nil);
      except
      end;
    end;
  end;
end;

procedure TCnDelphiCodeChatForm.LoadModels;
var
  I: Integer;
begin
  // Each backend has its own model list. opencode is populated from the server;
  // claude and codex use their known models (provider label = backend name).
  if (FComboModel = nil) or (FModels = nil) then Exit;
  FModels.Clear;
  FComboModel.Items.Clear;
  FComboModel.Enabled := False;
  case FOrchestrator.Backend of
    cbOpenCode:
      begin
        if not FOrchestrator.LoadOpenCodeModels(FModels) then Exit;
      end;
    cbClaude:
      begin
        // Load from ~/.claude/settings.json so the list matches what claude
        // actually runs (alias -> proxy model); fall back to hardcoded defaults.
        FOrchestrator.LoadClaudeModels(FModels);
      end;
    cbCodex:
      begin
        if not FOrchestrator.LoadCodexModels(FModels) then
        begin
          FModels.Add('codex=gpt-5.4-mini=GPT-5.4 Mini');
          FModels.Add('codex=gpt-5.1-codex-mini=GPT-5.1 Codex Mini');
          FModels.Add('codex=gpt-5.1-codex=GPT-5.1 Codex');
          FModels.Add('codex=gpt-5.5-pro=GPT-5.5 Pro');
          FModels.Add('codex=o4-mini=o4-mini');
          FModels.Add('codex=gpt-4o=gpt-4o');
        end;
      end;
  end;
  // Restore the last used model for the active backend/provider. Items hold the
  // display form "provider/modelID (name)"; FModels holds raw entries and they
  // stay index-aligned so FindModelEntry/ParseModelEntry resolve selections.
  FComboModel.Enabled := FModels.Count > 0;
  for I := 0 to FModels.Count - 1 do
    FComboModel.Items.Add(FormatModelDisplay(FModels[I]));
  FComboModel.ItemIndex := -1;
  RestoreSelectedModel;
  if FComboModel.ItemIndex < 0 then
  begin
    FComboModel.ItemIndex := 0;
    ComboModelChange(nil);
  end;
end;

function TCnDelphiCodeChatForm.MatchesModelEntry(const Entry, Prov, Mid: string): Boolean;
var
  EProv, EMid: string;
begin
  ParseModelEntry(Entry, EProv, EMid);
  Result := (EProv = Prov) and (EMid = Mid);
end;

function TCnDelphiCodeChatForm.FormatModelDisplay(const Entry: string): string;
var
  Prov, Mid, MName: string;
  P1, P2: Integer;
begin
  P1 := Pos('=', Entry);
  P2 := PosEx('=', Entry, P1 + 1);
  if (P1 <= 0) or (P2 <= 0) then
  begin
    Result := Entry;
    Exit;
  end;
  Prov := Copy(Entry, 1, P1 - 1);
  Mid := Copy(Entry, P1 + 1, P2 - P1 - 1);
  MName := Copy(Entry, P2 + 1, MaxInt);
  Result := Prov + '/' + Mid + ' (' + MName + ')';
end;

procedure TCnDelphiCodeChatForm.RestoreSelectedModel;
var
  I: Integer;
  Raw, SelProv, SelID: string;
  Entry, LastEntry: string;
begin
  // Re-select the last used model for the current backend. The in-form
  // FLastModelByBackend is authoritative (updated on every ComboModelChange),
  // so switching backend and back restores each backend's exact last choice
  // even though CnCLIConfig.ModelProvider/ModelID are global and hold whatever
  // backend was selected last. When the form has no in-memory entry yet (e.g.
  // first startup), fall back to the persisted per-backend map in the config.
  FComboModel.ItemIndex := -1;

  LastEntry := FLastModelByBackend[FOrchestrator.Backend];
  if LastEntry <> '' then
  begin
    // LastEntry is "provider=modelID" (no display name); split on the single '='
    // then match against the dropdown by comparing the parsed provider/modelID
    // of each raw entry (the full raw entry also holds a display name, so exact
    // string compare would fail).
    Raw := LastEntry;
    SelProv := '';
    SelID := '';
    if Pos('=', Raw) > 0 then
    begin
      SelProv := Copy(Raw, 1, Pos('=', Raw) - 1);
      SelID := Copy(Raw, Pos('=', Raw) + 1, MaxInt);
    end;
    if (SelProv <> '') and (SelID <> '') then
      for I := 0 to FComboModel.Items.Count - 1 do
      begin
        Entry := FindModelEntry(FComboModel.Items[I]);
        if (Entry = '') then Continue;
        if MatchesModelEntry(Entry, SelProv, SelID) then
        begin
          FComboModel.ItemIndex := I;
          Break;
        end;
      end;
  end;

  // Fallback: no in-form memory (fresh start) — resolve the saved model from
  // the persisted per-backend map. opencode's provider is a provider id; for
  // claude/codex it is the backend label itself.
  if FComboModel.ItemIndex < 0 then
  begin
    SelProv := FOrchestrator.ModelProvider;
    SelID := FOrchestrator.ModelID;
    if SelProv = '' then SelProv := CnCLIConfig.ModelProvider;
    if SelProv = '' then
      case FOrchestrator.Backend of
        cbClaude: SelProv := 'claude';
        cbCodex: SelProv := 'codex';
      end;
    if SelID = '' then SelID := CnCLIConfig.GetModel(FOrchestrator.Backend, SelProv);
    for I := 0 to FComboModel.Items.Count - 1 do
    begin
      Raw := FindModelEntry(FComboModel.Items[I]);
      if (Raw = '') then Continue;
      if MatchesModelEntry(Raw, SelProv, SelID) then
      begin
        FComboModel.ItemIndex := I;
        Break;
      end;
    end;
  end;
end;

procedure TCnDelphiCodeChatForm.ApplyConfig;
begin
  // Synchronize the persisted backend selection into the combobox and orchestrator
  case CnCLIConfig.SelectedBackend of
    cbOpenCode:
      begin
        FComboCLI.ItemIndex := 0;
        FOrchestrator.Backend := cbOpenCode;
      end;
    cbClaude:
      begin
        FComboCLI.ItemIndex := 1;
        FOrchestrator.Backend := cbClaude;
      end;
    cbCodex:
      begin
        FComboCLI.ItemIndex := 2;
        FOrchestrator.Backend := cbCodex;
      end;
  end;
  // Restore the persisted model override so the orchestrator sends it even
  // before the dropdown finishes loading.
  FOrchestrator.ModelProvider := CnCLIConfig.ModelProvider;
  FOrchestrator.ModelID := CnCLIConfig.ModelID;
  // Seed the in-form per-backend memory from the persisted model map so a fresh
  // start also restores each backend's last model (the global ModelProvider/
  // ModelID only hold the very last selection, not per-backend).
  SeedLastModelMemory;
end;

// Seed FLastModelByBackend from the persisted per-backend model map. The map
// keys are "backend.provider" -> modelID (see TCnCLIConfig.SetModel). Store the
// "provider=modelID" pair under the matching backend so a fresh start restores
// each backend's last model independently of the global ModelProvider/ModelID.
procedure TCnDelphiCodeChatForm.SeedLastModelMemory;
var
  I: Integer;
  Key, Prov, Mid, BackendPrefix: string;
  Saved: TStringList;
begin
  Saved := TStringList.Create;
  try
    CnCLIConfig.GetSavedModels(Saved);
    for I := 0 to Saved.Count - 1 do
    begin
      Key := Saved.Names[I];            // "backend.provider"
      Mid := Saved.ValueFromIndex[I];   // modelID
      if Pos('.', Key) = 0 then Continue;
      BackendPrefix := Copy(Key, 1, Pos('.', Key) - 1);
      Prov := Copy(Key, Pos('.', Key) + 1, MaxInt);
      if BackendPrefix = 'opencode' then
        FLastModelByBackend[cbOpenCode] := Prov + '=' + Mid
      else if BackendPrefix = 'claude' then
        FLastModelByBackend[cbClaude] := Prov + '=' + Mid
      else if BackendPrefix = 'codex' then
        FLastModelByBackend[cbCodex] := Prov + '=' + Mid;
    end;
  finally
    Saved.Free;
  end;
end;

procedure TCnDelphiCodeChatForm.DoAppendMessage(const AText: string; AIsDelta, AIsReasoning: Boolean;
  const AReasoningId: string);
begin
  // todo: marker -> the text is a JSON todos array (opencode todowrite tool).
  // Render it as a checkbox list rather than a chat bubble. See
  // HandleOpenCodeTodo in CnDelphiCodeCLI for the wire format.
  if Copy(AReasoningId, 1, 5) = 'todo:' then
  begin
    AppendTodos(AText);
    Exit;
  end;
  // tool: marker -> the text is a compact tool-use description
  // "name|status|title|key=value;..." (opencode GenericTool chip). Render it
  // as a small tool row instead of a chat bubble. See JsonExtractToolUses.
  if Copy(AReasoningId, 1, 5) = 'tool:' then
  begin
    AppendToolUse(AText);
    Exit;
  end;
  if AIsReasoning then
  begin
    if FChatReady then
      SetChatStatus('Thinking...', 'busy');
    AppendThinking(AText, AIsDelta, AReasoningId);
  end
  else
    // For non-reasoning text, AReasoningId doubles as the stream id so a new
    // agentMessage item starts a fresh bubble instead of overwriting the last one.
    AppendMessage('assistant', AText, AIsDelta, True, '', '', AReasoningId);
end;

procedure TCnDelphiCodeChatForm.DoEnableSend;
begin
  FBtnSend.Caption := 'Send';
  FBtnSend.Enabled := True;
  FSending := False;
  // Reflect the final state in the status bar: cancelled / error are red, a
  // successful turn returns to Ready (green).
  if FChatReady then
  begin
    if FWasCancelled then
      SetChatStatus('Cancelled', 'error')
    else if not FSuccessBuffer then
      SetChatStatus('Error', 'error')
    else
      SetChatStatus('Ready');
  end;
  // The turn is done, so the attachments that were consumed by SendPrompt can
  // now be freed and the thumbnails removed for the next request.
  while FAttachmentList.Count > 0 do
  begin
    TCnImageAttachment(FAttachmentList[0]).Free;
    FAttachmentList.Delete(0);
  end;
  while FAttachPanel.ControlCount > 0 do
    FAttachPanel.Controls[FAttachPanel.ControlCount - 1].Free;
  FAttachPanel.Visible := False;
  if FSuccessBuffer then
  begin
    // The streamed assistant reply is already rendered in the page bubble (via
    // the deltas), so we only persist the final complete text to history here.
    // Persist any thinking (reasoning) before the answer so the history shows
    // the model's thought process too.
    if FLastReasoning <> '' then
      SaveHistoryMessage('thinking', FLastReasoning);
    if FTextBuffer <> '' then
      SaveHistoryMessage('assistant', FTextBuffer);
  end
  else if FWasCancelled then
    AppendMessage('assistant', '*Request cancelled.*', False, False)
  else
    AppendMessage('assistant', '*Error: Failed to get response from CLI.*', False, False);
end;

procedure TCnDelphiCodeChatForm.OnPromptProgress(const Text: string; IsDelta, IsReasoning: Boolean;
  const ReasoningId: string);
begin
  // Keep the accumulated reasoning text so it can be persisted to history when
  // the turn completes. Streaming backends send deltas (append); polling
  // backends resend the whole snapshot (replace).
  if IsReasoning then
  begin
    if IsDelta then
      FLastReasoning := FLastReasoning + Text
    else
      FLastReasoning := Text;
  end;
  // Pass the values explicitly to DoAppendMessage instead of sharing fields.
  // The poll loop can queue a reasoning update and a text update back-to-back;
  // if DoAppendMessage read shared fields it could act on the wrong value.
  TThread.Queue(nil, TThreadProcedure(procedure begin DoAppendMessage(Text, IsDelta, IsReasoning, ReasoningId); end));
end;

procedure TCnDelphiCodeChatForm.OnPromptComplete(const Response: string; Success: Boolean);
begin
  FSuccessBuffer := Success;
  FTextBuffer := Response;
  TThread.Queue(nil, DoEnableSend);
end;

procedure TCnDelphiCodeChatForm.WMMove(var aMessage: TWMMove);
begin
  inherited;
  if (FWVBrowser <> nil) then
    FWVBrowser.NotifyParentWindowPositionChanged;
end;

procedure TCnDelphiCodeChatForm.WMMoving(var aMessage: TMessage);
begin
  inherited;
  if (FWVBrowser <> nil) then
    FWVBrowser.NotifyParentWindowPositionChanged;
end;

procedure TCnDelphiCodeChatForm.WMSize(var aMessage: TWMSize);
begin
  inherited;
  if (FWVWindowParent <> nil) then
  begin
    FWVWindowParent.UpdateSize;
    if (FWVBrowser <> nil) then
      FWVBrowser.NotifyParentWindowPositionChanged;
  end;
end;

initialization
  GlobalWebView2Loader := TWVLoader.Create(nil);
  GlobalWebView2Loader.UserDataFolder := ExtractFileDir(GetModuleName(HInstance)) + '\WebView2Cache';
  GlobalWebView2Loader.StartWebView2;

finalization
  FreeAndNil(GlobalWebView2Loader);

{$ENDIF CNWIZARDS_CNDELPHICODEWIZARD}

end.
