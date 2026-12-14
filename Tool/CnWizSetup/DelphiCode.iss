; DelphiCode IDE Wizards - Inno Setup script
; Registers the per-Delphi wizard DLL directly in each installed IDE's HKCU
; Experts key (no loader bridge). Each DLL is compiled with the matching IDE
; version so it links that IDE's designide package.
; Only the latest sub-version of each major version is shipped.

#define AppName "DelphiCode"
#define AppVersion "1.0"
#define AppPublisher "DelphiCode"
#define AppURL "https://www.flashavconverter.com"

[Setup]
AppId={{8D5C2A47-2E4A-4F9E-9C36-B2A1F76D9B10}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
AppPublisherURL={#AppURL}
AppSupportURL={#AppURL}
AppUpdatesURL={#AppURL}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
OutputDir=..\..\Install
OutputBaseFilename=DelphiCodeSetup_{#AppVersion}
SetupIconFile=..\..\Source\DelphiCode\delphicode_setup.ico
; Experts keys are per-user, no admin required.
PrivilegesRequired=lowest
SolidCompression=yes
WizardStyle=modern
ArchitecturesInstallIn64BitMode=x64compatible
ArchitecturesAllowed=x64compatible
DisableProgramGroupPage=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "german"; MessagesFile: "compiler:Languages\German.isl"
Name: "french"; MessagesFile: "compiler:Languages\French.isl"
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Components]
; One entry per supported Delphi major version (latest sub-version only).
; The registry entries below only run for the versions the user selects.
Name: "delphi10s"; Description: "RAD Studio 10 Seattle (BDS 17.0)"; Types: full compact custom; Flags: checkablealone
Name: "delphi101b"; Description: "RAD Studio 10.1 Berlin (BDS 18.0)"; Types: full compact custom; Flags: checkablealone
Name: "delphi102t"; Description: "RAD Studio 10.2 Tokyo (BDS 19.0)"; Types: full compact custom; Flags: checkablealone
Name: "delphi103r"; Description: "RAD Studio 10.3 Rio (BDS 20.0)"; Types: full compact custom; Flags: checkablealone
Name: "delphi104s"; Description: "RAD Studio 10.4 Sydney (BDS 21.0)"; Types: full compact custom; Flags: checkablealone
Name: "delphi120a"; Description: "RAD Studio 12 Athens (BDS 23.0)"; Types: full compact custom; Flags: checkablealone
Name: "delphi130f"; Description: "RAD Studio 13 Florence (BDS 37.0)"; Types: full compact custom; Flags: checkablealone

[Types]
Name: "full"; Description: "All Delphi versions"
Name: "compact"; Description: "Delphi 12/13 only"
Name: "custom"; Description: "Custom"; Flags: iscustom

[Files]
; Per-Delphi wizard DLLs (each compiled with the matching IDE version)
Source: "..\..\Bin\DelphiCode_D10S.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\Bin\DelphiCode_D101B.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\Bin\DelphiCode_D102T.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\Bin\DelphiCode_D103R.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\Bin\DelphiCode_D104S.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\Bin\DelphiCode_D120A.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\Bin\DelphiCode_D130F.dll"; DestDir: "{app}"; Flags: ignoreversion
; 64-bit wizard DLLs (for the 64-bit IDE builds of 12/13)
Source: "..\..\Bin\DelphiCode_D120A64.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\..\Bin\DelphiCode_D130F64.dll"; DestDir: "{app}"; Flags: ignoreversion
; WebView2 loader used by the chat panel at runtime
Source: "..\..\Bin\WebView2Loader.dll"; DestDir: "{app}"; Flags: ignoreversion
; Resource directories
Source: "..\..\Bin\Data\*"; DestDir: "{app}\Data"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\Bin\Lang\*"; DestDir: "{app}\Lang"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\..\Bin\Icons\*"; DestDir: "{app}\Icons"; Flags: ignoreversion recursesubdirs createallsubdirs
; MCP proxy (stdio-to-HTTP bridge) used by the Register MCP Server button and
; by opencode/claude/codex MCP client registration
Source: "..\..\Tool\DelphiMCPProxy\delphi-mcp-proxy.cmd"; DestDir: "{app}\Tool\DelphiMCPProxy"; Flags: ignoreversion
Source: "..\..\Tool\DelphiMCPProxy\delphi-mcp-proxy.js"; DestDir: "{app}\Tool\DelphiMCPProxy"; Flags: ignoreversion
Source: "..\..\Tool\DelphiMCPProxy\delphi-mcp-proxy.ps1"; DestDir: "{app}\Tool\DelphiMCPProxy"; Flags: ignoreversion
Source: "..\..\Tool\DelphiMCPProxy\delphi-mcp-config.jsonc"; DestDir: "{app}\Tool\DelphiMCPProxy"; Flags: ignoreversion

[Registry]
; Register the wizard DLL directly in each selected IDE's Experts key.
; Value name = DLL name without extension, data = full path to the DLL.
; uninsdeletevalue removes it on uninstall.
Root: HKCU; Subkey: "Software\Embarcadero\BDS\17.0\Experts"; ValueType: string; ValueName: "DelphiCode_D10S"; ValueData: "{app}\DelphiCode_D10S.dll"; Components: delphi10s; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Embarcadero\BDS\18.0\Experts"; ValueType: string; ValueName: "DelphiCode_D101B"; ValueData: "{app}\DelphiCode_D101B.dll"; Components: delphi101b; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Embarcadero\BDS\19.0\Experts"; ValueType: string; ValueName: "DelphiCode_D102T"; ValueData: "{app}\DelphiCode_D102T.dll"; Components: delphi102t; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Embarcadero\BDS\20.0\Experts"; ValueType: string; ValueName: "DelphiCode_D103R"; ValueData: "{app}\DelphiCode_D103R.dll"; Components: delphi103r; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Embarcadero\BDS\21.0\Experts"; ValueType: string; ValueName: "DelphiCode_D104S"; ValueData: "{app}\DelphiCode_D104S.dll"; Components: delphi104s; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Embarcadero\BDS\23.0\Experts"; ValueType: string; ValueName: "DelphiCode_D120A"; ValueData: "{app}\DelphiCode_D120A.dll"; Components: delphi120a; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Embarcadero\BDS\37.0\Experts"; ValueType: string; ValueName: "DelphiCode_D130F"; ValueData: "{app}\DelphiCode_D130F.dll"; Components: delphi130f; Flags: uninsdeletevalue
; 64-bit IDE variants: the 64-bit IDE build of 12/13 reads "Experts x64"
Root: HKCU; Subkey: "Software\Embarcadero\BDS\23.0\Experts x64"; ValueType: string; ValueName: "DelphiCode_D120A64"; ValueData: "{app}\DelphiCode_D120A64.dll"; Components: delphi120a; Check: IsWin64; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Embarcadero\BDS\37.0\Experts x64"; ValueType: string; ValueName: "DelphiCode_D130F64"; ValueData: "{app}\DelphiCode_D130F64.dll"; Components: delphi130f; Check: IsWin64; Flags: uninsdeletevalue

[Run]
; Install the WebView2 Evergreen Runtime for BOTH 32-bit and 64-bit. The 32-bit
; wizard DLLs (DelphiCode_D1x.dll) run inside the 32-bit IDE and need the 32-bit
; runtime; the 64-bit DLLs (DelphiCode_D120A64/D130F64) run inside the 64-bit IDE
; and need the 64-bit runtime. Each [Run] entry only fires when its corresponding
; runtime is missing (Check: not IsWebView2Runtime*Installed). skipifdoesntexist
; keeps the entry harmless if the user declined the download.
Filename: "{tmp}\MicrosoftEdgeWebview2Setup_x86.exe"; Parameters: "/silent /install"; StatusMsg: "Installing WebView2 Runtime (32-bit)..."; Flags: skipifdoesntexist; Check: not IsWebView2Runtime32Installed
Filename: "{tmp}\MicrosoftEdgeWebview2Setup_x64.exe"; Parameters: "/silent /install"; StatusMsg: "Installing WebView2 Runtime (64-bit)..."; Flags: skipifdoesntexist; Check: IsWin64 and not IsWebView2Runtime64Installed

[Code]
// Evergreen standalone installers: x86 builds the 32-bit runtime, x64 the
// 64-bit runtime. A 64-bit OS needs BOTH (the 32-bit IDE DLL cannot use the
// 64-bit runtime and vice versa).
const
  WV2_CLIENT_ID = '{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}';
  WV2_BOOTSTRAP_URL_X86 = 'https://go.microsoft.com/fwlink/p/?LinkId=2124701';
  WV2_BOOTSTRAP_URL_X64 = 'https://go.microsoft.com/fwlink/p/?LinkId=2124703';

var
  WV2DownloadPage: TOutputProgressWizardPage;

// True while the Delphi IDE (bds.exe) is running. The wizard DLLs are loaded
// into the IDE and locked while bds.exe is alive, so installation must wait
// until the IDE is closed or the file copy fails.
function IsBdsRunning: Boolean;
var
  FSWbemLocator: Variant;
  FWMIService: Variant;
  FWbemObjectSet: Variant;
begin
  Result := False;
  try
    FSWbemLocator := CreateOleObject('WbemScripting.SWbemLocator');
    FWMIService := FSWbemLocator.ConnectServer('', 'root\CIMV2');
    FWbemObjectSet := FWMIService.ExecQuery(
      'SELECT Name FROM Win32_Process WHERE Name = ''bds.exe''');
    Result := (FWbemObjectSet.Count > 0);
  except
    Result := False;
  end;
end;

// The Evergreen runtime registers itself under EdgeUpdate\Clients with a
// "pv" value. The runtime is per-architecture: the 32-bit runtime registers in
// the 32-bit registry view (WOW6432Node), the 64-bit runtime in the 64-bit
// view. The installer must ensure BOTH are present because we ship 32-bit and
// 64-bit wizard DLLs (32-bit Delphi IDE and 64-bit Delphi IDE). Use explicit
// HKLM32/HKLM64 so the check is not affected by the installer's own bitness.
function IsWebView2Runtime32Installed: Boolean;
var
  Ver: string;
begin
  Result := False;
  if RegQueryStringValue(HKLM32, 'Software\Microsoft\EdgeUpdate\Clients\' + WV2_CLIENT_ID, 'pv', Ver) then
    Result := Ver <> '';
  if not Result then
    if RegQueryStringValue(HKCU, 'Software\Microsoft\EdgeUpdate\Clients\' + WV2_CLIENT_ID, 'pv', Ver) then
      Result := Ver <> '';
end;

function IsWebView2Runtime64Installed: Boolean;
var
  Ver: string;
begin
  Result := False;
  if RegQueryStringValue(HKLM64, 'Software\Microsoft\EdgeUpdate\Clients\' + WV2_CLIENT_ID, 'pv', Ver) then
    Result := Ver <> '';
  if not Result then
    if RegQueryStringValue(HKCU, 'Software\Microsoft\EdgeUpdate\Clients\' + WV2_CLIENT_ID, 'pv', Ver) then
      Result := Ver <> '';
end;

// Download the official Evergreen bootstrappers into {tmp} before install
// starts; the [Run] entries run them only when the matching runtime is missing.
procedure DownloadWebView2Bootstrap;
begin
  // 32-bit runtime: needed by every wizard DLL (all DelphiCode_D1x.dll are 32-bit).
  if not IsWebView2Runtime32Installed then
  begin
    if MsgBox('The 32-bit Microsoft WebView2 Runtime is required for the DelphiCode chat panel, ' +
              'but it was not found. Download and install it now?',
              mbConfirmation, MB_YESNO) = IDYES then
    begin
      try
        WV2DownloadPage := CreateOutputProgressPage('Downloading WebView2 Runtime (32-bit)',
          'Downloading the 32-bit Microsoft WebView2 Runtime installer...');
        WV2DownloadPage.Show;
        try
          WV2DownloadPage.SetText('Contacting Microsoft download servers...', '');
          DownloadTemporaryFile(WV2_BOOTSTRAP_URL_X86, 'MicrosoftEdgeWebview2Setup_x86.exe', '', nil);
          WV2DownloadPage.SetText('Download finished.', '');
        finally
          WV2DownloadPage.Hide;
        end;
      except
        MsgBox('The 32-bit WebView2 Runtime could not be downloaded automatically. ' +
               'Please install it manually from: ' + WV2_BOOTSTRAP_URL_X86,
               mbError, MB_OK);
      end;
    end;
  end;
  // 64-bit runtime: only meaningful on a 64-bit OS and only needed for the 64-bit
  // IDE DLLs. Checking IsWin64 avoids offering it on a 32-bit OS.
  if IsWin64 and not IsWebView2Runtime64Installed then
  begin
    if MsgBox('The 64-bit Microsoft WebView2 Runtime is required for the DelphiCode chat panel in 64-bit Delphi, ' +
              'but it was not found. Download and install it now?',
              mbConfirmation, MB_YESNO) = IDYES then
    begin
      try
        WV2DownloadPage := CreateOutputProgressPage('Downloading WebView2 Runtime (64-bit)',
          'Downloading the 64-bit Microsoft WebView2 Runtime installer...');
        WV2DownloadPage.Show;
        try
          WV2DownloadPage.SetText('Contacting Microsoft download servers...', '');
          DownloadTemporaryFile(WV2_BOOTSTRAP_URL_X64, 'MicrosoftEdgeWebview2Setup_x64.exe', '', nil);
          WV2DownloadPage.SetText('Download finished.', '');
        finally
          WV2DownloadPage.Hide;
        end;
      except
        MsgBox('The 64-bit WebView2 Runtime could not be downloaded automatically. ' +
               'Please install it manually from: ' + WV2_BOOTSTRAP_URL_X64,
               mbError, MB_OK);
      end;
    end;
  end;
end;

// Refuse to start the installation while the Delphi IDE is running: the wizard
// DLLs are locked by bds.exe, so the copy would fail. Prompt until the user
// closes the IDE or aborts the install.
function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if CurPageID <> wpReady then Exit;
  while IsBdsRunning do
  begin
    if MsgBox('The Delphi IDE (bds.exe) is currently running.' + #13#10 +
      'Please close Delphi before continuing the installation.' + #13#10 + #13#10 +
      'Click "Retry" after closing Delphi, or "Cancel" to abort the installation.',
      mbError, MB_RETRYCANCEL) = IDCANCEL then
    begin
      Result := False;
      Exit;
    end;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssInstall then
    DownloadWebView2Bootstrap;
end;
