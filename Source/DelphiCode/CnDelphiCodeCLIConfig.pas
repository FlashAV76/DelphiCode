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

unit CnDelphiCodeCLIConfig;

{$I DelphiCode.inc}

{$IFDEF CNWIZARDS_CNDELPHICODEWIZARD}

interface

uses
  Windows, SysUtils, Classes, IniFiles, System.JSON, StrUtils;

type
  TCnCLIBackend = (cbOpenCode, cbClaude, cbCodex);

  TCnCLIInfo = record
    Name: string;
    DisplayName: string;
    ExePath: string;
    Available: Boolean;
  end;

  TCnCLIConfig = class
  private
    FSelectedBackend: TCnCLIBackend;
    FModelProvider: string;
    FModelID: string;
    FModelMap: TStringList;
    FOpenCodePath: string;
    FClaudePath: string;
    FCodexPath: string;
    FConfigPath: string;
    procedure DetectCLIs;
    function FindOnPath(const ExeName: string): string;
    function GetConfigFilePath: string;
    procedure GetMCPProxyPath(out ProxyPath: string);
    function MergeJSONConfig(const ConfigPath, SectionKey, SectionValue: string): Boolean;
    function JsonExtractString(const Json, Key: string): string;
    procedure ParseModelMap(const Json: string);
    function BuildModelMapJSON: string;
    function ModelKey(const Backend: TCnCLIBackend; const Provider: string): string;
    function BackendKeyStr(const Backend: TCnCLIBackend): string;
    function RunCommand(const CmdLine: string; out ExitCode: Integer): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    procedure LoadSettings(Ini: TCustomIniFile);
    procedure SaveSettings(Ini: TCustomIniFile);
    function GetCLIInfo(Backend: TCnCLIBackend): TCnCLIInfo;
    function RegisterMCPWithCurrentCLI: Boolean;
    function IsMCPRegistered(Backend: TCnCLIBackend): Boolean;
    function GetModel(const Backend: TCnCLIBackend; const Provider: string): string;
    procedure SetModel(const Backend: TCnCLIBackend; const Provider, ModelID: string);
    // Fill AMap with every persisted per-backend model as "backend.provider=modelID"
    // so the chat form can restore each backend's last selection independently of
    // the global ModelProvider/ModelID fields (which only hold the last pick).
    procedure GetSavedModels(AMap: TStrings);
    function GetModelForProvider(const Provider: string): string;
    procedure SetModelForProvider(const Provider, ModelID: string);
    property SelectedBackend: TCnCLIBackend read FSelectedBackend write FSelectedBackend;
    property ModelProvider: string read FModelProvider write FModelProvider;
    property ModelID: string read FModelID write FModelID;
    property OpenCodePath: string read FOpenCodePath;
    property ClaudePath: string read FClaudePath;
    property CodexPath: string read FCodexPath;
  end;

function CnCLIConfig: TCnCLIConfig;

implementation

uses
  CnWizConsts, CnDelphiCodeMCPLogger;

var
  GlobalCLIConfig: TCnCLIConfig = nil;

function CnCLIConfig: TCnCLIConfig;
begin
  if GlobalCLIConfig = nil then
    GlobalCLIConfig := TCnCLIConfig.Create;
  Result := GlobalCLIConfig;
end;

{ TCnCLIConfig }

constructor TCnCLIConfig.Create;
begin
  inherited Create;
  FSelectedBackend := cbOpenCode;
  FConfigPath := GetConfigFilePath;
  FModelMap := TStringList.Create;
  DetectCLIs;
end;

destructor TCnCLIConfig.Destroy;
begin
  FModelMap.Free;
  inherited Destroy;
end;

function TCnCLIConfig.GetConfigFilePath: string;
var
  AppDataDir: string;
begin
  AppDataDir := GetEnvironmentVariable('LOCALAPPDATA');
  if AppDataDir = '' then
    AppDataDir := GetEnvironmentVariable('APPDATA');
  Result := IncludeTrailingPathDelimiter(AppDataDir) + 'DelphiCode';
  ForceDirectories(Result);
  Result := Result + '\cli-config.json';
end;

function TCnCLIConfig.FindOnPath(const ExeName: string): string;
var
  PathVar: string;
  P, StartPos: Integer;
  PathStr: string;
  FullPath: string;
  UserProfile, AppData, LocalAppData: string;
begin
  Result := '';
  PathVar := GetEnvironmentVariable('PATH') + ';';
  P := 1;
  while P <= Length(PathVar) do
  begin
    StartPos := P;
    while (P <= Length(PathVar)) and (PathVar[P] <> ';') do
      Inc(P);
    PathStr := Trim(Copy(PathVar, StartPos, P - StartPos));
    if PathStr <> '' then
    begin
      FullPath := IncludeTrailingPathDelimiter(PathStr) + ExeName;
      if FileExists(FullPath) then
        Exit(FullPath);
    end;
    Inc(P);
  end;

  UserProfile := GetEnvironmentVariable('USERPROFILE');
  AppData := GetEnvironmentVariable('APPDATA');
  LocalAppData := GetEnvironmentVariable('LOCALAPPDATA');

  // opencode specific locations
  if SameText(ExeName, 'opencode') or SameText(ExeName, 'opencode.cmd') then
  begin
    FullPath := IncludeTrailingPathDelimiter(LocalAppData)
      + 'Programs\opencode\opencode.cmd';
    if FileExists(FullPath) then
    begin
      Result := FullPath;
      Exit;
    end;
    FullPath := IncludeTrailingPathDelimiter(AppData)
      + 'npm\opencode.cmd';
    if FileExists(FullPath) then
    begin
      Result := FullPath;
      Exit;
    end;
    FullPath := IncludeTrailingPathDelimiter(AppData)
      + 'npm\node_modules\opencode-ai\bin\opencode.exe';
    if FileExists(FullPath) then
    begin
      Result := FullPath;
      Exit;
    end;
  end;

  // claude specific locations
  if SameText(ExeName, 'claude') then
  begin
    FullPath := IncludeTrailingPathDelimiter(LocalAppData)
      + 'Microsoft\WinGet\Packages\Anthropic.ClaudeCode_Microsoft.Winget.Source_8wekyb3d8bbwe\claude.exe';
    if FileExists(FullPath) then
    begin
      Result := FullPath;
      Exit;
    end;
    FullPath := IncludeTrailingPathDelimiter(AppData) + 'npm\claude.exe';
    if FileExists(FullPath) then
    begin
      Result := FullPath;
      Exit;
    end;
    FullPath := IncludeTrailingPathDelimiter(UserProfile)
      + 'AppData\Roaming\npm\claude.exe';
    if FileExists(FullPath) then
    begin
      Result := FullPath;
      Exit;
    end;
  end;

  // codex specific locations
  if SameText(ExeName, 'codex') then
  begin
    FullPath := IncludeTrailingPathDelimiter(UserProfile) + '\.codex\codex.exe';
    if FileExists(FullPath) then
    begin
      Result := FullPath;
      Exit;
    end;
    FullPath := IncludeTrailingPathDelimiter(UserProfile) + '\.codex\codex';
    if FileExists(FullPath) then
    begin
      Result := FullPath;
      Exit;
    end;
    FullPath := IncludeTrailingPathDelimiter(LocalAppData)
      + 'OpenAI\Codex\bin\codex.exe';
    if FileExists(FullPath) then
    begin
      Result := FullPath;
      Exit;
    end;
    FullPath := IncludeTrailingPathDelimiter(LocalAppData)
      + 'Programs\OpenAI\Codex\bin\codex.exe';
    if FileExists(FullPath) then
    begin
      Result := FullPath;
      Exit;
    end;
    FullPath := IncludeTrailingPathDelimiter(AppData)
      + 'Python\Scripts\codex.exe';
    if FileExists(FullPath) then
    begin
      Result := FullPath;
      Exit;
    end;
    FullPath := IncludeTrailingPathDelimiter(AppData) + 'npm\codex.exe';
    if FileExists(FullPath) then
    begin
      Result := FullPath;
      Exit;
    end;
  end;
end;

procedure TCnCLIConfig.DetectCLIs;
begin
  FOpenCodePath := FindOnPath('opencode.cmd');
  if FOpenCodePath = '' then
    FOpenCodePath := FindOnPath('opencode');
  FClaudePath := FindOnPath('claude');
  FCodexPath := FindOnPath('codex');
end;

procedure TCnCLIConfig.GetMCPProxyPath(out ProxyPath: string);
var
  ModuleName: array[0..MAX_PATH - 1] of Char;
  ModuleDir: string;
begin
  ProxyPath := '';
  GetModuleFileName(HInstance, ModuleName, MAX_PATH);
  ModuleDir := ExtractFilePath(ModuleName);

  // Installed layout ({app}\Tool\DelphiMCPProxy\...) is the first check: the
  // DLL lives directly in the install dir and the installer ships the proxy
  // alongside it, so the "..\Tool" relative forms below would never match.
  ProxyPath := ExpandFileName(ModuleDir + 'Tool\DelphiMCPProxy\delphi-mcp-proxy.cmd');
  if FileExists(ProxyPath) then Exit;
  ProxyPath := ExpandFileName(ModuleDir + '..\Tool\DelphiMCPProxy\delphi-mcp-proxy.cmd');
  if FileExists(ProxyPath) then Exit;
  ProxyPath := ExpandFileName(ModuleDir + '..\..\Tool\DelphiMCPProxy\delphi-mcp-proxy.cmd');
  if FileExists(ProxyPath) then Exit;
  ProxyPath := ExtractFilePath(ParamStr(0)) + 'Tool\DelphiMCPProxy\delphi-mcp-proxy.cmd';
  if FileExists(ProxyPath) then Exit;
  ProxyPath := ExpandFileName(ExtractFilePath(ParamStr(0))
    + '..\Tool\DelphiMCPProxy\delphi-mcp-proxy.cmd');
end;

{ StripJSONComments: Remove JSONC-style comments (// line and /* block */) from text.
  opencode's opencode.jsonc is JSON with comments, which TJSONObject cannot parse.
  This simple scanner respects string literals so that "http://..." inside strings
  is not mangled. }
function StripJSONComments(const S: string): string;
var
  I, Len: Integer;
  InString: Boolean;
begin
  Result := '';
  InString := False;
  Len := Length(S);
  I := 1;
  while I <= Len do
  begin
    if InString then
    begin
      Result := Result + S[I];
      // Handle escape sequences: skip next char so \" inside a string is kept
      if S[I] = '\' then
      begin
        if I < Len then
        begin
          Result := Result + S[I + 1];
          Inc(I);
        end;
      end
      else if S[I] = '"' then
        InString := False;
      Inc(I);
    end
    else
    begin
      // Line comment: // to end of line
      if (S[I] = '/') and (I < Len) and (S[I + 1] = '/') then
      begin
        while (I <= Len) and (S[I] <> #10) and (S[I] <> #13) do
          Inc(I);
      end
      // Block comment: /* ... */
      else if (S[I] = '/') and (I < Len) and (S[I + 1] = '*') then
      begin
        Inc(I, 2);
        while (I < Len) and not ((S[I] = '*') and (S[I + 1] = '/')) do
          Inc(I);
        if I < Len then
          Inc(I, 2);
      end
      else
      begin
        if S[I] = '"' then
          InString := True;
        Result := Result + S[I];
        Inc(I);
      end;
    end;
  end;
end;

function TCnCLIConfig.GetCLIInfo(Backend: TCnCLIBackend): TCnCLIInfo;
begin
  case Backend of
    cbOpenCode:
      begin
        Result.Name := 'opencode';
        Result.DisplayName := 'OpenCode';
        Result.ExePath := FOpenCodePath;
        Result.Available := FOpenCodePath <> '';
      end;
    cbClaude:
      begin
        Result.Name := 'claude';
        Result.DisplayName := 'Claude';
        Result.ExePath := FClaudePath;
        Result.Available := FClaudePath <> '';
      end;
    cbCodex:
      begin
        Result.Name := 'codex';
        Result.DisplayName := 'Codex';
        Result.ExePath := FCodexPath;
        Result.Available := FCodexPath <> '';
      end;
  end;
end;

procedure TCnCLIConfig.LoadSettings(Ini: TCustomIniFile);
var
  Lines: TStringList;
  Content: string;
begin
  if not FileExists(FConfigPath) then
    Exit;
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(FConfigPath);
    Content := Lines.Text;
  finally
    Lines.Free;
  end;
  if Pos('"selectedBackend": "opencode"', Content) > 0 then
    FSelectedBackend := cbOpenCode
  else if Pos('"selectedBackend": "claude"', Content) > 0 then
    FSelectedBackend := cbClaude
  else if Pos('"selectedBackend": "codex"', Content) > 0 then
    FSelectedBackend := cbCodex;
  // Optional per-provider model overrides (mainly opencode). Format in the JSON:
  // "models": {"nvidia": "microsoft/phi-4-multimodal-instruct", "opencode-go": "..."}
  // Also keep reading the old single "model" form for backward compatibility.
  ParseModelMap(Content);
  if Pos('"model"', Content) > 0 then
  begin
    if Pos('"provider"', Content) > 0 then
      FModelProvider := JsonExtractString(Content, 'provider');
    if Pos('"id"', Content) > 0 then
      FModelID := JsonExtractString(Content, 'id');
  end;
end;

procedure TCnCLIConfig.ParseModelMap(const Json: string);
var
  Key: string;
  P, Q: Integer;
begin
  // Find the "models": {...} object and pull each "provider":"modelID" pair.
  FModelMap.Clear;
  P := Pos('"models"', Json);
  if P <= 0 then Exit;
  P := Pos('{', Json, P);
  if P <= 0 then Exit;
  Inc(P);
  while P < Length(Json) do
  begin
    while (P <= Length(Json)) and (Json[P] in [' ', #9, #13, #10, ',', '{', '}']) do Inc(P);
    if P > Length(Json) then Break;
    if Json[P] <> '"' then Break;
    Inc(P);
    Q := P;
    while (Q <= Length(Json)) and (Json[Q] <> '"') do Inc(Q);
    Key := Copy(Json, P, Q - P);
    P := PosEx(':', Json, Q);
    if P <= 0 then Break;
    Inc(P);
    while (P <= Length(Json)) and (Json[P] in [' ', #9, #13, #10]) do Inc(P);
    if (P > Length(Json)) or (Json[P] <> '"') then Break;
    Inc(P);
    Q := P;
    while (Q <= Length(Json)) and (Json[Q] <> '"') do Inc(Q);
    FModelMap.Add(Key + '=' + Copy(Json, P, Q - P));
    P := Q + 1;
  end;
end;

function TCnCLIConfig.BuildModelMapJSON: string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to FModelMap.Count - 1 do
  begin
    if Result <> '' then Result := Result + ',';
    Result := Result + '  "' + FModelMap.Names[I] + '": "' + FModelMap.ValueFromIndex[I] + '"';
  end;
end;

function TCnCLIConfig.BackendKeyStr(const Backend: TCnCLIBackend): string;
begin
  case Backend of
    cbOpenCode: Result := 'opencode';
    cbClaude: Result := 'claude';
    cbCodex: Result := 'codex';
  end;
end;

function TCnCLIConfig.ModelKey(const Backend: TCnCLIBackend; const Provider: string): string;
begin
  // Models are stored per backend so opencode/claude/codex never mix. For
  // opencode the provider is the opencode provider id; for claude/codex the
  // "provider" is a fixed per-backend label.
  Result := BackendKeyStr(Backend) + '.' + Provider;
end;

function TCnCLIConfig.GetModel(const Backend: TCnCLIBackend; const Provider: string): string;
begin
  Result := FModelMap.Values[ModelKey(Backend, Provider)];
end;

procedure TCnCLIConfig.SetModel(const Backend: TCnCLIBackend; const Provider, ModelID: string);
var
  Key: string;
begin
  if (Provider = '') or (ModelID = '') then Exit;
  Key := ModelKey(Backend, Provider);
  if FModelMap.IndexOfName(Key) >= 0 then
    FModelMap.Values[Key] := ModelID
  else
    FModelMap.Add(Key + '=' + ModelID);
end;

function TCnCLIConfig.GetModelForProvider(const Provider: string): string;
begin
  // Backward-compatible accessor using the currently selected backend.
  Result := GetModel(FSelectedBackend, Provider);
end;

procedure TCnCLIConfig.GetSavedModels(AMap: TStrings);
var
  I: Integer;
begin
  // Expose the persisted per-backend model map. FModelMap entries are
  // "backend.provider=modelID" (see ModelKey); copy them verbatim so the chat
  // form can re-select each backend's last model on startup/switch.
  if AMap = nil then Exit;
  AMap.Clear;
  for I := 0 to FModelMap.Count - 1 do
    AMap.Add(FModelMap[I]);
end;

procedure TCnCLIConfig.SetModelForProvider(const Provider, ModelID: string);
begin
  SetModel(FSelectedBackend, Provider, ModelID);
end;

procedure TCnCLIConfig.SaveSettings(Ini: TCustomIniFile);
var
  BackendStr: string;
  Lines: TStringList;
begin
  case FSelectedBackend of
    cbOpenCode: BackendStr := 'opencode';
    cbClaude: BackendStr := 'claude';
    cbCodex: BackendStr := 'codex';
  end;
  Lines := TStringList.Create;
  try
    Lines.Add('{');
    Lines.Add('  "selectedBackend": "' + BackendStr + '"');
    // Persist the per-provider model map (provider -> modelID) so the dropdown
    // re-selects the last used model for each provider on the next start.
    if FModelMap.Count > 0 then
    begin
      Lines.Add('  ,"models": {');
      Lines.Add(BuildModelMapJSON);
      Lines.Add('  }');
    end;
    // Legacy single model fields (kept for older readers / debugging).
    if (FModelProvider <> '') and (FModelID <> '') then
    begin
      Lines.Add('  ,"model": {"provider": "' + FModelProvider + '", "id": "' + FModelID + '"}');
    end;
    Lines.Add('}');
    Lines.SaveToFile(FConfigPath);
  finally
    Lines.Free;
  end;
end;

function TCnCLIConfig.JsonExtractString(const Json, Key: string): string;
var
  SearchKey: string;
  P, Q: Integer;
begin
  Result := '';
  SearchKey := '"' + Key + '":';
  P := Pos(SearchKey, Json);
  if P <= 0 then Exit;
  Inc(P, Length(SearchKey));
  while (P <= Length(Json)) and (Json[P] in [' ', #9, #13, #10]) do Inc(P);
  if (P <= Length(Json)) and (Json[P] = '"') then
  begin
    Inc(P);
    Q := P;
    while (Q <= Length(Json)) and (Json[Q] <> '"') do Inc(Q);
    if Q <= Length(Json) then
      Result := Copy(Json, P, Q - P);
  end;
end;

function TCnCLIConfig.MergeJSONConfig(const ConfigPath, SectionKey,
  SectionValue: string): Boolean;
var
  SL: TStringList;
  Root: TJSONObject;
  ParentObj: TJSONObject;
  ValueObj: TJSONObject;
  RawText: string;
begin
  Result := False;
  ForceDirectories(ExtractFilePath(ConfigPath));

  Root := nil;
  if FileExists(ConfigPath) then
  begin
    SL := TStringList.Create;
    try
      SL.LoadFromFile(ConfigPath);
      RawText := SL.Text;
    finally
      SL.Free;
    end;
    // opencode's config is JSONC (JSON with // or /* */ comments) which
    // TJSONObject.ParseJSONValue does not understand. Strip comments first and
    // swallow any parse exception (corrupt or empty file) by falling back to a
    // fresh empty object, so the caller never sees a crash.
    try
      Root := TJSONObject.ParseJSONValue(StripJSONComments(RawText)) as TJSONObject;
    except
      Root := nil;
    end;
  end;

  if Root = nil then
    Root := TJSONObject.Create;

  try
    if Root.GetValue(SectionKey) is TJSONObject then
      ParentObj := Root.GetValue(SectionKey) as TJSONObject
    else
    begin
      ParentObj := TJSONObject.Create;
      Root.AddPair(SectionKey, ParentObj);
    end;

    if ParentObj.GetValue('delphi-code') is TJSONObject then
      ParentObj.RemovePair('delphi-code').Free;

    ValueObj := TJSONObject.ParseJSONValue(SectionValue) as TJSONObject;
    if ValueObj <> nil then
    begin
      ParentObj.AddPair('delphi-code', ValueObj);

      SL := TStringList.Create;
      try
{$IF CompilerVersion >= 36.0}
        SL.Text := Root.Format(2);
{$ELSE}
        SL.Text := Root.ToJSON;
{$IFEND}
        SL.SaveToFile(ConfigPath);
        Result := True;
      finally
        SL.Free;
      end;
    end;
  finally
    Root.Free;
  end;
end;

function TCnCLIConfig.RunCommand(const CmdLine: string; out ExitCode: Integer): Boolean;
var
  StartupInfo: TStartupInfo;
  ProcessInfo: TProcessInformation;
begin
  Result := False;
  ExitCode := -1;
  FillChar(StartupInfo, SizeOf(StartupInfo), 0);
  StartupInfo.cb := SizeOf(StartupInfo);
  StartupInfo.dwFlags := STARTF_USESHOWWINDOW;
  StartupInfo.wShowWindow := SW_HIDE;
  if CreateProcess(nil, PChar(CmdLine), nil, nil, False,
    CREATE_NO_WINDOW, nil, nil, StartupInfo, ProcessInfo) then
  begin
    CloseHandle(ProcessInfo.hThread);
    WaitForSingleObject(ProcessInfo.hProcess, INFINITE);
    GetExitCodeProcess(ProcessInfo.hProcess, Cardinal(ExitCode));
    CloseHandle(ProcessInfo.hProcess);
    Result := True;
  end;
end;

function TCnCLIConfig.RegisterMCPWithCurrentCLI: Boolean;
var
  MCPProxyPath: string;
  ConfigDir: string;
  ConfigPath: string;
  NewConfig: string;
  ProxyEscaped: string;
  SL: TStringList;
  CmdLine: string;
  ExitCode: Integer;
begin
  Result := False;

  GetMCPProxyPath(MCPProxyPath);
  if not FileExists(MCPProxyPath) then
    Exit;

  // The proxy path contains backslashes (Windows). When embedding it into a JSON
  // string via MergeJSONConfig, a single backslash is an invalid JSON escape and
  // makes TJSONObject.ParseJSONValue return nil, so the config is never written.
  // Escape the path for JSON before building the config fragments.
  ProxyEscaped := StringReplace(MCPProxyPath, '\', '\\', [rfReplaceAll]);

  case FSelectedBackend of
    cbOpenCode:
      begin
        ConfigDir := IncludeTrailingPathDelimiter(
          GetEnvironmentVariable('USERPROFILE')) + '.config\opencode';
        ForceDirectories(ConfigDir);
        ConfigPath := ConfigDir + '\opencode.jsonc';
        NewConfig :=
          '{'#13#10 +
          '  "enabled": true,'#13#10 +
          '  "type": "local",'#13#10 +
          '  "command": ["cmd", "/c", "' + ProxyEscaped + '"],'#13#10 +
          '  "timeout": 15000'#13#10 +
          '}';
        // Propagate the merge result so a write failure is not hidden
        Result := MergeJSONConfig(ConfigPath, 'mcp', NewConfig);
      end;
    cbClaude:
      begin
        // Claude Code has a native `claude mcp add` command (like codex). Use it
        // so the entry lands in the exact schema claude expects (type stdio,
        // command/args); hand-writing ~/.claude.json risks missing fields. The
        // .cmd proxy is launched via cmd /c because claude spawns MCP commands
        // with Node spawn (no shell), and a bare .cmd would ENOENT.
        // `mcp add` fails with exit 1 "already exists" if the server was added
        // before, so remove it first (ignore the result) then add.
        if FClaudePath <> '' then
        begin
          CmdLine := Format('"%s" mcp remove delphi-code', [FClaudePath]);
          CnMCPLogger.Log('Register Claude MCP (remove): %s', [CmdLine]);
          RunCommand(CmdLine, ExitCode);
          CmdLine := Format('"%s" mcp add --scope user delphi-code -- cmd /c "%s"',
            [FClaudePath, MCPProxyPath]);
          CnMCPLogger.Log('Register Claude MCP: %s', [CmdLine]);
          if RunCommand(CmdLine, ExitCode) and (ExitCode = 0) then
            Result := True;
        end;
      end;
    cbCodex:
      begin
        // Codex CLI has a native command to register stdio MCP servers. Using
        // `codex mcp add` is more reliable than hand-writing config.toml, which
        // must match the exact schema (command/args) Codex expects.
        if FCodexPath <> '' then
        begin
          CmdLine := Format('"%s" mcp add delphi-code -- cmd /c "%s"',
            [FCodexPath, MCPProxyPath]);
          CnMCPLogger.Log('Register Codex MCP: %s', [CmdLine]);
          if RunCommand(CmdLine, ExitCode) and (ExitCode = 0) then
            Result := True;
        end;
      end;
  end;
end;

function TCnCLIConfig.IsMCPRegistered(Backend: TCnCLIBackend): Boolean;
var
  ConfigDir, ConfigPath: string;
  SL: TStringList;
  Content: string;
begin
  Result := False;
  case Backend of
    cbOpenCode:
      begin
        ConfigDir := IncludeTrailingPathDelimiter(
          GetEnvironmentVariable('USERPROFILE')) + '.config\opencode';
        ConfigPath := ConfigDir + '\opencode.jsonc';
        if FileExists(ConfigPath) then
        begin
          SL := TStringList.Create;
          try
            SL.LoadFromFile(ConfigPath);
            Content := SL.Text;
          finally
            SL.Free;
          end;
          Result := Pos('delphi-code', Content) > 0;
        end;
      end;
    cbClaude:
      begin
        ConfigPath := IncludeTrailingPathDelimiter(
          GetEnvironmentVariable('USERPROFILE')) + '.claude.json';
        if FileExists(ConfigPath) then
        begin
          SL := TStringList.Create;
          try
            SL.LoadFromFile(ConfigPath);
            Content := SL.Text;
          finally
            SL.Free;
          end;
          Result := (Pos('mcpServers', Content) > 0) and (Pos('delphi-code', Content) > 0);
        end;
      end;
    cbCodex:
      begin
        ConfigPath := IncludeTrailingPathDelimiter(
          GetEnvironmentVariable('USERPROFILE')) + '.codex\config.toml';
        if FileExists(ConfigPath) then
        begin
          SL := TStringList.Create;
          try
            SL.LoadFromFile(ConfigPath);
            Content := SL.Text;
          finally
            SL.Free;
          end;
          Result := Pos('delphi-code', Content) > 0;
        end;
      end;
  end;
end;

{$ENDIF}

end.
