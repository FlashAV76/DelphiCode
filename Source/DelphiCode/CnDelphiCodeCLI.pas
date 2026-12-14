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

unit CnDelphiCodeCLI;

{$I DelphiCode.inc}

{$IFDEF CNWIZARDS_CNDELPHICODEWIZARD}

interface

uses
  Windows, SysUtils, Classes, WinSock2,
  CnDelphiCodeCLIConfig, CnDelphiCodeQuestionFrm, CnDelphiCodeMCPLogger;

type
  HINTERNET = Pointer;
  INTERNET_PORT = Word;
  PLPWideChar = ^PWideChar;

  TWinHttpOpen = function(pwszUserAgent: PWideChar; dwAccessType: DWORD;
    pwszProxyName: PWideChar; pwszProxyBypass: PWideChar;
    dwFlags: DWORD): HINTERNET; stdcall;

  TWinHttpConnect = function(hSession: HINTERNET; pswzServerName: PWideChar;
    nServerPort: INTERNET_PORT; dwReserved: DWORD): HINTERNET; stdcall;

  TWinHttpOpenRequest = function(hConnect: HINTERNET; pwszVerb: PWideChar;
    pwszObjectName: PWideChar; pwszVersion: PWideChar;
    pwszReferrer: PWideChar; ppwszAcceptTypes: PLPWideChar;
    dwFlags: DWORD): HINTERNET; stdcall;

  TWinHttpSendRequest = function(hRequest: HINTERNET;
    pwszHeaders: PWideChar; dwHeadersLength: DWORD;
    lpOptional: Pointer; dwOptionalLength: DWORD;
    dwTotalLength: DWORD; dwContext: DWORD_PTR): BOOL; stdcall;

  TWinHttpReceiveResponse = function(hRequest: HINTERNET;
    lpReserved: Pointer): BOOL; stdcall;

  TWinHttpReadData = function(hRequest: HINTERNET; lpBuffer: Pointer;
    dwNumberOfBytesToRead: DWORD; lpdwNumberOfBytesRead: PDWORD): BOOL; stdcall;

  TWinHttpCloseHandle = function(hInternet: HINTERNET): BOOL; stdcall;

  TCnPromptProgress = reference to procedure(const Text: string; IsDelta: Boolean; IsReasoning: Boolean;
    const ReasoningId: string = '');
  TCnPromptComplete = reference to procedure(const Response: string; Success: Boolean);

  TCnImageAttachment = class
  public
    FilePath: string;
    Base64: string;
    MimeType: string;
    DisplayName: string;
    constructor Create(const AFilePath, ABase64, AMimeType, ADisplayName: string);
  end;

  TCnCLIOrchestrator = class
  private
    FBackend: TCnCLIBackend;
    FModelProvider: string;
    FModelID: string;
    FServerProcess: THandle;
    FPort: Integer;
    FCancelled: Boolean;
    FWinHttpModule: HMODULE;
    FWinHttpOpen: TWinHttpOpen;
    FWinHttpConnect: TWinHttpConnect;
    FWinHttpOpenRequest: TWinHttpOpenRequest;
    FWinHttpSendRequest: TWinHttpSendRequest;
    FWinHttpReceiveResponse: TWinHttpReceiveResponse;
    FWinHttpReadData: TWinHttpReadData;
    FWinHttpCloseHandle: TWinHttpCloseHandle;
    FProjectPath: string;
    FReasoningShownMap: TStringList;
    FDiffShownMap: TStringList;
    // Dedup map for forwarded opencode tool-use chips (name|status|title|args).
    // The poll loop re-extracts tool parts every second; only forward each
    // distinct tool call once so the UI does not duplicate chips.
    FToolShownMap: TStringList;
    // Fingerprint of the last forwarded opencode todo list. The poll loop
    // re-fetches GET /session/{id}/todo each second; only forward when the JSON
    // changed so the UI does not re-render an identical list every poll.
    FLastTodoFingerprint: string;
    // Claude backend
    FClaudeSessionId: string;
    // Pipe handle claude reads its stdin from. Set while a claude -p process is
    // running so question answers can be written back mid-stream.
    FClaudeStdInWrite: THandle;
    // Set once a plain-text question has been surfaced for this turn, so the
    // accumulating assistant text does not pop the dialog repeatedly.
    FClaudeQuestionHandled: Boolean;
    // Timestamp (GetTickCount) of the last stream-json line parsed from claude.
    // The worker loop uses it to detect that claude has gone QUIET (no new
    // output for a couple of seconds) while the accumulated turn ends with a
    // question mark: with the interview-style system prompt claude asks a
    // plain-text question and then STOPS waiting for the answer on stdin. That
    // quiet-wait is the reliable signal that the question dialog must pop —
    // the old inline heuristic (short turn + ASCII '?') missed long questions
    // or replies ending in the full-width '？' (U+FF1F), leaving the request
    // hung forever and FSending stuck so later sends were silently cancelled.
    FClaudeLastLineTick: DWORD;
    // True when the most recent stream-json line was an assistant TEXT content
    // item (as opposed to thinking / tool_use / a user tool_use_result). The
    // quiet-wait question detection only fires when this is set: a long-running
    // tool (e.g. compile) produces a multi-second gap with no output, and if a
    // sentence right before the tool call ended in '?' we must NOT pop the
    // dialog. Only a trailing assistant text line signals claude is waiting on
    // the question, not that it is mid-tool.
    FClaudeLastWasText: Boolean;
    // Claude task list accumulator: maps task id -> content/status. claude's
    // TaskCreate/TaskUpdate tools return {"task":{id,subject}} results; we
    // accumulate them and forward as a todo:claude list after each update.
    FClaudeTasks: TStringList; // "id=content|status" entries
    // Codex backend
    FCodexProcess: THandle;
    FCodexPort: Integer;
    FCodexWSocket: TSocket;
    FCodexThreadId: string;
    FNextJsonRpcId: Integer;
    procedure HandleClaudeQuestion(const QuestionText: string);
    procedure HandleClaudeToolUse(const ToolUseJson: string;
      OnProgress: TCnPromptProgress);
    procedure HandleClaudeTodoResult(const ToolUseResultJson: string;
      OnProgress: TCnPromptProgress);
    function LoadWinHttp: Boolean;
    procedure QueueOnProgress(OnProgress: TCnPromptProgress; const Text: string;
      IsDelta, IsReasoning: Boolean; const ReasoningId: string);
    function HttpRequest(const Method, URL, Body: string; out Response: string): Boolean;
    function GetProjectPath: string;
    function GetWorkingDir: string;
    procedure SetProjectPath(const Value: string);
    function EnsureOpenCodeServer: Boolean;
    procedure OpenCodeReadSSE(const SessionId: string;
      OnProgress: TCnPromptProgress; var DoneFlag: Boolean);
    procedure HandleOpenCodeQuestion(const RequestJson: string);
    procedure HandleOpenCodeTodo(const TodosJson: string;
      OnProgress: TCnPromptProgress);
    procedure PollOpenCodeTodos(const SessionId: string;
      OnProgress: TCnPromptProgress);
    procedure PollOpenCodeQuestions(const SessionId: string);
    function BuildQuestionReplyBody(const Answers: TCnAnswerList): string;
    procedure DoOpenCodeSendPrompt(const Prompt: string;
      OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
      Images: TList = nil);
    function OpenCodeSendPrompt(const Prompt: string;
      OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
      Images: TList = nil): Boolean;
    function ClaudeSendPrompt(const Prompt: string;
      OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
      Images: TList = nil): Boolean;
    function ClaudeSendPromptWorker(const Prompt: string;
      OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
      Images: TList = nil): Boolean;
    function CodexSendPrompt(const Prompt: string;
      OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
      Images: TList = nil): Boolean;
    function CodexSendPromptWorker(const Prompt: string;
      OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
      Images: TList = nil): Boolean;
    function BuildCodexContentDiff(const AFileName, AContent, AKind: string): string;
    // WebSocket helpers
    function WebSocketConnect(const Host: string; Port: Integer): TSocket;
    function WebSocketSendText(Sock: TSocket; const Text: string): Boolean;
    function WebSocketReceiveText(Sock: TSocket; out Text: string; TimeoutMs: Integer): Boolean;
    function WebSocketReadBytes(Sock: TSocket; Dest: Pointer; Need, TimeoutMs: Integer): Boolean;
    function WebSocketClose(Sock: TSocket): Boolean;
    // Codex helpers
    function EnsureCodexServer: Boolean;
    procedure EnsureCodexConfig;
    procedure HandleCodexToolUse(const ItemJson: string;
      OnProgress: TCnPromptProgress);
    function CodexSendJsonRpc(const Method: string; const Params: string;
      out ResultStr: string): Boolean;
    function CodexSendJsonRpcEx(const Method, Params: string;
      out ResultStr: string; ExpectNotifications: Boolean): Boolean;
    function CodexSendJsonRpcNotification(const Method: string;
      const Params: string): Boolean;
    function CodexReadResponse(var Msg: string; TimeoutMs: Integer): Boolean;
    procedure HandleCodexUserInputRequest(const RequestJson: string);
    // Claude helper
    function FindClaudeExe: string;
    function FindCodexExe: string;
    function FindFreePort(Start: Integer): Integer;
    function JsonGetString(const Json, Key: string): string;
    function JsonGetFloat(const Json, Key: string): Double;
    function JsonExtractAssistantText(const MessagesJson: string): string;
    function JsonExtractReasoningText(const MessagesJson: string): string;
    procedure JsonExtractReasoningParts(const MessagesJson: string; ALines: TStrings);
    procedure JsonExtractToolDiffs(const MessagesJson: string; ALines: TStrings);
    procedure JsonExtractToolUses(const MessagesJson: string; ALines: TStrings);
    procedure ClaudeProcessLine(const JsonLine: string;
      OnProgress: TCnPromptProgress; var FullResponse: string;
      var TurnFailed, DoneFlag: Boolean);
    function ClaudeTextEndsWithQuestion(const S: string): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    function SendPrompt(const Prompt: string;
      OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
      Images: TList = nil): Boolean;
    procedure Cancel;
    procedure StopServer;
    procedure NotifyProjectChanged;
    function LoadOpenCodeModels(AModels: TStrings): Boolean;
    function LoadCodexModels(AModels: TStrings): Boolean;
    function LoadClaudeModels(AModels: TStrings): Boolean;
    property Backend: TCnCLIBackend read FBackend write FBackend;
    property ProjectPath: string read GetProjectPath write SetProjectPath;
    property ModelProvider: string read FModelProvider write FModelProvider;
    property ModelID: string read FModelID write FModelID;
  end;

function CnCLIOrchestrator: TCnCLIOrchestrator;

implementation

uses
  CnWizConsts,
  StrUtils,
  System.IOUtils,
  System.JSON,
  System.NetEncoding,
  CnDelphiCodeMCPTools;

const
  WINHTTP_ACCESS_TYPE_DEFAULT_PROXY = 0;
  WINHTTP_FLAG_SECURE = $00800000;
  INTERNET_DEFAULT_HTTP_PORT = 80;
  INTERNET_DEFAULT_HTTPS_PORT = 443;

  // Interview-style system prompt appended to claude (ONLY the claude backend).
  // claude's AskUserQuestion tool is TUI-only and auto-denied in -p mode, so we
  // make claude ASK questions in plain text with an option list and WAIT for
  // the user instead of answering its own question. Verified in Python against
  // claude 2.1.168: a rules-style role prompt makes the model output a question
  // + numbered options and stop, and resume after the injected answer. (The
  // mimo-v2.5 proxy model used here is not always compliant - some runs the
  // model answers its own question - so the wizard's detector also tolerates
  // that: a short turn ending in '?' triggers the dialog, and the injected
  // answer overrides any guessed one on the next turn.)
  cClaudeInterviewPrompt =
    'RULES FOR ASKING THE USER:'#13#10 +
    '1. You are a coding agent working WITH the user interactively.'#13#10 +
    '2. The user answers your questions. You must NEVER answer a question you ' +
    'asked to the user.'#13#10 +
    '3. When you need a decision or preference from the user, write a question ' +
    'ending with ''?''. Do not provide your own answer.'#13#10 +
    '4. Example: ''Which approach do you prefer?'#13#10 + '1. Option A'#13#10 +
    '2. Option B'''#13#10 +
    '5. Stop after the question and wait. The user will respond on the next input.';

  // Option-description separators claude may use after an option label:
  // "1. Blue — Calming", "1. Red - Energetic", "1. Red: bold". The label ends
  // at the first of these. Check longest first so " — " beats " - ".
  cClaudeOptionSep: array[0..3] of string = (' — ', ' – ', ' - ', ': ');

var
  GlobalCLIOrchestrator: TCnCLIOrchestrator = nil;

function CnCLIOrchestrator: TCnCLIOrchestrator;
begin
  if GlobalCLIOrchestrator = nil then
    GlobalCLIOrchestrator := TCnCLIOrchestrator.Create;
  Result := GlobalCLIOrchestrator;
end;

{ EscapeCmdLineArg: Escape a string for embedding into a CreateProcess command line.
  Under the Windows command line parsing rules (CommandLineToArgvW), backslashes
  followed by a quote inside a quoted argument must be escaped, otherwise prompt
  text that contains backslashes (Windows paths, Pascal string literals) breaks
  the argument parsing. Do a conservative escape: double every backslash first,
  then escape every double quote. }
function EscapeCmdLineArg(const S: string): string;
begin
  Result := StringReplace(S, '\', '\\', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '\"', [rfReplaceAll]);
end;

{ GetSessionFinishReason: Extract the finish reason from the last assistant message }
function GetSessionFinishReason(const MessagesJson: string): string;
var
  Val: TJSONValue;
  MsgArray: TJSONArray;
  I, J: Integer;
  MsgObj, InfoObj, PartObj: TJSONObject;
  PartsArray: TJSONArray;
begin
  Result := '';
  Val := TJSONObject.ParseJSONValue(MessagesJson);
  if Val = nil then Exit;
  try
    if not (Val is TJSONArray) then Exit;
    MsgArray := TJSONArray(Val);
    for I := MsgArray.Count - 1 downto 0 do
    begin
      if not (MsgArray.Items[I] is TJSONObject) then Continue;
      MsgObj := TJSONObject(MsgArray.Items[I]);
      if MsgObj.GetValue('info') = nil then Continue;
      if not (MsgObj.GetValue('info') is TJSONObject) then Continue;
      InfoObj := TJSONObject(MsgObj.GetValue('info'));
      if InfoObj.GetValue('role') = nil then Continue;
      if InfoObj.GetValue('role').Value <> 'assistant' then Continue;

      if MsgObj.GetValue('parts') = nil then Break;
      if not (MsgObj.GetValue('parts') is TJSONArray) then Break;
      PartsArray := TJSONArray(MsgObj.GetValue('parts'));
      for J := PartsArray.Count - 1 downto 0 do
      begin
        if not (PartsArray.Items[J] is TJSONObject) then Continue;
        PartObj := TJSONObject(PartsArray.Items[J]);
        if PartObj.GetValue('type') = nil then Continue;
        if PartObj.GetValue('type').Value <> 'step-finish' then Continue;
        if PartObj.GetValue('reason') <> nil then
          Result := PartObj.GetValue('reason').Value;
        Exit;
      end;
      Break;
    end;
  finally
    Val.Free;
  end;
end;

{ TCnImageAttachment }

constructor TCnImageAttachment.Create(const AFilePath, ABase64, AMimeType, ADisplayName: string);
begin
  FilePath := AFilePath;
  Base64 := ABase64;
  MimeType := AMimeType;
  DisplayName := ADisplayName;
end;

{ TCnCLIOrchestrator }

constructor TCnCLIOrchestrator.Create;
begin
  inherited Create;
  FServerProcess := 0;
  FPort := 0;
  FCancelled := False;
  FWinHttpModule := 0;
  FBackend := cbOpenCode;
  FClaudeSessionId := '';
  FClaudeStdInWrite := 0;
  FClaudeQuestionHandled := False;
  FClaudeLastLineTick := 0;
  FClaudeLastWasText := False;
  FClaudeTasks := TStringList.Create;
  FCodexProcess := 0;
  FCodexPort := 0;
  FCodexWSocket := INVALID_SOCKET;
  FCodexThreadId := '';
  FNextJsonRpcId := 1;
  FReasoningShownMap := TStringList.Create;
  FDiffShownMap := TStringList.Create;
  FToolShownMap := TStringList.Create;
  FLastTodoFingerprint := '';
end;

destructor TCnCLIOrchestrator.Destroy;
begin
  FReasoningShownMap.Free;
  FDiffShownMap.Free;
  FToolShownMap.Free;
  FClaudeTasks.Free;
  StopServer;
  WebSocketClose(FCodexWSocket);
  if FCodexProcess <> 0 then
  begin
    TerminateProcess(FCodexProcess, 0);
    WaitForSingleObject(FCodexProcess, 5000);
    CloseHandle(FCodexProcess);
  end;
  if FWinHttpModule <> 0 then
    FreeLibrary(FWinHttpModule);
  inherited;
end;

procedure TCnCLIOrchestrator.QueueOnProgress(OnProgress: TCnPromptProgress; const Text: string;
  IsDelta, IsReasoning: Boolean; const ReasoningId: string);
begin
  TThread.Queue(nil, procedure
    begin
      if Assigned(OnProgress) then
        OnProgress(Text, IsDelta, IsReasoning, ReasoningId);
    end);
end;

function TCnCLIOrchestrator.LoadWinHttp: Boolean;
begin
  if FWinHttpModule <> 0 then
  begin
    Result := Assigned(FWinHttpOpen);
    Exit;
  end;
  Result := False;
  FWinHttpModule := LoadLibrary('Winhttp.dll');
  if FWinHttpModule <> 0 then
  begin
    @FWinHttpOpen := GetProcAddress(FWinHttpModule, 'WinHttpOpen');
    @FWinHttpConnect := GetProcAddress(FWinHttpModule, 'WinHttpConnect');
    @FWinHttpOpenRequest := GetProcAddress(FWinHttpModule, 'WinHttpOpenRequest');
    @FWinHttpSendRequest := GetProcAddress(FWinHttpModule, 'WinHttpSendRequest');
    @FWinHttpReceiveResponse := GetProcAddress(FWinHttpModule, 'WinHttpReceiveResponse');
    @FWinHttpReadData := GetProcAddress(FWinHttpModule, 'WinHttpReadData');
    @FWinHttpCloseHandle := GetProcAddress(FWinHttpModule, 'WinHttpCloseHandle');
    Result := Assigned(FWinHttpOpen);
  end;
end;

function TCnCLIOrchestrator.HttpRequest(const Method, URL, Body: string; out Response: string): Boolean;
var
  hSession, hConnect, hRequest: HINTERNET;
  Host, Path: string;
  Port: INTERNET_PORT;
  P: Integer;
  Buffer: array[0..4095] of Byte;
  BytesRead: DWORD;
  ResponseStream: TMemoryStream;
  Header: string;
  RawResponse: UTF8String;
  RequestBody: UTF8String;
begin
  Result := False;
  Response := '';
  if not LoadWinHttp then Exit;

  // Use OutputDebugString for reliable logging (doesn't depend on log file)
  OutputDebugString(PChar(Format('[DelphiCode] >> %s %s', [Method, URL])));
  if Body <> '' then
    OutputDebugString(PChar(Format('[DelphiCode] >> Body: %s', [Copy(Body, 1, 500)])));
  CnMCPLogger.Log('>> %s %s', [Method, URL]);
  if Body <> '' then
    CnMCPLogger.Log('>> Body: %s', [Body]);

  Host := URL;
  Port := INTERNET_DEFAULT_HTTP_PORT;
  if Copy(Host, 1, 8) = 'https://' then
  begin
    Delete(Host, 1, 8);
    Port := INTERNET_DEFAULT_HTTPS_PORT;
  end
  else if Copy(Host, 1, 7) = 'http://' then
  begin
    Delete(Host, 1, 7);
    Port := INTERNET_DEFAULT_HTTP_PORT;
  end;

  P := Pos('/', Host);
  if P > 0 then
  begin
    Path := Copy(Host, P, MaxInt);
    Host := Copy(Host, 1, P - 1);
  end
  else
    Path := '/';

  // Extract port number from host:port
  P := Pos(':', Host);
  if P > 0 then
  begin
    Port := StrToIntDef(Copy(Host, P + 1, MaxInt), INTERNET_DEFAULT_HTTP_PORT);
    Host := Copy(Host, 1, P - 1);
  end;

  hSession := FWinHttpOpen(PWideChar(WideString('DelphiCodeCLI')),
    WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, nil, nil, 0);
  if not Assigned(hSession) then
  begin
    CnMCPLogger.Log('<< RES FAILED (WinHttpOpen)');
    Exit;
  end;

  hConnect := FWinHttpConnect(hSession, PWideChar(WideString(Host)), Port, 0);
  if not Assigned(hConnect) then
  begin
    FWinHttpCloseHandle(hSession);
    CnMCPLogger.Log('<< RES FAILED (WinHttpConnect)');
    Exit;
  end;

  if Copy(URL, 1, 8) = 'https://' then
    hRequest := FWinHttpOpenRequest(hConnect, PWideChar(WideString(Method)),
      PWideChar(WideString(Path)), nil, nil, nil, WINHTTP_FLAG_SECURE)
  else
    hRequest := FWinHttpOpenRequest(hConnect, PWideChar(WideString(Method)),
      PWideChar(WideString(Path)), nil, nil, nil, 0);
  if not Assigned(hRequest) then
  begin
    FWinHttpCloseHandle(hConnect);
    FWinHttpCloseHandle(hSession);
    Exit;
  end;

  if Body <> '' then
  begin
    Header := 'Content-Type: application/json';
    RequestBody := UTF8Encode(Body);
    FWinHttpSendRequest(hRequest, PWideChar(WideString(Header)),
      DWORD(Length(Header)), Pointer(RequestBody), DWORD(Length(RequestBody)),
      DWORD(Length(RequestBody)), 0);
  end
  else
    FWinHttpSendRequest(hRequest, nil, 0, nil, 0, 0, 0);

  if not FWinHttpReceiveResponse(hRequest, nil) then
  begin
    CnMCPLogger.Log('<< RES FAILED (server not responding)');
    FWinHttpCloseHandle(hRequest);
    FWinHttpCloseHandle(hConnect);
    FWinHttpCloseHandle(hSession);
    Exit;
  end;

  ResponseStream := TMemoryStream.Create;
  try
    repeat
      if not FWinHttpReadData(hRequest, @Buffer, SizeOf(Buffer), @BytesRead) then
        Break;
      if BytesRead > 0 then
        ResponseStream.Write(Buffer, BytesRead);
    until BytesRead = 0;

    if ResponseStream.Size > 0 then
    begin
      SetLength(RawResponse, ResponseStream.Size);
      ResponseStream.Position := 0;
      ResponseStream.Read(Pointer(RawResponse)^, ResponseStream.Size);
      Response := string(RawResponse);
      OutputDebugString(PChar(Format('[DelphiCode] << RES %d bytes', [ResponseStream.Size])));
      OutputDebugString(PChar(Format('[DelphiCode] << Body: %s', [Copy(Response, 1, 500)])));
      CnMCPLogger.Log('<< RES %d bytes', [ResponseStream.Size]);
      CnMCPLogger.Log('<< Body: %s', [Response]);
    end
    else
    begin
      Response := '';
      OutputDebugString('[DelphiCode] << RES empty (204 No Content)');
      CnMCPLogger.Log('<< RES empty (204 No Content)');
    end;
    Result := True; // HTTP request succeeded regardless of body size
  finally
    ResponseStream.Free;
  end;

  FWinHttpCloseHandle(hRequest);
  FWinHttpCloseHandle(hConnect);
  FWinHttpCloseHandle(hSession);
end;

function TCnCLIOrchestrator.FindFreePort(Start: Integer): Integer;
var
  Sock: THandle;
  Addr: TSockAddrIn;
begin
  Result := Start;
  while Result < Start + 1000 do
  begin
    Sock := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if Sock = INVALID_SOCKET then
      Exit(Start);
    Addr.sin_family := AF_INET;
    Addr.sin_port := htons(Result);
    Addr.sin_addr.S_addr := inet_addr('127.0.0.1');
    if bind(Sock, TSockAddr(Addr), SizeOf(Addr)) = 0 then
    begin
      closesocket(Sock);
      Exit;
    end;
    closesocket(Sock);
    Inc(Result);
  end;
end;

function TCnCLIOrchestrator.JsonGetFloat(const Json, Key: string): Double;
var
  Val: TJSONValue;
  Obj: TJSONObject;
begin
  Result := 0;
  Val := TJSONObject.ParseJSONValue(Json);
  if Val = nil then Exit;
  try
    if not (Val is TJSONObject) then Exit;
    Obj := TJSONObject(Val);
    if Obj.GetValue(Key) <> nil then
      Result := StrToFloatDef(Obj.GetValue(Key).Value, 0);
  finally
    Val.Free;
  end;
end;

function TCnCLIOrchestrator.JsonExtractAssistantText(const MessagesJson: string): string;
var
  Val: TJSONValue;
  MsgArray: TJSONArray;
  I, J: Integer;
  MsgObj, InfoObj, PartObj: TJSONObject;
  PartsArray: TJSONArray;
begin
  Result := '';
  Val := TJSONObject.ParseJSONValue(MessagesJson);
  if Val = nil then Exit;
  try
    if not (Val is TJSONArray) then Exit;
    MsgArray := TJSONArray(Val);
    for I := MsgArray.Count - 1 downto 0 do
    begin
      if not (MsgArray.Items[I] is TJSONObject) then Continue;
      MsgObj := TJSONObject(MsgArray.Items[I]);
      if MsgObj.GetValue('info') = nil then Continue;
      if not (MsgObj.GetValue('info') is TJSONObject) then Continue;
      InfoObj := TJSONObject(MsgObj.GetValue('info'));
      if InfoObj.GetValue('role') = nil then Continue;
      if InfoObj.GetValue('role').Value <> 'assistant' then Continue;

      if MsgObj.GetValue('parts') = nil then Continue;
      if not (MsgObj.GetValue('parts') is TJSONArray) then Continue;
      PartsArray := TJSONArray(MsgObj.GetValue('parts'));
      // Return the final assistant answer: only the "text" part. The "reasoning"
      // part (model's chain-of-thought) is separate and must not be treated as
      // the reply - previously it was returned first because it appears before
      // the final text part in the parts array, so the chat showed thinking text
      // as the answer. Reasoning is extracted separately via
      // JsonExtractReasoningText. Scan all assistant messages from the newest
      // one backwards so the final answer is found even when the newest message
      // is only a tool-call turn (which contains no text part).
      for J := 0 to PartsArray.Count - 1 do
      begin
        if not (PartsArray.Items[J] is TJSONObject) then Continue;
        PartObj := TJSONObject(PartsArray.Items[J]);
        if PartObj.GetValue('type') = nil then Continue;
        if PartObj.GetValue('type').Value = 'text' then
        begin
          if PartObj.GetValue('text') <> nil then
          begin
            Result := PartObj.GetValue('text').Value;
            Exit;
          end;
        end;
      end;
    end;
  finally
    Val.Free;
  end;
end;

(* JsonExtractReasoningParts: for each assistant message that contains reasoning,
   produce one entry "messageID=reasoningText" in ALines. This lets the UI show
   each turn's thinking as its own collapsible block (opencode keys reasoning
   parts by messageID), instead of merging every turn into a single block. *)
procedure TCnCLIOrchestrator.JsonExtractReasoningParts(const MessagesJson: string; ALines: TStrings);
var
  Val: TJSONValue;
  MsgArray: TJSONArray;
  I, J: Integer;
  MsgObj, InfoObj, PartObj: TJSONObject;
  PartsArray: TJSONArray;
  MsgId: string;
  Reasoning: string;
begin
  if ALines = nil then Exit;
  ALines.Clear;
  Val := TJSONObject.ParseJSONValue(MessagesJson);
  if Val = nil then Exit;
  try
    if not (Val is TJSONArray) then Exit;
    MsgArray := TJSONArray(Val);
    for I := 0 to MsgArray.Count - 1 do
    begin
      if not (MsgArray.Items[I] is TJSONObject) then Continue;
      MsgObj := TJSONObject(MsgArray.Items[I]);
      if MsgObj.GetValue('info') = nil then Continue;
      if not (MsgObj.GetValue('info') is TJSONObject) then Continue;
      InfoObj := TJSONObject(MsgObj.GetValue('info'));
      if InfoObj.GetValue('role') = nil then Continue;
      if InfoObj.GetValue('role').Value <> 'assistant' then Continue;
      MsgId := '';
      if InfoObj.GetValue('id') <> nil then
        MsgId := InfoObj.GetValue('id').Value;

      if MsgObj.GetValue('parts') = nil then Continue;
      if not (MsgObj.GetValue('parts') is TJSONArray) then Continue;
      PartsArray := TJSONArray(MsgObj.GetValue('parts'));
      Reasoning := '';
      for J := 0 to PartsArray.Count - 1 do
      begin
        if not (PartsArray.Items[J] is TJSONObject) then Continue;
        PartObj := TJSONObject(PartsArray.Items[J]);
        if PartObj.GetValue('type') = nil then Continue;
        if PartObj.GetValue('type').Value = 'reasoning' then
        begin
          if PartObj.GetValue('text') <> nil then
          begin
            if Reasoning <> '' then
              Reasoning := Reasoning + #13#10;
            Reasoning := Reasoning + PartObj.GetValue('text').Value;
          end;
        end;
      end;
      if (MsgId <> '') and (Reasoning <> '') then
        ALines.Add(MsgId + '=' + Reasoning);
    end;
  finally
    Val.Free;
  end;
end;

(* JsonExtractToolDiffs: scan opencode messages for tool parts (edit/write) whose
   completed state carries a git diff in state.metadata.files[].patch (or the
   flattened filediff.patch). Emits "messageID=<diff text>" per diff so the UI can
   render each file edit as its own collapsible block. *)
procedure TCnCLIOrchestrator.JsonExtractToolDiffs(const MessagesJson: string; ALines: TStrings);
var
  Val: TJSONValue;
  MsgArray: TJSONArray;
  I, J, K: Integer;
  MsgObj, PartObj, StateObj, MetaObj, FileObj: TJSONObject;
  PartsArray: TJSONArray;
  FilesArr: TJSONArray;
  MsgId, PatchText: string;
begin
  if ALines = nil then Exit;
  ALines.Clear;
  Val := TJSONObject.ParseJSONValue(MessagesJson);
  if Val = nil then Exit;
  try
    if not (Val is TJSONArray) then Exit;
    MsgArray := TJSONArray(Val);
    for I := 0 to MsgArray.Count - 1 do
    begin
      if not (MsgArray.Items[I] is TJSONObject) then Continue;
      MsgObj := TJSONObject(MsgArray.Items[I]);
      if MsgObj.GetValue('info') is TJSONObject then
      begin
        if TJSONObject(MsgObj.GetValue('info')).GetValue('id') <> nil then
          MsgId := TJSONObject(MsgObj.GetValue('info')).GetValue('id').Value;
      end
      else
        MsgId := '';
      if MsgObj.GetValue('parts') is TJSONArray then
      begin
        PartsArray := TJSONArray(MsgObj.GetValue('parts'));
        for J := 0 to PartsArray.Count - 1 do
        begin
          if not (PartsArray.Items[J] is TJSONObject) then Continue;
          PartObj := TJSONObject(PartsArray.Items[J]);
          if PartObj.GetValue('type') = nil then Continue;
          if PartObj.GetValue('type').Value <> 'tool' then Continue;
          if PartObj.GetValue('state') is TJSONObject then
          begin
            StateObj := TJSONObject(PartObj.GetValue('state'));
            if StateObj.GetValue('status') = nil then Continue;
            if StateObj.GetValue('status').Value <> 'completed' then Continue;
            if StateObj.GetValue('metadata') is TJSONObject then
            begin
              MetaObj := TJSONObject(StateObj.GetValue('metadata'));
              // flattened filediff.patch (edit) OR files[] array of FileDiff.Info
              if MetaObj.GetValue('filediff') is TJSONObject then
              begin
                if TJSONObject(MetaObj.GetValue('filediff')).GetValue('patch') <> nil then
                begin
                  PatchText := TJSONObject(MetaObj.GetValue('filediff')).GetValue('patch').Value;
                  if PatchText <> '' then
                    ALines.Add(MsgId + '=' + PatchText);
                end;
              end;
              if MetaObj.GetValue('files') is TJSONArray then
              begin
                FilesArr := TJSONArray(MetaObj.GetValue('files'));
                for K := 0 to FilesArr.Count - 1 do
                begin
                  if not (FilesArr.Items[K] is TJSONObject) then Continue;
                  FileObj := TJSONObject(FilesArr.Items[K]);
                  if FileObj.GetValue('patch') <> nil then
                  begin
                    PatchText := FileObj.GetValue('patch').Value;
                    if PatchText <> '' then
                      ALines.Add(MsgId + '=' + PatchText);
                  end;
                end;
              end;
            end;
          end;
        end;
      end;
    end;
  finally
    Val.Free;
  end;
end;

procedure TCnCLIOrchestrator.JsonExtractToolUses(const MessagesJson: string; ALines: TStrings);
var
  Val: TJSONValue;
  MsgArray: TJSONArray;
  I, J: Integer;
  MsgObj, PartObj, StateObj, InputObj: TJSONObject;
  PartsArray: TJSONArray;
  MsgId, ToolName, Status, Title: string;
  InputVal: TJSONValue;
  Pair: TJSONPair;
  Entry, Key, ValueStr: string;
begin
  // Extract tool-use parts from opencode's session messages for the UI. Each
  // assistant message may contain parts with type=="tool":
  //   {"id":"prt_...","type":"tool","callID":"call_...","tool":"read",
  //    "state":{"status":"completed|pending|running|error",
  //             "input":{"filePath":"...","limit":5},"output":"...",
  //             "title":"AGENTS.md","metadata":{...}}}
  // For each tool part we emit one line "messageID=name|status|title|k1=v1;..."
  // which the chat panel renders as a small tool-use chip (matching opencode's
  // GenericTool: name + file/path title + a few key=value args).
  if ALines = nil then Exit;
  ALines.Clear;
  Val := TJSONObject.ParseJSONValue(MessagesJson);
  if Val = nil then Exit;
  try
    if not (Val is TJSONArray) then Exit;
    MsgArray := TJSONArray(Val);
    for I := 0 to MsgArray.Count - 1 do
    begin
      if not (MsgArray.Items[I] is TJSONObject) then Continue;
      MsgObj := TJSONObject(MsgArray.Items[I]);
      if (MsgObj.GetValue('info') is TJSONObject) and
         (TJSONObject(MsgObj.GetValue('info')).GetValue('id') <> nil) then
        MsgId := TJSONObject(MsgObj.GetValue('info')).GetValue('id').Value
      else
        MsgId := '';
      if not (MsgObj.GetValue('parts') is TJSONArray) then Continue;
      PartsArray := TJSONArray(MsgObj.GetValue('parts'));
      for J := 0 to PartsArray.Count - 1 do
      begin
        if not (PartsArray.Items[J] is TJSONObject) then Continue;
        PartObj := TJSONObject(PartsArray.Items[J]);
        if (PartObj.GetValue('type') = nil) or
           (PartObj.GetValue('type').Value <> 'tool') then Continue;
        ToolName := '';
        if PartObj.GetValue('tool') <> nil then
          ToolName := PartObj.GetValue('tool').Value;
        if ToolName = '' then Continue;

        Status := '';
        Title := '';
        if (PartObj.GetValue('state') is TJSONObject) then
        begin
          StateObj := TJSONObject(PartObj.GetValue('state'));
          if StateObj.GetValue('status') <> nil then
            Status := StateObj.GetValue('status').Value;
          if StateObj.GetValue('title') <> nil then
            Title := StateObj.GetValue('title').Value;
        end;

        // Collect up to 3 scalar input args as "key=value;key=value".
        Entry := '';
        if (PartObj.GetValue('state') is TJSONObject) then
        begin
          StateObj := TJSONObject(PartObj.GetValue('state'));
          InputVal := StateObj.GetValue('input');
          if InputVal is TJSONObject then
          begin
            InputObj := TJSONObject(InputVal);
            for Pair in InputObj do
            begin
              if (Entry <> '') then Entry := Entry + ';';
              Key := Pair.JsonString.Value;
              ValueStr := '';
              if Pair.JsonValue is TJSONString then
                ValueStr := Pair.JsonValue.Value
              else if Pair.JsonValue is TJSONNumber then
                ValueStr := Pair.JsonValue.Value
              else if Pair.JsonValue is TJSONBool then
                ValueStr := Pair.JsonValue.Value;
              if (Key <> '') and (ValueStr <> '') then
                Entry := Entry + Key + '=' + ValueStr;
              if Length(Entry) > 300 then Break; // keep chips compact
            end;
          end;
        end;

        // Only surface completed/running tools; skip errored to avoid noise
        // (error text already shows via the error path).
        if (Status <> 'completed') and (Status <> 'running') and (Status <> 'pending') then
          Continue;
        if Entry <> '' then
          ALines.Add(MsgId + '=' + ToolName + '|' + Status + '|' + Title + '|' + Entry)
        else
          ALines.Add(MsgId + '=' + ToolName + '|' + Status + '|' + Title);
      end;
    end;
  finally
    Val.Free;
  end;
end;

procedure TCnCLIOrchestrator.ClaudeProcessLine(const JsonLine: string;
  OnProgress: TCnPromptProgress; var FullResponse: string;
  var TurnFailed, DoneFlag: Boolean);
var
  JsonVal: TJSONValue;
  JsonObj, MsgObj, ContentItem: TJSONObject;
  ContentArr: TJSONArray;
  ContentIdx: Integer;
  MsgType, MsgSubtype: string;
  MsgId, ContentType, ContentText: string;
  TurObj, PatchObj: TJSONObject;
  PatchesArr: TJSONArray;
  PatchIdx: Integer;
  ClaudeDiff, ClaudeDiffFile: string;
  ClaudeDiffLines: TStringList;
  OldStart, OldLines, NewStart, NewLines: Integer;
  LineArr: TJSONArray;
  LineIdx: Integer;
begin
  JsonVal := TJSONObject.ParseJSONValue(JsonLine);
  if JsonVal = nil then Exit;
  // Any stream-json line from claude proves it is still producing output. Reset
  // the quiet timer so the worker loop's quiet-wait question detection only
  // fires after claude actually stops emitting (i.e. it asked a question and is
  // waiting for the answer), not during normal streaming or tool execution.
  FClaudeLastLineTick := GetTickCount;
  FClaudeLastWasText := False;
  try
    if not (JsonVal is TJSONObject) then Exit;
    JsonObj := TJSONObject(JsonVal);
    if JsonObj.GetValue('type') <> nil then
      MsgType := JsonObj.GetValue('type').Value
    else
      MsgType := '';
    if MsgType = 'system' then
    begin
      if JsonObj.GetValue('subtype') <> nil then
        MsgSubtype := JsonObj.GetValue('subtype').Value
      else
        MsgSubtype := '';
      if MsgSubtype = 'init' then
      begin
        if JsonObj.GetValue('session_id') <> nil then
        begin
          FClaudeSessionId := JsonObj.GetValue('session_id').Value;
          CnMCPLogger.Log('Claude session: %s', [FClaudeSessionId]);
        end;
      end;
    end
    else if MsgType = 'assistant' then
    begin
      if (JsonObj.GetValue('message') <> nil) and
         (JsonObj.GetValue('message') is TJSONObject) then
      begin
        MsgObj := TJSONObject(JsonObj.GetValue('message'));
        // Each assistant message is one logical reply segment. Use its id as the
        // stream/reasoning id so every segment (and its thinking) gets its own
        // bubble instead of overwriting the last one.
        MsgId := '';
        if MsgObj.GetValue('id') <> nil then
          MsgId := MsgObj.GetValue('id').Value;
        if (MsgObj.GetValue('content') <> nil) and
           (MsgObj.GetValue('content') is TJSONArray) then
        begin
          ContentArr := TJSONArray(MsgObj.GetValue('content'));
          for ContentIdx := 0 to ContentArr.Count - 1 do
          begin
            if not (ContentArr.Items[ContentIdx] is TJSONObject) then Continue;
            ContentItem := TJSONObject(ContentArr.Items[ContentIdx]);
            if ContentItem.GetValue('type') <> nil then
              ContentType := ContentItem.GetValue('type').Value
            else
              ContentType := '';
            // claude stream-json assistant content items: text uses "text",
            // thinking uses "thinking" (NOT "text").
            if ContentType = 'thinking' then
            begin
              if ContentItem.GetValue('thinking') <> nil then
                ContentText := ContentItem.GetValue('thinking').Value
              else
                ContentText := '';
            end
            else if ContentType = 'tool_use' then
            begin
              // claude emits a tool_use content item for every tool call
              // (Read/Edit/Write/Bash/Glob/Grep/TaskCreate/...):
              //   {"type":"tool_use","id":"call_...","name":"Read",
              //    "input":{"file_path":"...","limit":100}}
              // Render a compact chip like opencode's GenericTool. The file-edit
              // diff for Edit/Write is rendered separately via tool_use_result.
              ContentText := '';
              HandleClaudeToolUse(ContentItem.ToJSON, OnProgress);
            end
            else
            begin
              if ContentItem.GetValue('text') <> nil then
                ContentText := ContentItem.GetValue('text').Value
              else
                ContentText := '';
            end;
            if ContentText <> '' then
            begin
              if ContentType = 'thinking' then
                OnProgress(ContentText, True, True, MsgId)
              else
              begin
                CnMCPLogger.Log('Claude text: id=%s len=%d', [MsgId, Length(ContentText)]);
                FullResponse := FullResponse + ContentText;
                // Mark that the most recent line was assistant text. The worker
                // loop's quiet-wait question detection only fires on a trailing
                // text line (see FClaudeLastWasText) so a tool-execution gap
                // (which follows a tool_use line, not a text line) never pops
                // the dialog even if the preceding sentence ended in '?'.
                FClaudeLastWasText := True;
                // Record that claude emitted a line now. The worker loop uses
                // this to detect a quiet-wait: when claude asks a plain-text
                // question it STOPS emitting output and waits for the answer on
                // stdin. If no new line arrives for a couple of seconds while
                // the accumulated text ends with a question mark, that is the
                // signal that the answer dialog must be shown. (See the inline
                // check below for the fast path on short questions.)
                FClaudeLastLineTick := GetTickCount;
                OnProgress(ContentText, True, False, MsgId);
                // Detect a plain-text question (a sentence ending in '?') in the
                // accumulated assistant text. AskUserQuestion is TUI-only and
                // unusable in -p mode, so claude asks in plain text; surface the
                // dialog and inject the answer. Guarded so it fires at most once
                // per turn as the text keeps streaming. Fast path: only treat it
                // as a question when the whole turn is short (<= 400 chars) and
                // the text ends with '?' / '？' (U+FF1F full-width CJK form).
                // Longer replies ending in a question mark are handled by the
                // worker loop's quiet-wait check (claude stops emitting after
                // the question), which also catches the full-width '？' ending
                // that this length-capped ASCII check would miss. claude
                // responds in the user's language, so CJK punctuation is common
                // and must not be treated as a normal character.
                if (Length(FullResponse) <= 400) and
                   ClaudeTextEndsWithQuestion(FullResponse) and
                   not FClaudeQuestionHandled then
                  HandleClaudeQuestion(FullResponse);
              end;
            end;
          end;
        end;
      end;
    end
    else if MsgType = 'user' then
    begin
      // claude stream-json puts the file-edit diff OUTSIDE the message content:
      // in the top-level "tool_use_result.structuredPatch" field (the content
      // text is only "file updated successfully"). structuredPatch is an array
      // of hunks {oldStart,oldLines,newStart,newLines,lines[]} where lines carry
      // a space/-/+ prefix. Rebuild a unified diff so the chat panel can render it.
      if (JsonObj.GetValue('tool_use_result') <> nil) and
         (JsonObj.GetValue('tool_use_result') is TJSONObject) then
      begin
        TurObj := TJSONObject(JsonObj.GetValue('tool_use_result'));
        // claude Task tools (TaskCreate/TaskUpdate) return {"task":{id,subject}};
        // accumulate and forward as a todo list. Do this before the diff check.
        if TurObj.GetValue('task') <> nil then
          HandleClaudeTodoResult(JsonObj.GetValue('tool_use_result').ToJSON, OnProgress);
        if TurObj.GetValue('structuredPatch') is TJSONArray then
        begin
          ClaudeDiffFile := '';
          if TurObj.GetValue('filePath') <> nil then
            ClaudeDiffFile := ExtractFileName(TurObj.GetValue('filePath').Value);
          PatchesArr := TJSONArray(TurObj.GetValue('structuredPatch'));
          ClaudeDiff := '';
          for PatchIdx := 0 to PatchesArr.Count - 1 do
          begin
            if not (PatchesArr.Items[PatchIdx] is TJSONObject) then Continue;
            PatchObj := TJSONObject(PatchesArr.Items[PatchIdx]);
            OldStart := 0; OldLines := 0; NewStart := 0; NewLines := 0;
            if PatchObj.GetValue('oldStart') <> nil then
              OldStart := PatchObj.GetValue('oldStart').Value.ToInteger;
            if PatchObj.GetValue('oldLines') <> nil then
              OldLines := PatchObj.GetValue('oldLines').Value.ToInteger;
            if PatchObj.GetValue('newStart') <> nil then
              NewStart := PatchObj.GetValue('newStart').Value.ToInteger;
            if PatchObj.GetValue('newLines') <> nil then
              NewLines := PatchObj.GetValue('newLines').Value.ToInteger;
            ClaudeDiff := ClaudeDiff + Format('@@ -%d,%d +%d,%d @@'#13#10,
              [OldStart, OldLines, NewStart, NewLines]);
            if PatchObj.GetValue('lines') is TJSONArray then
            begin
              LineArr := TJSONArray(PatchObj.GetValue('lines'));
              for LineIdx := 0 to LineArr.Count - 1 do
                ClaudeDiff := ClaudeDiff + LineArr.Items[LineIdx].Value + #13#10;
            end;
          end;
          if ClaudeDiff <> '' then
          begin
            ClaudeDiff := Format('--- a/%s'#13#10'+++ b/%s'#13#10'%s',
              [ClaudeDiffFile, ClaudeDiffFile, ClaudeDiff]);
            QueueOnProgress(OnProgress, ClaudeDiff, True, False, 'diff:claude');
          end;
        end;
      end;
    end
    else if MsgType = 'result' then
    begin
      // result subtype is success/error/error_max_turns. If the turn failed
      // (is_error true) mark the request as failed so the UI shows an error
      // instead of silently "succeeding" with no text.
      if (JsonObj.GetValue('is_error') <> nil) and
         (LowerCase(JsonObj.GetValue('is_error').Value) = 'true') then
        TurnFailed := True;
      // claude emits a `result` line whenever its current turn is over. With the
      // interview-style system prompt claude ASKS a plain-text question and then
      // STOPS — it still emits `result` (its turn ended) and stays alive parked
      // on stdin waiting for the answer. If we set DoneFlag unconditionally here
      // the worker loop exits immediately and the quiet-wait backstop (guarded by
      // `not DoneFlag`) never gets to pop the question dialog, so claude hangs
      // forever on an answer that never comes. Observed: a Chinese question at
      // 13:09:52 produced no HandleClaudeQuestion log and the worker thread
      // vanished (DoneFlag set by `result`), leaving claude parked with 0 CPU.
      // So when the accumulated turn text ends with a question mark we do NOT end
      // the turn yet: keep FClaudeLastWasText True so the quiet-wait backstop
      // treats the trailing assistant line as the question and pops the dialog.
      // The injected answer yields a follow-up response whose own `result` line
      // (ending in non-question text) then sets DoneFlag and completes the turn.
      // A genuinely finished turn (final answer, no trailing question, or an
      // error result) still sets DoneFlag here as before.
      if (not TurnFailed) and ClaudeTextEndsWithQuestion(FullResponse) then
        FClaudeLastWasText := True
      else
        DoneFlag := True;
    end;
  finally
    JsonVal.Free;
  end;
end;

function TCnCLIOrchestrator.ClaudeTextEndsWithQuestion(const S: string): Boolean;
var
  L: Integer;
begin
  // True when the accumulated assistant text ends (ignoring trailing
  // whitespace/newlines) with a question mark. Handles BOTH ASCII '?' and the
  // full-width CJK '？' (U+FF1F): claude replies in the user's language, so a
  // Chinese/Japanese prompt produces a Chinese reply whose question ends with
  // '？'. The previous ASCII-only check missed that and the question dialog
  // never popped, leaving claude waiting on stdin forever. Trailing whitespace
  // is stripped first because stream-json text deltas can end with '\n'.
  L := Length(S);
  while (L > 0) and CharInSet(S[L], [' ', #9, #13, #10]) do Dec(L);
  Result := (L > 0) and ((S[L] = '?') or (S[L] = '？'));
end;

procedure TCnCLIOrchestrator.HandleClaudeToolUse(const ToolUseJson: string;
  OnProgress: TCnPromptProgress);
var
  Val: TJSONValue;
  ContentItem, InputObj: TJSONObject;
  ToolName, Title, Args, ValueStr, Key: string;
  Pair: TJSONPair;
begin
  // Render a claude tool_use content item as a compact chip matching opencode's
  // GenericTool. The item shape is:
  //   {"type":"tool_use","id":"call_...","name":"Read",
  //    "input":{"file_path":"...","limit":100}}
  // Title comes from the first of file_path/path/pattern/url; args collect up
  // to 3 scalar input keys as key=value. Forwarded with the 'tool:claude'
  // marker so the frontend appendToolUse renders it.
  ToolName := '';
  Title := '';
  Args := '';
  Val := TJSONObject.ParseJSONValue(ToolUseJson);
  if Val = nil then Exit;
  try
    if not (Val is TJSONObject) then Exit;
    ContentItem := TJSONObject(Val);
    if ContentItem.GetValue('name') <> nil then
      ToolName := ContentItem.GetValue('name').Value;
    if ToolName = '' then Exit;
    if (ContentItem.GetValue('input') <> nil) and
       (ContentItem.GetValue('input') is TJSONObject) then
    begin
      InputObj := TJSONObject(ContentItem.GetValue('input'));
      // Prefer a path-like key for the title.
      if InputObj.GetValue('file_path') <> nil then
        Title := InputObj.GetValue('file_path').Value
      else if InputObj.GetValue('filePath') <> nil then
        Title := InputObj.GetValue('filePath').Value
      else if InputObj.GetValue('path') <> nil then
        Title := InputObj.GetValue('path').Value
      else if InputObj.GetValue('pattern') <> nil then
        Title := InputObj.GetValue('pattern').Value
      else if InputObj.GetValue('url') <> nil then
        Title := InputObj.GetValue('url').Value
      else if InputObj.GetValue('command') <> nil then
        Title := InputObj.GetValue('command').Value;
      // Collect up to 3 scalar args.
      for Pair in InputObj do
      begin
        Key := Pair.JsonString.Value;
        ValueStr := '';
        if Pair.JsonValue is TJSONString then
          ValueStr := Pair.JsonValue.Value
        else if Pair.JsonValue is TJSONNumber then
          ValueStr := Pair.JsonValue.Value
        else if Pair.JsonValue is TJSONBool then
          ValueStr := Pair.JsonValue.Value;
        if (Key <> '') and (ValueStr <> '') then
        begin
          if Args <> '' then Args := Args + ';';
          Args := Args + Key + '=' + ValueStr;
          if Length(Args) > 200 then Break;
        end;
      end;
    end;
  finally
    Val.Free;
  end;

  CnMCPLogger.Log('Claude tool: %s|%s', [ToolName, Title]);
  if Args <> '' then
    QueueOnProgress(OnProgress, ToolName + '|running|' + Title + '|' + Args,
      True, False, 'tool:claude')
  else
    QueueOnProgress(OnProgress, ToolName + '|running|' + Title,
      True, False, 'tool:claude');
end;

procedure TCnCLIOrchestrator.HandleClaudeQuestion(const QuestionText: string);
var
  Lines: TStringList;
  I: Integer;
  Line, LabelText: string;
  SepPos: Integer;
  Q: TCnQuestion;
  Questions: TCnQuestionList;
  Answers: TCnAnswerList;
  Answered: Boolean;
  AnswerText, Msg: string;
  Bytes: TBytes;
  Written: DWORD;
  QIdx: Integer;
begin
  // QuestionText is the accumulated assistant plain text that contains a
  // question (a sentence ending in '?') and possibly a numbered/bulleted list
  // of options, e.g.:
  //   "Which color do you prefer?\n\n1. Red\n2. Green\n3. Blue"
  // claude asks in plain text because AskUserQuestion is TUI-only and unusable
  // in -p mode. Parse the lines, show the shared dialog, and write the answer
  // back to claude's stdin as the next user message.
  CnMCPLogger.Log('HandleClaudeQuestion: %s', [Copy(QuestionText, 1, 400)]);

  Q.Header := 'Question';
  Q.Question := '';
  Q.Multiple := False;
  Q.Custom := True;
  SetLength(Q.Options, 0);
  SetLength(Questions, 0);

  Lines := TStringList.Create;
  try
    Lines.Text := QuestionText;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      if Line = '' then Continue;
      // Option lines: "1. Label", "1) Label", "- Label", "* Label", "A) Label".
      // Strip a trailing description after "—", "–", "-", ": ".
      LabelText := '';
      if (Length(Line) >= 3) and (Line[1] in ['0'..'9', '-', '*', '•']) then
      begin
        LabelText := Trim(Copy(Line, 2, MaxInt));
        if (Length(LabelText) >= 2) and (LabelText[1] in ['.', ')']) then
          LabelText := Trim(Copy(LabelText, 2, MaxInt));
      end
      else if (Length(Line) >= 3) and (Line[1] in ['A'..'Z', 'a'..'z']) and
              ((Length(Line) >= 2) and (Line[2] in ['.', ')'])) then
        LabelText := Trim(Copy(Line, 3, MaxInt));
      if LabelText <> '' then
      begin
        // strip markdown emphasis and trailing description
        LabelText := StringReplace(LabelText, '**', '', [rfReplaceAll]);
        for QIdx := 0 to Length(cClaudeOptionSep) - 1 do
        begin
          if cClaudeOptionSep[QIdx] <> '' then
          begin
            SepPos := Pos(cClaudeOptionSep[QIdx], LabelText);
            if SepPos > 0 then
            begin
              LabelText := Trim(Copy(LabelText, 1, SepPos - 1));
              Break;
            end;
          end;
        end;
        if LabelText <> '' then
        begin
          SetLength(Q.Options, Length(Q.Options) + 1);
          Q.Options[High(Q.Options)].Text := LabelText;
          Q.Options[High(Q.Options)].Description := '';
        end;
      end
      else if (Pos('?', Line) > 0) or (Pos('？', Line) > 0) then
        // First question sentence becomes the dialog's question text. Match
        // both ASCII '?' and the full-width CJK '？' (U+FF1F): claude replies
        // in the user's language, so a Chinese prompt yields a question ending
        // in '？'. The ASCII-only check made Q.Question empty for such replies,
        // so HandleClaudeQuestion bailed out (never setting FClaudeQuestionHandled)
        // and the quiet-wait loop would re-parse the same text every 10ms.
        if Q.Question = '' then
          Q.Question := Line;
    end;
  finally
    Lines.Free;
  end;

  // Nothing that looks like a question -> not an interactive prompt.
  if Q.Question = '' then Exit;
  // Guard: the accumulating text keeps growing; only surface once per turn.
  if FClaudeQuestionHandled then Exit;
  FClaudeQuestionHandled := True;

  SetLength(Questions, 1);
  Questions[0] := Q;

  Answered := False;
  SetLength(Answers, 0);
  TThread.Synchronize(nil, procedure
    begin
      Answered := ShowDelphiCodeQuestionDialog(Questions, Answers);
    end);

  if Answered then
  begin
    // Single answer string; multi-select answers are comma-joined.
    AnswerText := '';
    if (Length(Answers) > 0) and (Answers[0] <> nil) then
      AnswerText := Answers[0].CommaText;
    if AnswerText = '' then AnswerText := 'No answer';
    // stream-json input envelope: {"type":"user","message":{"role":"user","content":"..."}}
    Msg := '{"type":"user","message":{"role":"user","content":' +
      TJSONString.Create('User answer: ' + AnswerText).ToString + '}}' + #10;
    CnMCPLogger.Log('Claude answer injected: %s', [Msg]);
    Bytes := TEncoding.UTF8.GetBytes(Msg);
    if (FClaudeStdInWrite <> 0) then
      WriteFile(FClaudeStdInWrite, Bytes[0], Length(Bytes), Written, nil);
  end
  else
  begin
    // User dismissed: tell claude no answer was provided so the turn continues.
    Msg := '{"type":"user","message":{"role":"user","content":' +
      TJSONString.Create('User declined to answer the questions.').ToString + '}}' + #10;
    Bytes := TEncoding.UTF8.GetBytes(Msg);
    if FClaudeStdInWrite <> 0 then
      WriteFile(FClaudeStdInWrite, Bytes[0], Length(Bytes), Written, nil);
  end;

  for I := 0 to Length(Answers) - 1 do
    Answers[I].Free;
end;

procedure TCnCLIOrchestrator.HandleClaudeTodoResult(const ToolUseResultJson: string;
  OnProgress: TCnPromptProgress);
var
  Val: TJSONValue;
  TurObj, TaskObj: TJSONObject;
  TaskId, TaskSubject, TaskStatus: string;
  I: Integer;
  TodosJson, Entry: string;
begin
  // claude's Task tools (TaskCreate/TaskUpdate) return a tool_use_result like
  //   {"task":{"id":"1","subject":"Implement feature A"}}
  // TaskCreate always creates with status pending; TaskUpdate changes status.
  // Accumulate each task into FClaudeTasks ("id=content|status") and forward
  // the full list to the UI as todo:claude (same frontend renderer as
  // opencode's todos). TaskList would return the whole list at once, but in
  // -p mode claude typically uses TaskCreate per item.
  Val := TJSONObject.ParseJSONValue(ToolUseResultJson);
  if Val = nil then Exit;
  try
    if not (Val is TJSONObject) then Exit;
    TurObj := TJSONObject(Val);
    if (TurObj.GetValue('task') = nil) or
       not (TurObj.GetValue('task') is TJSONObject) then Exit;
    TaskObj := TJSONObject(TurObj.GetValue('task'));
    TaskId := '';
    TaskSubject := '';
    if TaskObj.GetValue('id') <> nil then TaskId := TaskObj.GetValue('id').Value;
    if TaskObj.GetValue('subject') <> nil then TaskSubject := TaskObj.GetValue('subject').Value;
    if TaskId = '' then Exit;
    // Determine status: TaskUpdate result may carry a status; default pending.
    TaskStatus := 'pending';
    if TurObj.GetValue('status') <> nil then
      TaskStatus := TurObj.GetValue('status').Value
    else if TaskObj.GetValue('status') <> nil then
      TaskStatus := TaskObj.GetValue('status').Value;
    // Upsert into the accumulator map.
    I := FClaudeTasks.IndexOfName(TaskId);
    Entry := TaskId + '=' + TaskSubject + '|' + TaskStatus;
    if I >= 0 then
      FClaudeTasks[I] := Entry
    else
      FClaudeTasks.Add(Entry);
  finally
    Val.Free;
  end;

  // Build the todos array in the same shape the frontend already understands:
  //   [{"content":"...","status":"pending|in_progress|completed","priority":"medium"}]
  TodosJson := '[';
  for I := 0 to FClaudeTasks.Count - 1 do
  begin
    if I > 0 then TodosJson := TodosJson + ',';
    Entry := FClaudeTasks.ValueFromIndex[I];
    // Entry is "content|status"
    TaskSubject := Entry;
    TaskStatus := 'pending';
    if Pos('|', Entry) > 0 then
    begin
      TaskStatus := Copy(Entry, Pos('|', Entry) + 1, MaxInt);
      TaskSubject := Copy(Entry, 1, Pos('|', Entry) - 1);
    end;
    TodosJson := TodosJson +
      '{"content":' + TJSONString.Create(TaskSubject).ToString +
      ',"status":"' + TaskStatus + '","priority":"medium"}';
  end;
  TodosJson := TodosJson + ']';
  CnMCPLogger.Log('Claude todos: %s', [TodosJson]);
  QueueOnProgress(OnProgress, TodosJson, True, False, 'todo:claude');
end;

function TCnCLIOrchestrator.JsonExtractReasoningText(const MessagesJson: string): string;
var
  Val: TJSONValue;
  MsgArray: TJSONArray;
  I, J: Integer;
  MsgObj, InfoObj, PartObj: TJSONObject;
  PartsArray: TJSONArray;
begin
  // Extract the model's reasoning/chain-of-thought text across ALL assistant
  // turns (the model reasons before each tool-call turn, not just the final
  // one). Reasoning parts are concatenated in chronological order separated by
  // a blank line, so the thinking block accumulates the whole thought process
  // instead of only the last turn. Used to display thinking in the chat UI.
  Result := '';
  Val := TJSONObject.ParseJSONValue(MessagesJson);
  if Val = nil then Exit;
  try
    if not (Val is TJSONArray) then Exit;
    MsgArray := TJSONArray(Val);
    for I := 0 to MsgArray.Count - 1 do
    begin
      if not (MsgArray.Items[I] is TJSONObject) then Continue;
      MsgObj := TJSONObject(MsgArray.Items[I]);
      if MsgObj.GetValue('info') = nil then Continue;
      if not (MsgObj.GetValue('info') is TJSONObject) then Continue;
      InfoObj := TJSONObject(MsgObj.GetValue('info'));
      if InfoObj.GetValue('role') = nil then Continue;
      if InfoObj.GetValue('role').Value <> 'assistant' then Continue;

      if MsgObj.GetValue('parts') = nil then Continue;
      if not (MsgObj.GetValue('parts') is TJSONArray) then Continue;
      PartsArray := TJSONArray(MsgObj.GetValue('parts'));
      for J := 0 to PartsArray.Count - 1 do
      begin
        if not (PartsArray.Items[J] is TJSONObject) then Continue;
        PartObj := TJSONObject(PartsArray.Items[J]);
        if PartObj.GetValue('type') = nil then Continue;
        if PartObj.GetValue('type').Value = 'reasoning' then
        begin
          if PartObj.GetValue('text') <> nil then
          begin
            if Result <> '' then
              Result := Result + #13#10#13#10;
            Result := Result + PartObj.GetValue('text').Value;
          end;
        end;
      end;
    end;
  finally
    Val.Free;
  end;
end;

function TCnCLIOrchestrator.JsonGetString(const Json, Key: string): string;
var
  Val: TJSONValue;
  Obj: TJSONObject;
begin
  Result := '';
  Val := TJSONObject.ParseJSONValue(Json);
  if Val = nil then Exit;
  try
    if not (Val is TJSONObject) then Exit;
    Obj := TJSONObject(Val);
    if Obj.GetValue(Key) <> nil then
      Result := Obj.GetValue(Key).Value;
  finally
    Val.Free;
  end;
end;

function TCnCLIOrchestrator.EnsureOpenCodeServer: Boolean;
var
  CmdLine: string;
  StartupInfo: TStartupInfo;
  ProcessInfo: TProcessInformation;
  I: Integer;
  Response: string;
begin
  Result := False;
  CnMCPLogger.Log('EnsureOpenCodeServer: checking existing server...');
  if FServerProcess <> 0 then
  begin
    if WaitForSingleObject(FServerProcess, 0) = WAIT_TIMEOUT then
    begin
      if HttpRequest('GET', Format('http://127.0.0.1:%d/api/health', [FPort]), '', Response) then
      begin
        CnMCPLogger.Log('Existing server is healthy on port %d', [FPort]);
        Exit(True);
      end;
      CnMCPLogger.Log('Existing server not responding, stopping');
      StopServer;
    end;
  end;

  FPort := FindFreePort(53001);
  CmdLine := Format('opencode serve --port %d --hostname 127.0.0.1', [FPort]);
  CnMCPLogger.Log('Starting opencode server: %s', [CmdLine]);

  FillChar(StartupInfo, SizeOf(StartupInfo), 0);
  StartupInfo.cb := SizeOf(StartupInfo);
  StartupInfo.dwFlags := STARTF_USESHOWWINDOW;
  StartupInfo.wShowWindow := SW_HIDE;

  if not CreateProcess(nil, PChar('cmd.exe /c ' + CmdLine), nil, nil, False,
    CREATE_NO_WINDOW, nil, PChar(GetWorkingDir), StartupInfo, ProcessInfo) then
  begin
    CnMCPLogger.Log('CreateProcess failed: %d', [GetLastError]);
    Exit;
  end;

  FServerProcess := ProcessInfo.hProcess;
  CloseHandle(ProcessInfo.hThread);
  CnMCPLogger.Log('OpenCode server process started, waiting for health...');

  for I := 0 to 30 do
  begin
    Sleep(1000);
    if FCancelled then begin CnMCPLogger.Log('Cancelled during startup'); StopServer; Exit; end;
    if HttpRequest('GET', Format('http://127.0.0.1:%d/api/health', [FPort]), '', Response) then
    begin
      CnMCPLogger.Log('OpenCode server ready after %d seconds', [I + 1]);
      Exit(True);
    end;
    CnMCPLogger.Log('Waiting for server... attempt %d', [I + 1]);
  end;

  CnMCPLogger.Log('OpenCode server failed to start within 30s');
  StopServer;
end;

function TCnCLIOrchestrator.LoadOpenCodeModels(AModels: TStrings): Boolean;
var
  Response: string;
  Val: TJSONValue;
  ProvidersArr: TJSONArray;
  ProvObj, ModelObj: TJSONObject;
  ModelsObj: TJSONObject;
  I, J: Integer;
  ProviderID, ModelID, ModelName: string;
begin
  Result := False;
  if AModels = nil then Exit;
  CnMCPLogger.Log('LoadOpenCodeModels: loading models from opencode');
  // The /config/providers endpoint lists every configured provider and its
  // models. Start the server if it is not already running.
  if not EnsureOpenCodeServer then
  begin
    CnMCPLogger.Log('LoadOpenCodeModels: cannot start opencode server');
    Exit;
  end;
  if not HttpRequest('GET', Format('http://127.0.0.1:%d/config/providers', [FPort]), '', Response) then
  begin
    CnMCPLogger.Log('LoadOpenCodeModels: request failed');
    Exit;
  end;
  CnMCPLogger.Log('LoadOpenCodeModels: response len=%d', [Length(Response)]);
  Val := TJSONObject.ParseJSONValue(Response);
  if Val = nil then Exit;
  try
    if not (Val is TJSONObject) then Exit;
    if TJSONObject(Val).GetValue('providers') is TJSONArray then
    begin
      ProvidersArr := TJSONArray(TJSONObject(Val).GetValue('providers'));
      for I := 0 to ProvidersArr.Count - 1 do
      begin
        if not (ProvidersArr.Items[I] is TJSONObject) then Continue;
        ProvObj := TJSONObject(ProvidersArr.Items[I]);
        ProviderID := '';
        if ProvObj.GetValue('id') <> nil then
          ProviderID := ProvObj.GetValue('id').Value;
        if ProviderID = '' then Continue;
        if ProvObj.GetValue('models') is TJSONObject then
        begin
          ModelsObj := TJSONObject(ProvObj.GetValue('models'));
          for J := 0 to ModelsObj.Count - 1 do
          begin
            ModelObj := ModelsObj.Pairs[J].JsonValue as TJSONObject;
            if ModelObj = nil then Continue;
            ModelID := ModelsObj.Pairs[J].JsonString.Value;
            ModelName := ModelID;
            if ModelObj.GetValue('name') <> nil then
              ModelName := ModelObj.GetValue('name').Value;
            // Store as a name/value pair "provider=modelID" so the caller can
            // split it with Names/ValueFromIndex; the display name is rebuilt
            // from the provider and model id on the UI side.
            AModels.Add(ProviderID + '=' + ModelID + '=' + ModelName);
          end;
        end;
      end;
    end;
    Result := AModels.Count > 0;
  finally
    Val.Free;
  end;
end;

function TCnCLIOrchestrator.LoadCodexModels(AModels: TStrings): Boolean;
var
  CodexHome: string;
  ConfigPath, CatalogPath: string;
  Config, Val: TJSONValue;
  Catalog: TJSONArray;
  ModelObj: TJSONObject;
  ConfigText, Line, Key: string;
  I: Integer;
  Slug, DisplayName: string;
begin
  Result := False;
  if AModels = nil then Exit;
  CnMCPLogger.Log('LoadCodexModels: reading model catalog');
  CodexHome := GetEnvironmentVariable('USERPROFILE') + '\.codex';
  ConfigPath := CodexHome + '\config.toml';
  CatalogPath := '';
  // Read model_catalog_json from config.toml (TOML, so parse the raw line).
  if FileExists(ConfigPath) then
  begin
    for Line in TFile.ReadAllLines(ConfigPath) do
    begin
      Key := Trim(Line);
      if Pos('model_catalog_json', Key) = 1 then
      begin
        Key := Trim(Copy(Key, Pos('=', Key) + 1, MaxInt));
        Key := StringReplace(Key, '"', '', [rfReplaceAll]);
        Key := StringReplace(Key, '''', '', [rfReplaceAll]);
        if Key <> '' then
        begin
          // Relative to ~/.codex unless absolute.
          if (Pos(':\', Key) = 2) or (Pos('\', Key) = 1) then
            CatalogPath := Key
          else
            CatalogPath := CodexHome + '\' + Key;
        end;
        Break;
      end;
    end;
  end;
  if CatalogPath = '' then
    CatalogPath := CodexHome + '\models_cache.json';
  CnMCPLogger.Log('LoadCodexModels: catalog=%s', [CatalogPath]);
  if not FileExists(CatalogPath) then
  begin
    CnMCPLogger.Log('LoadCodexModels: catalog not found');
    Exit;
  end;
  ConfigText := TFile.ReadAllText(CatalogPath);
  Val := TJSONObject.ParseJSONValue(ConfigText);
  if Val = nil then Exit;
  try
    if not (Val is TJSONObject) then Exit;
    // The catalog has a "models" array with slug/display_name.
    if TJSONObject(Val).GetValue('models') is TJSONArray then
    begin
      Catalog := TJSONArray(TJSONObject(Val).GetValue('models'));
      for I := 0 to Catalog.Count - 1 do
      begin
        if not (Catalog.Items[I] is TJSONObject) then Continue;
        ModelObj := TJSONObject(Catalog.Items[I]);
        Slug := '';
        if ModelObj.GetValue('slug') <> nil then
          Slug := ModelObj.GetValue('slug').Value;
        if Slug = '' then Continue;
        DisplayName := Slug;
        if ModelObj.GetValue('display_name') <> nil then
          DisplayName := ModelObj.GetValue('display_name').Value;
        AModels.Add('codex=' + Slug + '=' + DisplayName);
      end;
    end;
    Result := AModels.Count > 0;
  finally
    Val.Free;
  end;
end;

function TCnCLIOrchestrator.LoadClaudeModels(AModels: TStrings): Boolean;
var
  SettingsPath, SettingsText: string;
  Val: TJSONValue;
  EnvObj: TJSONObject;
  ModelAlias, ModelName: string;
begin
  Result := False;
  if AModels = nil then Exit;
  // claude does not expose a --list-models command; the models it actually uses
  // are the aliases configured in ~/.claude/settings.json (ANTHROPIC_DEFAULT_*
  // env vars) which map alias -> provider model (often via a proxy). Read those
  // so the dropdown matches what claude will run, falling back to defaults.
  SettingsPath := GetEnvironmentVariable('USERPROFILE') + '\.claude\settings.json';
  if FileExists(SettingsPath) then
  begin
    SettingsText := TFile.ReadAllText(SettingsPath);
    Val := TJSONObject.ParseJSONValue(SettingsText);
    if Val <> nil then
    begin
      try
        if (Val is TJSONObject) and (TJSONObject(Val).GetValue('env') is TJSONObject) then
        begin
          EnvObj := TJSONObject(TJSONObject(Val).GetValue('env'));
          // opus first (highest tier), then sonnet, then haiku.
          if EnvObj.GetValue('ANTHROPIC_DEFAULT_OPUS_MODEL') <> nil then
          begin
            ModelAlias := EnvObj.GetValue('ANTHROPIC_DEFAULT_OPUS_MODEL').Value;
            ModelName := ModelAlias;
            if EnvObj.GetValue('ANTHROPIC_DEFAULT_OPUS_MODEL_NAME') <> nil then
              ModelName := EnvObj.GetValue('ANTHROPIC_DEFAULT_OPUS_MODEL_NAME').Value;
            if ModelAlias <> '' then
              AModels.Add('claude=' + ModelAlias + '=Opus (' + ModelName + ')');
          end;
          if EnvObj.GetValue('ANTHROPIC_DEFAULT_SONNET_MODEL') <> nil then
          begin
            ModelAlias := EnvObj.GetValue('ANTHROPIC_DEFAULT_SONNET_MODEL').Value;
            ModelName := ModelAlias;
            if EnvObj.GetValue('ANTHROPIC_DEFAULT_SONNET_MODEL_NAME') <> nil then
              ModelName := EnvObj.GetValue('ANTHROPIC_DEFAULT_SONNET_MODEL_NAME').Value;
            if ModelAlias <> '' then
              AModels.Add('claude=' + ModelAlias + '=Sonnet (' + ModelName + ')');
          end;
          if EnvObj.GetValue('ANTHROPIC_DEFAULT_HAIKU_MODEL') <> nil then
          begin
            ModelAlias := EnvObj.GetValue('ANTHROPIC_DEFAULT_HAIKU_MODEL').Value;
            ModelName := ModelAlias;
            if EnvObj.GetValue('ANTHROPIC_DEFAULT_HAIKU_MODEL_NAME') <> nil then
              ModelName := EnvObj.GetValue('ANTHROPIC_DEFAULT_HAIKU_MODEL_NAME').Value;
            if ModelAlias <> '' then
              AModels.Add('claude=' + ModelAlias + '=Haiku (' + ModelName + ')');
          end;
        end;
      finally
        Val.Free;
      end;
    end;
  end;
  // Fallback defaults if settings.json is missing or unparseable.
  if AModels.Count = 0 then
  begin
    AModels.Add('claude=claude-opus-4-8=Claude Opus 4.8');
    AModels.Add('claude=claude-sonnet-4-6=Claude Sonnet 4.6');
    AModels.Add('claude=claude-haiku-4-5=Claude Haiku 4.5');
  end;
  Result := True;
end;

procedure TCnCLIOrchestrator.OpenCodeReadSSE(const SessionId: string;
  OnProgress: TCnPromptProgress; var DoneFlag: Boolean);
var
  Sock: TSocket;
  Addr: TSockAddrIn;
  Buffer: array[0..4095] of AnsiChar;
  Received, I, J: Integer;
  Data: AnsiString;
  EventName, EventData, Line: string;
  WSAData: TWSAData;
  ReadSet: TFDSet;
  Timeout: TTimeVal;
begin
  WSAStartup(MAKEWORD(2, 2), WSAData);
  Sock := INVALID_SOCKET;
  try
    Sock := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if Sock = INVALID_SOCKET then Exit;
    Addr.sin_family := AF_INET;
    Addr.sin_port := htons(FPort);
    Addr.sin_addr.S_addr := inet_addr(PAnsiChar(AnsiString('127.0.0.1')));
    if connect(Sock, TSockAddr(Addr), SizeOf(Addr)) <> 0 then Exit;

    Data := AnsiString(Format('GET /api/event HTTP/1.1'#13#10 +
      'Host: 127.0.0.1:%d'#13#10 +
      'Accept: text/event-stream'#13#10 +
      'Cache-Control: no-cache'#13#10 +
      #13#10, [FPort]));
    send(Sock, Data[1], Length(Data), 0);

    // Read HTTP headers until \r\n\r\n
    Data := '';
    while Pos(#13#10#13#10, string(Data)) = 0 do
    begin
      ReadSet.fd_count := 1;
      ReadSet.fd_array[0] := Sock;
      Timeout.tv_sec := 2;
      Timeout.tv_usec := 0;
      if select(0, @ReadSet, nil, nil, @Timeout) <= 0 then Exit;
      Received := recv(Sock, Buffer, SizeOf(Buffer) - 1, 0);
      if Received <= 0 then Exit;
      Buffer[Received] := #0;
      Data := Data + PAnsiChar(@Buffer);
    end;
    I := Pos(#13#10#13#10, string(Data));
    Delete(Data, 1, I + 3);

    EventName := '';
    EventData := '';
    while not FCancelled and not DoneFlag do
    begin
      ReadSet.fd_count := 1;
      ReadSet.fd_array[0] := Sock;
      Timeout.tv_sec := 1;
      Timeout.tv_usec := 0;
      if select(0, @ReadSet, nil, nil, @Timeout) <= 0 then Continue;

      Received := recv(Sock, Buffer, SizeOf(Buffer) - 1, 0);
      if Received <= 0 then Break;
      Buffer[Received] := #0;
      Data := Data + PAnsiChar(@Buffer);

      while Pos(#10, string(Data)) > 0 do
      begin
        I := Pos(#10, string(Data));
        J := I;
        if (J > 1) and (Data[J - 1] = #13) then Dec(J);

        if J = 1 then
        begin
          // Empty line = end of SSE event
          if EventData <> '' then
          begin
            if EventName = 'session.status' then
            begin
              if Pos('"idle"', EventData) > 0 then DoneFlag := True;
            end
            else if EventName = 'session.error' then
            begin
              CnMCPLogger.Log('SSE session.error: %s', [EventData]);
              DoneFlag := True;
            end
            else if EventName = 'message.updated' then
            begin
              if Pos('"finish"', EventData) > 0 then
              begin
                CnMCPLogger.Log('SSE: message finished');
                DoneFlag := True;
              end;
            end;
          end;
          EventName := '';
          EventData := '';
        end
        else
        begin
          Line := Copy(string(Data), 1, J - 1);
          if Copy(Line, 1, 6) = 'event:' then
            EventName := Trim(Copy(Line, 7, MaxInt))
          else if Copy(Line, 1, 5) = 'data:' then
            EventData := Trim(Copy(Line, 6, MaxInt));
        end;
        Delete(Data, 1, I);
      end;
    end;
  finally
    if Sock <> INVALID_SOCKET then closesocket(Sock);
    WSACleanup;
  end;
end;

procedure TCnCLIOrchestrator.HandleOpenCodeQuestion(const RequestJson: string);
var
  Val: TJSONValue;
  ReqObj, QObj: TJSONObject;
  QArrVal: TJSONValue;
  QArr: TJSONArray;
  I, J: Integer;
  RequestId: string;
  Questions: TCnQuestionList;
  Q: TCnQuestion;
  Opt: TCnQuestionOption;
  OptArr: TJSONArray;
  OptObj: TJSONObject;
  Answers: TCnAnswerList;
  Answered: Boolean;
  ReplyBody, Resp, Query: string;
begin
  CnMCPLogger.Log('HandleOpenCodeQuestion: %s', [Copy(RequestJson, 1, 500)]);
  // RequestJson is one item of the GET /question list: a Question.Request
  // payload {"id":"que_...","sessionID":"ses_...","questions":[...],"tool":{...}}.
  Val := TJSONObject.ParseJSONValue(RequestJson);
  if Val = nil then Exit;
  try
    if not (Val is TJSONObject) then Exit;
    ReqObj := TJSONObject(Val);

    RequestId := '';
    if ReqObj.GetValue('id') <> nil then
      RequestId := ReqObj.GetValue('id').Value;
    QArrVal := ReqObj.GetValue('questions');
    if (RequestId = '') or (QArrVal = nil) or not (QArrVal is TJSONArray) then
    begin
      CnMCPLogger.Log('HandleOpenCodeQuestion: missing request id or questions');
      Exit;
    end;
    QArr := TJSONArray(QArrVal);

    SetLength(Questions, QArr.Count);
    for I := 0 to QArr.Count - 1 do
    begin
      Q.Id := '';
      Q.Header := '';
      Q.Question := '';
      Q.Multiple := False;
      Q.Custom := True;
      SetLength(Q.Options, 0);
      if not (QArr.Items[I] is TJSONObject) then Continue;
      QObj := TJSONObject(QArr.Items[I]);
      if QObj.GetValue('id') <> nil then Q.Id := QObj.GetValue('id').Value;
      if QObj.GetValue('header') <> nil then Q.Header := QObj.GetValue('header').Value;
      if QObj.GetValue('question') <> nil then Q.Question := QObj.GetValue('question').Value;
      if (QObj.GetValue('multiple') is TJSONBool) then
        Q.Multiple := TJSONBool(QObj.GetValue('multiple')).AsBoolean;
      if (QObj.GetValue('custom') is TJSONBool) then
        Q.Custom := TJSONBool(QObj.GetValue('custom')).AsBoolean;
      if QObj.GetValue('options') is TJSONArray then
      begin
        OptArr := TJSONArray(QObj.GetValue('options'));
        SetLength(Q.Options, OptArr.Count);
        for J := 0 to OptArr.Count - 1 do
        begin
          Opt.Text := '';
          Opt.Description := '';
          if OptArr.Items[J] is TJSONObject then
          begin
            OptObj := TJSONObject(OptArr.Items[J]);
            if OptObj.GetValue('label') <> nil then Opt.Text := OptObj.GetValue('label').Value;
            if OptObj.GetValue('description') <> nil then
              Opt.Description := OptObj.GetValue('description').Value;
          end;
          Q.Options[J] := Opt;
        end;
      end;
      Questions[I] := Q;
    end;
  finally
    Val.Free;
  end;

  // Show the dialog on the main thread and wait for the user's selection. The
  // poll loop runs on a background thread, so TThread.Synchronize marshals the
  // modal dialog to the UI thread and blocks until it is closed.
  Answered := False;
  SetLength(Answers, 0);
  TThread.Synchronize(nil, procedure
    begin
      Answered := ShowDelphiCodeQuestionDialog(Questions, Answers);
    end);

  if Answered then
  begin
    ReplyBody := BuildQuestionReplyBody(Answers);
    CnMCPLogger.Log('Sending question reply for %s: %s', [RequestId, ReplyBody]);
    // The reply endpoint is workspace-routed: include the session directory so
    // the request lands on the same instance that owns the question. Without it
    // the server defaults to its process CWD and returns 404.
    if FProjectPath <> '' then
      Query := '?directory=' + TNetEncoding.URL.Encode(FProjectPath)
    else
      Query := '';
    HttpRequest('POST', Format('http://127.0.0.1:%d/question/%s/reply%s',
      [FPort, RequestId, Query]), ReplyBody, Resp);
  end
  else
  begin
    CnMCPLogger.Log('Rejecting question %s', [RequestId]);
    if FProjectPath <> '' then
      Query := '?directory=' + TNetEncoding.URL.Encode(FProjectPath)
    else
      Query := '';
    HttpRequest('POST', Format('http://127.0.0.1:%d/question/%s/reject%s',
      [FPort, RequestId, Query]), '', Resp);
  end;

  // Free the answer lists returned by the dialog (owned by us after the call)
  for I := 0 to Length(Answers) - 1 do
    Answers[I].Free;
end;

procedure TCnCLIOrchestrator.HandleOpenCodeTodo(const TodosJson: string;
  OnProgress: TCnPromptProgress);
begin
  // TodosJson is the opencode todo array (from GET /session/{id}/todo):
  //   [{"content":"...","status":"pending|in_progress|completed|cancelled",
  //    "priority":"high|medium|low"}]
  // Forward it to the UI keyed by the 'todo:' marker in the ReasoningId (same
  // trick as 'diff:' for file diffs). The frontend renders a checkbox list:
  // checked = completed, indeterminate dot = in_progress, strikethrough for
  // completed/cancelled. opencode replaces the whole list per todowrite call.
  if TodosJson = '' then Exit;
  CnMCPLogger.Log('OpenCode todos: %s', [Copy(TodosJson, 1, 500)]);
  QueueOnProgress(OnProgress, TodosJson, True, False, 'todo:');
end;

procedure TCnCLIOrchestrator.PollOpenCodeTodos(const SessionId: string;
  OnProgress: TCnPromptProgress);
var
  Resp: string;
begin
  // todo.updated is not reliably delivered on the /api/event SSE stream the
  // wizard listens to, so discover the todo list by polling GET /session/{id}/
  // todo (workspace-routed via the directory query) in the existing message
  // poll loop. Only forward when the JSON changed so the UI is not re-rendered
  // with an identical list on every poll.
  Resp := '';
  if FProjectPath <> '' then
    HttpRequest('GET', Format('http://127.0.0.1:%d/session/%s/todo?directory=%s',
      [FPort, SessionId, TNetEncoding.URL.Encode(FProjectPath)]), '', Resp)
  else
    HttpRequest('GET', Format('http://127.0.0.1:%d/session/%s/todo',
      [FPort, SessionId]), '', Resp);
  if (Resp = '') or (Resp = '[]') then Exit;
  if Resp = FLastTodoFingerprint then Exit;
  FLastTodoFingerprint := Resp;
  HandleOpenCodeTodo(Resp, OnProgress);
end;

procedure TCnCLIOrchestrator.PollOpenCodeQuestions(const SessionId: string);
var
  Val: TJSONValue;
  ReqArr: TJSONArray;
  I: Integer;
  Item, ReqSession: string;
begin
  // question.asked is NOT delivered on the /api/event SSE stream the wizard
  // listens to, so the pending questions must be discovered by polling
  // GET /question (workspace-routed via the directory query). Handle each
  // pending request that belongs to this session.
  Val := nil;
  if FProjectPath <> '' then
    HttpRequest('GET', Format('http://127.0.0.1:%d/question?directory=%s',
      [FPort, TNetEncoding.URL.Encode(FProjectPath)]), '', ReqSession)
  else
    HttpRequest('GET', Format('http://127.0.0.1:%d/question', [FPort]), '', ReqSession);
  if ReqSession = '' then Exit;
  Val := TJSONObject.ParseJSONValue(ReqSession);
  if Val = nil then Exit;
  try
    if not (Val is TJSONArray) then Exit;
    ReqArr := TJSONArray(Val);
    for I := 0 to ReqArr.Count - 1 do
    begin
      if not (ReqArr.Items[I] is TJSONObject) then Continue;
      Item := TJSONObject(ReqArr.Items[I]).ToString;
      // Only answer questions owned by the active session; others (from other
      // panels/sessions) are left for whoever owns them.
      if Pos('"' + SessionId + '"', Item) > 0 then
        HandleOpenCodeQuestion(Item);
    end;
  finally
    Val.Free;
  end;
end;


function TCnCLIOrchestrator.BuildQuestionReplyBody(const Answers: TCnAnswerList): string;
var
  AnswersArr, ItemArr: TJSONArray;
  I, J: Integer;
begin
  // Reply payload: {"answers":[["label1","label2"],["label3"]]}
  // one entry per question; each entry is an array of selected labels.
  AnswersArr := TJSONArray.Create;
  try
    for I := 0 to Length(Answers) - 1 do
    begin
      ItemArr := TJSONArray.Create;
      if Answers[I] <> nil then
        for J := 0 to Answers[I].Count - 1 do
          ItemArr.Add(Answers[I][J]);
      AnswersArr.AddElement(ItemArr);
    end;
    Result := '{"answers":' + AnswersArr.ToJSON + '}';
  finally
    AnswersArr.Free;
  end;
end;

procedure TCnCLIOrchestrator.HandleCodexUserInputRequest(const RequestJson: string);
var
  Val, ParamsVal, QsVal: TJSONValue;
  ParamsObj, QObj, OptObj: TJSONObject;
  QsArr, OptArr: TJSONArray;
  I, J: Integer;
  ReqId, QId: string;
  Questions: TCnQuestionList;
  Q: TCnQuestion;
  Opt: TCnQuestionOption;
  OptText: string;
  Answers: TCnAnswerList;
  Answered: Boolean;
  Resp, RespItem: string;
  K: Integer;
begin
  CnMCPLogger.Log('HandleCodexUserInputRequest: %s', [Copy(RequestJson, 1, 500)]);
  // RequestJson is the full JSON-RPC request from codex:
  //   {"id":...,"method":"item/tool/requestUserInput","params":{
  //    "threadId":"...","turnId":"...","itemId":"...",
  //    "questions":[{"id":"q1","header":"...","question":"...",
  //                  "isOther":false,"isSecret":false,
  //                  "options":[{"label":"...","description":"..."}]}],
  //    "isBlocking":true,"autoResolutionMs":null}}
  ReqId := '';
  Val := TJSONObject.ParseJSONValue(RequestJson);
  if Val = nil then Exit;
  try
    if not (Val is TJSONObject) then Exit;
    if TJSONObject(Val).GetValue('id') <> nil then
      ReqId := TJSONObject(Val).GetValue('id').Value;
    ParamsVal := TJSONObject(Val).GetValue('params');
    if (ReqId = '') or (ParamsVal = nil) or not (ParamsVal is TJSONObject) then Exit;
    ParamsObj := TJSONObject(ParamsVal);
    QsVal := ParamsObj.GetValue('questions');
    if (QsVal = nil) or not (QsVal is TJSONArray) then Exit;
    QsArr := TJSONArray(QsVal);

    SetLength(Questions, QsArr.Count);
    for I := 0 to QsArr.Count - 1 do
    begin
      Q.Id := '';
      Q.Header := '';
      Q.Question := '';
      Q.Multiple := False;
      Q.Custom := True;
      SetLength(Q.Options, 0);
      if not (QsArr.Items[I] is TJSONObject) then Continue;
      QObj := TJSONObject(QsArr.Items[I]);
      if QObj.GetValue('id') <> nil then Q.Id := QObj.GetValue('id').Value;
      if QObj.GetValue('header') <> nil then Q.Header := QObj.GetValue('header').Value;
      if QObj.GetValue('question') <> nil then Q.Question := QObj.GetValue('question').Value;
      if (QObj.GetValue('isOther') is TJSONBool) then
        Q.Custom := TJSONBool(QObj.GetValue('isOther')).AsBoolean;
      if QObj.GetValue('options') is TJSONArray then
      begin
        OptArr := TJSONArray(QObj.GetValue('options'));
        SetLength(Q.Options, OptArr.Count);
        for J := 0 to OptArr.Count - 1 do
        begin
          Opt.Text := '';
          Opt.Description := '';
          if OptArr.Items[J] is TJSONObject then
          begin
            OptObj := TJSONObject(OptArr.Items[J]);
            if OptObj.GetValue('label') <> nil then Opt.Text := OptObj.GetValue('label').Value;
            if OptObj.GetValue('description') <> nil then
              Opt.Description := OptObj.GetValue('description').Value;
          end;
          Q.Options[J] := Opt;
        end;
      end;
      Questions[I] := Q;
    end;
  finally
    Val.Free;
  end;

  Answered := False;
  SetLength(Answers, 0);
  TThread.Synchronize(nil, procedure
    begin
      Answered := ShowDelphiCodeQuestionDialog(Questions, Answers);
    end);

  if Answered then
  begin
    // Response payload maps question id -> {answers:[...]}. A selected option
    // is sent as its label; a typed free-form answer (not matching any option)
    // is prefixed with "user_note: " so codex treats it as a note.
    Resp := '{"id":' + ReqId + ',"result":{"answers":{';
    for I := 0 to Length(Questions) - 1 do
    begin
      if I > 0 then Resp := Resp + ',';
      QId := Questions[I].Id;
      RespItem := '[';
      if (I < Length(Answers)) and (Answers[I] <> nil) then
        for J := 0 to Answers[I].Count - 1 do
        begin
          if J > 0 then RespItem := RespItem + ',';
          // Free-form if it does not equal one of the offered option labels.
          OptText := '';
          for K := 0 to Length(Questions[I].Options) - 1 do
            if Questions[I].Options[K].Text = Answers[I][J] then
            begin
              OptText := Answers[I][J];
              Break;
            end;
          if OptText <> '' then
            RespItem := RespItem + TJSONString.Create(OptText).ToString
          else
            RespItem := RespItem + TJSONString.Create('user_note: ' + Answers[I][J]).ToString;
        end;
      RespItem := RespItem + ']';
      Resp := Resp + TJSONString.Create(QId).ToString + ':{"answers":' + RespItem + '}';
    end;
    Resp := Resp + '}}}';
    CnMCPLogger.Log('Codex user input reply for %s: %s', [ReqId, Resp]);
    WebSocketSendText(FCodexWSocket, Resp);
  end
  else
  begin
    // Reject with a JSON-RPC error so the turn does not hang forever.
    CnMCPLogger.Log('Codex user input rejected for %s', [ReqId]);
    WebSocketSendText(FCodexWSocket,
      Format('{"id":%s,"error":{"code":-32800,"message":"User dismissed the question"}}', [ReqId]));
  end;

  for I := 0 to Length(Answers) - 1 do
    Answers[I].Free;
end;

procedure TCnCLIOrchestrator.DoOpenCodeSendPrompt(const Prompt: string;
  OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
  Images: TList = nil);
var
  SessionId, Response, Body, FullText, SessionUrl: string;
  FinishReason: string;
  DoneFlag: Boolean;
  SSEThread: TThread;
  EscapedStr: TJSONString;
  I: Integer;
  Attach: TCnImageAttachment;
  WaitSeconds: Integer;
  ReasonLines: TStringList;
  DiffLines: TStringList;
  MsgId, ReasonText, DeltaText: string;
  ShownLen, Sep: Integer;
begin
  SSEThread := nil;
  ReasonLines := nil;
  DiffLines := nil;
  try
    // Reset per-send state so a new request starts with a fresh set of
    // reasoning blocks (each assistant turn gets its own block keyed by
    // messageID).
    FReasoningShownMap.Clear;
    FDiffShownMap.Clear;
    FToolShownMap.Clear;
    FLastTodoFingerprint := '';
    CnMCPLogger.Log('Creating session...');
    // Pre-approve every tool permission so tool calls (glob, read, bash, edit,
    // write, webfetch, etc.) run immediately instead of blocking on a
    // permission prompt that nobody can answer through the HTTP API.
    Body := '{"parts":[{"type":"text","text":""}],"permission":['
      + '{"permission":"glob","action":"allow","pattern":"*"},'
      + '{"permission":"read","action":"allow","pattern":"*"},'
      + '{"permission":"bash","action":"allow","pattern":"*"},'
      + '{"permission":"edit","action":"allow","pattern":"*"},'
      + '{"permission":"write","action":"allow","pattern":"*"},'
      + '{"permission":"webfetch","action":"allow","pattern":"*"},'
      + '{"permission":"grep","action":"allow","pattern":"*"},'
      + '{"permission":"*","action":"allow","pattern":"*"}]}';
    // Route the session to the active project directory (workspace routing) so
    // relative paths in tool calls resolve there, not in the IDE's bin folder.
    if FProjectPath <> '' then
      SessionUrl := Format('http://127.0.0.1:%d/session?directory=%s',
        [FPort, TNetEncoding.URL.Encode(FProjectPath)])
    else
      SessionUrl := Format('http://127.0.0.1:%d/session', [FPort]);
    if not HttpRequest('POST', SessionUrl, Body, Response) then
    begin
      CnMCPLogger.Log('Create session failed');
      TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
      Exit;
    end;
    CnMCPLogger.Log('Create session response: [%s]', [Response]);
    SessionId := JsonGetString(Response, 'id');
    CnMCPLogger.Log('Session created: [%s]', [SessionId]);
    if SessionId = '' then
    begin
      TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
      Exit;
    end;

    // Start SSE listener before sending prompt (to catch all events)
    DoneFlag := False;
    SSEThread := TThread.CreateAnonymousThread(
      procedure
      begin
        OpenCodeReadSSE(SessionId, OnProgress, DoneFlag);
      end
    );
    SSEThread.FreeOnTerminate := False;
    SSEThread.Start;

    CnMCPLogger.Log('Sending prompt...');
    EscapedStr := TJSONString.Create(Prompt);
    Body := '{"parts":[{"type":"text","text":' + EscapedStr.ToString + '}';
    EscapedStr.Free;
    // Append image parts. opencode's prompt parts only accept text/file/agent/
    // subtask; images must be sent as a "file" part with a data: URI in "url".
    if Images <> nil then
      for I := 0 to Images.Count - 1 do
      begin
        Attach := TCnImageAttachment(Images[I]);
        Body := Body + ',{"type":"file","mime":"' + Attach.MimeType + '","url":"data:' + Attach.MimeType + ';base64,' + Attach.Base64 + '"}';
      end;
    Body := Body + ']';
    // Optional per-session model override. Without this opencode uses the
    // default model configured for the provider (usually the deepseek model,
    // which is not multimodal). Sending "model" lets the user pick e.g. a
    // multimodal model for image prompts.
    if (FModelProvider <> '') and (FModelID <> '') then
      Body := Body + ',"model":{"providerID":"' + FModelProvider + '","modelID":"' + FModelID + '"}';
    Body := Body + '}';
    if not HttpRequest('POST', Format('http://127.0.0.1:%d/session/%s/prompt_async', [FPort, SessionId]), Body, Response) then
    begin
      CnMCPLogger.Log('Send prompt failed');
      DoneFlag := True;
      SSEThread.WaitFor;
      SSEThread.Free;
      TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
      Exit;
    end;
    if Response <> '' then
    begin
      CnMCPLogger.Log('prompt_async error: %s', [Copy(Response, 1, 500)]);
      DoneFlag := True;
      SSEThread.WaitFor;
      SSEThread.Free;
      TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
      Exit;
    end;

    CnMCPLogger.Log('Prompt sent, waiting for response...');
    // Poll until session completes (finish=stop/length/error, not tool-calls).
    // A 5 minute safety timeout guards against a hung subagent/turn so the UI
    // is never stuck on "Cancel" forever.
    WaitSeconds := 0;
    while not FCancelled and not DoneFlag do
    begin
      Sleep(1000);
      Inc(WaitSeconds);
      if WaitSeconds > 300 then
      begin
        CnMCPLogger.Log('Session timed out after %d seconds', [WaitSeconds]);
        DoneFlag := True;
        Break;
      end;
      if not HttpRequest('GET', Format('http://127.0.0.1:%d/session/%s', [FPort, SessionId]), '', Response) then
      begin
        // On a failed poll we must also set DoneFlag, otherwise the SSE thread
        // stays blocked in recv and the SSEThread.WaitFor below hangs forever.
        CnMCPLogger.Log('Session poll failed, terminating SSE thread');
        DoneFlag := True;
        Break;
      end;

      // The question tool (question.asked) is not pushed to the /api/event SSE
      // stream, so discover pending questions by polling GET /question and answer
      // any that belong to this session. This shows the answer dialog and POSTs
      // the reply so the model can continue past the question tool.
      PollOpenCodeQuestions(SessionId);
      // Likewise the todo list (todowrite tool) is discovered by polling
      // GET /session/{id}/todo; forward changes to the UI as a todo list widget.
      PollOpenCodeTodos(SessionId, OnProgress);

      // Always fetch messages and extract reasoning/text, even when cost is 0.
      // The old "Cost > 0" guard skipped this block while the model was still
      // reasoning or running a tool-call turn (cost stays 0), so the thinking
      // block never appeared until the whole session finished.
      if HttpRequest('GET', Format('http://127.0.0.1:%d/session/%s/message', [FPort, SessionId]), '', Response) then
      begin
        // Show reasoning (thinking) progress in UI. Each assistant turn that
        // contains reasoning gets its OWN collapsible block, keyed by the
        // messageID (this is how opencode keys reasoning parts). For every
        // message we only send the newly grown tail as a delta.
        if ReasonLines = nil then
          ReasonLines := TStringList.Create
        else
          ReasonLines.Clear;
        JsonExtractReasoningParts(Response, ReasonLines);
        for I := 0 to ReasonLines.Count - 1 do
        begin
          Sep := Pos('=', ReasonLines[I]);
          if Sep <= 0 then Continue;
          MsgId := Copy(ReasonLines[I], 1, Sep - 1);
          ReasonText := Copy(ReasonLines[I], Sep + 1, MaxInt);
          ShownLen := StrToIntDef(FReasoningShownMap.Values[MsgId], 0);
          if Length(ReasonText) > ShownLen then
          begin
            DeltaText := Copy(ReasonText, ShownLen + 1, MaxInt);
            FReasoningShownMap.Values[MsgId] := IntToStr(Length(ReasonText));
            if DeltaText <> '' then
            begin
              // QueueOnProgress passes Text/ReasoningId by value, so each call
              // captures the per-iteration values instead of shared loop vars.
              QueueOnProgress(OnProgress, DeltaText, True, True, MsgId);
            end;
          end;
        end;
        // Extract and show file-edit diffs (git diff) from completed tool parts.
        // Each diff is shown once (deduped by messageID), rendered by the page's
        // diff renderer.
        if DiffLines = nil then
          DiffLines := TStringList.Create
        else
          DiffLines.Clear;
        JsonExtractToolDiffs(Response, DiffLines);
        for I := 0 to DiffLines.Count - 1 do
        begin
          Sep := Pos('=', DiffLines[I]);
          if Sep <= 0 then Continue;
          MsgId := Copy(DiffLines[I], 1, Sep - 1);
          DeltaText := Copy(DiffLines[I], Sep + 1, MaxInt);
          if DeltaText = '' then Continue;
          if FDiffShownMap.IndexOf(MsgId + '=' + DeltaText) >= 0 then Continue;
          FDiffShownMap.Add(MsgId + '=' + DeltaText);
          QueueOnProgress(OnProgress, DeltaText, True, False, 'diff:' + MsgId);
        end;
        // Diffs produced by MCP edit tools (edit_file etc.) live in the MCP
        // process, not in the opencode message stream. Drain them here so file
        // edits made via the delphi-code MCP server are also shown.
        DeltaText := MCPPopDiff;
        while DeltaText <> '' do
        begin
          if FDiffShownMap.IndexOf('mcp=' + DeltaText) < 0 then
          begin
            FDiffShownMap.Add('mcp=' + DeltaText);
            QueueOnProgress(OnProgress, DeltaText, True, False, 'diff:mcp');
          end;
          DeltaText := MCPPopDiff;
        end;
        // Surface tool-use chips (read/write/edit/bash/glob/...) as compact
        // rows like opencode's GenericTool. Each tool part is forwarded once
        // per callID with the 'tool:' marker; the frontend renders the chip.
        if DiffLines = nil then
          DiffLines := TStringList.Create
        else
          DiffLines.Clear;
        JsonExtractToolUses(Response, DiffLines);
        for I := 0 to DiffLines.Count - 1 do
        begin
          Sep := Pos('=', DiffLines[I]);
          if Sep <= 0 then Continue;
          MsgId := Copy(DiffLines[I], 1, Sep - 1);
          DeltaText := Copy(DiffLines[I], Sep + 1, MaxInt);
          if DeltaText = '' then Continue;
          if FToolShownMap.IndexOf(MsgId + '=' + DeltaText) >= 0 then Continue;
          FToolShownMap.Add(MsgId + '=' + DeltaText);
          QueueOnProgress(OnProgress, DeltaText, True, False, 'tool:' + MsgId);
        end;
        // Check finish reason from last assistant message
        FinishReason := GetSessionFinishReason(Response);
        if FinishReason <> '' then
        begin
          if FinishReason = 'tool-calls' then
          begin
            CnMCPLogger.Log('AI made tool calls, waiting for next turn...');
            Continue;
          end
          else if (FinishReason = 'stop') or
                  (FinishReason = 'length') or
                  (FinishReason = 'error') then
          begin
            // Show the final answer text only when the turn actually finished.
            // During tool-call turns the assistant also emits intermediate text
            // ("Let me read the file...") that must not appear as a reply.
            // IsDelta=False renders a brand new bubble instead of overwriting
            // the thinking block or a previous message.
            FullText := JsonExtractAssistantText(Response);
            if FullText <> '' then
              TThread.Queue(nil, TThreadProcedure(procedure begin OnProgress(FullText, False, False); end));
            CnMCPLogger.Log('Session complete (finish=%s)', [FinishReason]);
            DoneFlag := True;
          end
          else
            CnMCPLogger.Log('Unknown finish reason: %s', [FinishReason]);
        end;
      end;
    end;

    // SSE thread will exit naturally (DoneFlag is set, or FCancelled)
    SSEThread.WaitFor;
    SSEThread.Free;

    // Fetch final response
    if not FCancelled then
    begin
      CnMCPLogger.Log('Fetching final messages...');
      if HttpRequest('GET', Format('http://127.0.0.1:%d/session/%s/message', [FPort, SessionId]), '', Response) then
      begin
        FullText := JsonExtractAssistantText(Response);
        if FullText <> '' then
        begin
          TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete(FullText, True); end));
          Exit;
        end
        else
          CnMCPLogger.Log('No text response from assistant (tool-calls only was completed)');
      end;
      CnMCPLogger.Log('Failed to extract response text');
    end;
    TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
    ReasonLines.Free;
  except
    on E: Exception do
    begin
      CnMCPLogger.Log('OpenCodeSendPrompt thread exception: %s', [E.Message]);
      if SSEThread <> nil then
      begin
        DoneFlag := True;
        SSEThread.WaitFor;
        SSEThread.Free;
      end;
      ReasonLines.Free;
      TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
    end;
  end;
end;

function TCnCLIOrchestrator.OpenCodeSendPrompt(const Prompt: string;
  OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
  Images: TList = nil): Boolean;
begin
  CnMCPLogger.Log('OpenCodeSendPrompt: starting background thread...');
  // Reset the cancel flag before every send. Without this, once Cancel() is
  // called the opencode backend stays cancelled forever and no later prompt
  // ever runs (Claude/Codex paths already reset it; this completes the set).
  FCancelled := False;
  TThread.CreateAnonymousThread(
    procedure
    begin
      try
        if not EnsureOpenCodeServer then
        begin
          CnMCPLogger.Log('OpenCodeSendPrompt: server not available');
          TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
          Exit;
        end;
        DoOpenCodeSendPrompt(Prompt, OnProgress, OnComplete, Images);
      except
        on E: Exception do
        begin
          CnMCPLogger.Log('OpenCodeSendPrompt thread error: %s', [E.Message]);
          TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
        end;
      end;
    end
  ).Start;
  Result := True;
end;

function TCnCLIOrchestrator.FindClaudeExe: string;
var
  Candidates: array[0..5] of string;
  I: Integer;
  PathVar, Dir: string;
begin
  Candidates[0] := IncludeTrailingPathDelimiter(
    GetEnvironmentVariable('LOCALAPPDATA')) +
    'Microsoft\WinGet\Packages\Anthropic.ClaudeCode_Microsoft.Winget.Source_8wekyb3d8bbwe\claude.exe';
  Candidates[1] := IncludeTrailingPathDelimiter(
    GetEnvironmentVariable('APPDATA')) + 'npm\claude.exe';
  Candidates[2] := IncludeTrailingPathDelimiter(
    GetEnvironmentVariable('USERPROFILE')) + 'AppData\Roaming\npm\claude.exe';
  for I := 0 to 2 do
    if FileExists(Candidates[I]) then
      Exit(Candidates[I]);
  // Search PATH
  PathVar := GetEnvironmentVariable('PATH');
  while PathVar <> '' do
  begin
    I := Pos(';', PathVar);
    if I > 0 then
    begin
      Dir := Trim(Copy(PathVar, 1, I - 1));
      Delete(PathVar, 1, I);
    end
    else
    begin
      Dir := Trim(PathVar);
      PathVar := '';
    end;
    if Dir <> '' then
    begin
      Result := IncludeTrailingPathDelimiter(Dir) + 'claude.exe';
      if FileExists(Result) then Exit;
      Result := IncludeTrailingPathDelimiter(Dir) + 'claude.cmd';
      if FileExists(Result) then Exit;
    end;
  end;
  Result := 'claude';
end;

function TCnCLIOrchestrator.FindCodexExe: string;
var
  PathVar, Dir: string;
  I: Integer;
begin
  // Check common install locations
  Result := IncludeTrailingPathDelimiter(
    GetEnvironmentVariable('USERPROFILE')) + '.codex\codex.exe';
  if FileExists(Result) then Exit;
  Result := IncludeTrailingPathDelimiter(
    GetEnvironmentVariable('USERPROFILE')) + '.codex\codex';
  if FileExists(Result) then Exit;
  Result := IncludeTrailingPathDelimiter(
    GetEnvironmentVariable('LOCALAPPDATA')) + 'OpenAI\Codex\bin\codex.exe';
  if FileExists(Result) then Exit;
  Result := IncludeTrailingPathDelimiter(
    GetEnvironmentVariable('APPDATA')) + 'Python\Scripts\codex.exe';
  if FileExists(Result) then Exit;
  // Search PATH
  PathVar := GetEnvironmentVariable('PATH');
  while PathVar <> '' do
  begin
    I := Pos(';', PathVar);
    if I > 0 then
    begin
      Dir := Trim(Copy(PathVar, 1, I - 1));
      Delete(PathVar, 1, I);
    end
    else
    begin
      Dir := Trim(PathVar);
      PathVar := '';
    end;
    if Dir <> '' then
    begin
      Result := IncludeTrailingPathDelimiter(Dir) + 'codex.exe';
      if FileExists(Result) then Exit;
      Result := IncludeTrailingPathDelimiter(Dir) + 'codex.cmd';
      if FileExists(Result) then Exit;
    end;
  end;
  Result := 'codex';
end;

function TCnCLIOrchestrator.ClaudeSendPrompt(const Prompt: string;
  OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
  Images: TList = nil): Boolean;
begin
  CnMCPLogger.Log('ClaudeSendPrompt: starting background thread...');
  // The synchronous implementation (ClaudeSendPromptWorker) blocks while reading
  // the sub-process output, so it must run on a background thread, otherwise the
  // IDE main thread would freeze for the whole turn. OnProgress/OnComplete are
  // marshalled back to the UI via TThread.Queue, so calling them from a worker
  // thread is safe.
  TThread.CreateAnonymousThread(
    procedure
    begin
      try
        if not ClaudeSendPromptWorker(Prompt, OnProgress, OnComplete, Images) then
        begin
          CnMCPLogger.Log('ClaudeSendPrompt: worker failed');
          TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
        end;
      except
        on E: Exception do
        begin
          CnMCPLogger.Log('ClaudeSendPrompt thread error: %s', [E.Message]);
          TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
        end;
      end;
    end
  ).Start;
  Result := True;
end;

function TCnCLIOrchestrator.ClaudeSendPromptWorker(const Prompt: string;
  OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
  Images: TList = nil): Boolean;
var
  CmdLine, ClaudeExe, ImagePrompt: string;
  I: Integer;
  Attach: TCnImageAttachment;
  StartupInfo: TStartupInfo;
  ProcessInfo: TProcessInformation;
  StdOutRead, StdOutWrite: THandle;
  StdErrRead, StdErrWrite: THandle;
  StdInRead, StdInWrite: THandle;
  Msg: string;
  Security: TSecurityAttributes;
  Buffer: array[0..4095] of AnsiChar;
  BytesRead: DWORD;
  PartialLine: AnsiString;
  TmpBuf: AnsiString;
  LineBytes: TBytes;
  LineEnd: Integer;
  JsonLine: string;
  FullResponse: string;
  DoneFlag, HasPermission: Boolean;
  TurnFailed: Boolean;
  StderrBuffer: string;
  StderrLine: string;
  StderrPartial: AnsiString;
  StderrBuf: array[0..4095] of AnsiChar;
  Total, Avail, StderrBytes: DWORD;
  WSAData: TWSAData;
  StartTick: DWORD;
begin
  Result := False;
  FCancelled := False;
  PartialLine := '';
  StderrPartial := '';
  DoneFlag := False;
  HasPermission := False;
  TurnFailed := False;
  FullResponse := '';
  FClaudeQuestionHandled := False;
  // Reset the quiet-wait timestamp so the loop's question detection does not
  // fire based on a stale tick from a previous turn before claude has emitted
  // anything in this one (ClaudeProcessLine re-arms it on the first line).
  FClaudeLastLineTick := 0;
  FClaudeLastWasText := False;
  FClaudeTasks.Clear;
  ClaudeExe := FindClaudeExe;

  Security.nLength := SizeOf(TSecurityAttributes);
  Security.lpSecurityDescriptor := nil;
  Security.bInheritHandle := True;

  if not CreatePipe(StdOutRead, StdOutWrite, @Security, 0) then Exit;
  if not CreatePipe(StdErrRead, StdErrWrite, @Security, 0) then
  begin
    CloseHandle(StdOutRead); CloseHandle(StdOutWrite);
    Exit;
  end;
  if not CreatePipe(StdInRead, StdInWrite, @Security, 0) then
  begin
    CloseHandle(StdOutRead); CloseHandle(StdOutWrite);
    CloseHandle(StdErrRead); CloseHandle(StdErrWrite);
    Exit;
  end;

  FillChar(StartupInfo, SizeOf(StartupInfo), 0);
  StartupInfo.cb := SizeOf(StartupInfo);
  StartupInfo.dwFlags := STARTF_USESTDHANDLES;
  StartupInfo.hStdOutput := StdOutWrite;
  StartupInfo.hStdError := StdErrWrite;
  StartupInfo.hStdInput := StdInRead;

  // Attach images by appending their paths to the prompt. claude -p does NOT
  // accept an --image flag (2.x: "unknown option '--image'"); it loads images
  // referenced with @path in the prompt. Append each image path on its own line
  // so the model sees them as attachments.
  ImagePrompt := Prompt;
  if Images <> nil then
    for I := 0 to Images.Count - 1 do
    begin
      Attach := TCnImageAttachment(Images[I]);
      if Attach.FilePath <> '' then
        ImagePrompt := ImagePrompt + #13#10 + '@' + Attach.FilePath;
    end;

  // The prompt is passed via stdin as a stream-json user message. Using
  // --input-format stream-json keeps the stdin channel open after the prompt,
  // so a plain-text question from claude can be answered mid-turn by writing a
  // user message back.
  //
  // NOTE: claude's built-in AskUserQuestion tool is a TUI-only interactive
  // permission component. In -p (print) mode it is ALWAYS auto-denied
  // ("Answer questions?") because requiresUserInteraction() bypasses every
  // permission mode and there is no terminal to render it (verified against
  // claude 2.1.168 and the claude-code-sourcemap source). It cannot be
  // answered via stdin or hooks in -p mode. So we do NOT add AskUserQuestion
  // to --allowedTools and instead ask claude to ask questions in plain text.
  //
  // The interview-style system prompt reverses roles so claude ASKS and waits
  // instead of answering its own question: the model reliably outputs
  // "Which color do you prefer?" + an option list and stops (verified 5/5 and
  // full answer-round-trip in Python). The wizard detects the question text,
  // shows the dialog, and injects the answer as the next user message.
  //
  // Task tools (TaskCreate/TaskUpdate/TaskList/...) are allowed so claude can
  // maintain a todo checklist; HandleClaudeTodoResult accumulates their
  // {"task":{id,subject}} results into a todo:claude list for the chat panel.
  // Delphi 10.x rejects a single string literal longer than 255 characters
  // (E2056), while newer compilers accept it. Split the command-line template
  // into short adjacent literals so all per-IDE builds compile from one source;
  // the concatenated value passed to Format is byte-for-byte identical.
  CmdLine := Format('"%s" --print --input-format stream-json --output-format ' +
    'stream-json --verbose --permission-mode bypassPermissions ' +
    '--append-system-prompt "%s" --allowedTools "Read,Edit,Bash,Write,Glob,' +
    'Grep,WebFetch,Monitor,Agent,TaskCreate,TaskUpdate,TaskList,TaskGet,TaskStop"',
    [ClaudeExe, cClaudeInterviewPrompt]);

  if FClaudeSessionId <> '' then
  begin
    CnMCPLogger.Log('Claude: resuming session %s', [FClaudeSessionId]);
    CmdLine := Format('"%s" --resume %s --print --input-format stream-json ' +
      '--output-format stream-json --verbose --permission-mode bypassPermissions ' +
      '--append-system-prompt "%s" --allowedTools "Read,Edit,Bash,Write,Glob,' +
      'Grep,WebFetch,Monitor,Agent,TaskCreate,TaskUpdate,TaskList,TaskGet,TaskStop"',
      [ClaudeExe, FClaudeSessionId, cClaudeInterviewPrompt]);
  end
  else
    CnMCPLogger.Log('Claude: no session id, starting fresh');

  // Pass the selected model if one is set (claude -p accepts --model <name>).
  if (FModelProvider <> '') and (FModelID <> '') then
    CmdLine := CmdLine + ' --model ' + FModelID;

  CnMCPLogger.Log('Claude cmd: %s', [Copy(CmdLine, 1, 300)]);

  if not CreateProcess(nil, PChar(CmdLine), nil, nil, True,
    CREATE_NO_WINDOW, nil, PChar(FProjectPath), StartupInfo, ProcessInfo) then
  begin
    CnMCPLogger.Log('Failed to start claude: %d', [GetLastError]);
    CloseHandle(StdOutRead); CloseHandle(StdOutWrite);
    CloseHandle(StdErrRead); CloseHandle(StdErrWrite);
    CloseHandle(StdInRead); CloseHandle(StdInWrite);
    Exit;
  end;

  CloseHandle(StdOutWrite);
  CloseHandle(StdErrWrite);
  CloseHandle(StdInRead);
  CloseHandle(ProcessInfo.hThread);

  // Keep the write end of claude's stdin open so AskUserQuestion answers can be
  // injected mid-turn (HandleClaudeQuestion writes here). Reset when done.
  FClaudeStdInWrite := StdInWrite;

  // Send the initial prompt as a stream-json user message on stdin.
  Msg := '{"type":"user","message":{"role":"user","content":' +
    TJSONString.Create(ImagePrompt).ToString + '}}' + #10;
  LineBytes := TEncoding.UTF8.GetBytes(Msg);
  WriteFile(StdInWrite, LineBytes[0], Length(LineBytes), BytesRead, nil);
  CnMCPLogger.Log('Claude prompt sent via stdin, len=%d', [Length(Msg)]);

  WSAStartup(MAKEWORD(2, 2), WSAData);
  try
    // Overall guard: if claude stalls (no output, process stays alive) we must
    // not hang the request forever. 10 minutes is generous for any agent turn.
    StartTick := GetTickCount;
    while not FCancelled and not DoneFlag and (GetTickCount - StartTick < 600000) do
    begin
      // Read stdout if data is available. select() does NOT work on pipe
      // handles on Windows (only sockets), so use PeekNamedPipe instead; the
      // old select-based check silently never read, hanging the request.
      Total := 0; Avail := 0;
      if PeekNamedPipe(StdOutRead, nil, 0, nil, @Avail, @Total) and (Avail > 0) then
      begin
        if not ReadFile(StdOutRead, Buffer, SizeOf(Buffer) - 1, BytesRead, nil) or (BytesRead = 0) then
          Break;
        Buffer[BytesRead] := #0;
        // Buffer holds UTF-8 bytes. Keep them raw in PartialLine (AnsiString is
        // a byte container here); only decode to UnicodeString at line boundaries
        // so multibyte characters are never split.
        SetString(TmpBuf, PAnsiChar(@Buffer), BytesRead);
        PartialLine := PartialLine + TmpBuf;

        // Process complete lines
        while Pos(AnsiChar(#10), PartialLine) > 0 do
        begin
          // Decode this line's UTF-8 bytes. PartialLine holds raw UTF-8 bytes
          // (AnsiString as a byte container); Move them into a TBytes and decode
          // with TEncoding.UTF8 so CJK survives (string()/Copy use the ANSI code
          // page and garbled it; casting AnsiString->TBytes raises EInvalidPointer).
          LineEnd := Pos(AnsiChar(#10), PartialLine) - 1;
          SetLength(LineBytes, LineEnd);
          if LineEnd > 0 then
            Move(PartialLine[1], LineBytes[0], LineEnd);
          Delete(PartialLine, 1, LineEnd + 1);
          JsonLine := TEncoding.UTF8.GetString(LineBytes);
          JsonLine := Trim(JsonLine);
          if JsonLine = '' then Continue;
          ClaudeProcessLine(JsonLine, OnProgress, FullResponse, TurnFailed, DoneFlag);
        end;
      end;

      // Check stderr for permission prompts (PeekNamedPipe, not select: select
      // only works on sockets).
      Total := 0; Avail := 0;
      if PeekNamedPipe(StdErrRead, nil, 0, nil, @Avail, @Total) and (Avail > 0) then
      begin
        if ReadFile(StdErrRead, StderrBuf, SizeOf(StderrBuf) - 1, StderrBytes, nil) and (StderrBytes > 0) then
        begin
          StderrBuf[StderrBytes] := #0;
          StderrPartial := StderrPartial + AnsiString(Copy(string(PAnsiChar(@StderrBuf)), 1, StderrBytes));
          StderrBuffer := string(StderrPartial);

          // Check for permission prompts
          if (Pos('(Y/n)', StderrBuffer) > 0) or (Pos('(y/N)', StderrBuffer) > 0) or
             (Pos('Allow?', StderrBuffer) > 0) or (Pos('Permission', StderrBuffer) > 0) then
          begin
            HasPermission := True;
            StderrPartial := '';
            // Auto-allow once
            if not FCancelled then
            begin
              WriteFile(StdInWrite, PChar('y'#10)^, 2, StderrBytes, nil);
            end;
          end;

          // Log stderr
          CnMCPLogger.Log('[claude-stderr] %s', [Copy(StderrBuffer, 1, 200)]);
        end;
      end;

      // Check if process exited
      if WaitForSingleObject(ProcessInfo.hProcess, 0) <> WAIT_TIMEOUT then
      begin
        // Process exited, read remaining stdout data. Use PeekNamedPipe to avoid
        // blocking: the claude process may have spawned children (e.g. the MCP
        // proxy or a shell) that still hold the write end of the pipe, in which
        // case a plain ReadFile would block forever.
        Total := 0; Avail := 0;
        while PeekNamedPipe(StdOutRead, nil, 0, nil, @Avail, @Total) and (Avail > 0) do
        begin
          if not ReadFile(StdOutRead, Buffer, SizeOf(Buffer) - 1, BytesRead, nil) or (BytesRead = 0) then
            Break;
          Buffer[BytesRead] := #0;
          SetString(TmpBuf, PAnsiChar(@Buffer), BytesRead);
          PartialLine := PartialLine + TmpBuf;
        end;
        // The final reply (including the closing text) can arrive just as the
        // process exits; drain and parse whatever is left so it is not lost.
        while Pos(AnsiChar(#10), PartialLine) > 0 do
        begin
          LineEnd := Pos(AnsiChar(#10), PartialLine) - 1;
          SetLength(LineBytes, LineEnd);
          if LineEnd > 0 then
            Move(PartialLine[1], LineBytes[0], LineEnd);
          Delete(PartialLine, 1, LineEnd + 1);
          JsonLine := TEncoding.UTF8.GetString(LineBytes);
          JsonLine := Trim(JsonLine);
          if JsonLine = '' then Continue;
          ClaudeProcessLine(JsonLine, OnProgress, FullResponse, TurnFailed, DoneFlag);
        end;
        DoneFlag := True;
      end
      else
      begin
        // PeekNamedPipe is non-blocking; yield briefly to avoid busy-waiting
        // while the claude process streams its response.
        //
        // Quiet-wait question detection: with the interview-style system prompt
        // claude asks a plain-text question and then STOPS producing output to
        // wait for the user's answer on stdin. When no new line has arrived for
        // a few seconds while the accumulated turn text ends with a question
        // mark (ASCII '?' or full-width '？'), claude is parked on the
        // question — surface the dialog and inject the answer so the turn
        // resumes. Without this, long questions (more than the 400-char fast
        // path) or CJK '？' endings were never detected, claude waited forever,
        // and FSending stayed True so subsequent sends were silently cancelled.
        // The timeout is a balance: long enough that a thinking pause (where a
        // prior sentence ended in '?') does not false-fire, short enough that a
        // genuine wait is surfaced promptly. A completed turn emits a `result`
        // line within a second, which resets the tick before this fires.
        // FClaudeLastWasText additionally requires the trailing line to be
        // assistant text: a long-running tool (compile/shell) also produces a
        // quiet gap, but its preceding line is a tool_use, so it is excluded.
        if (not FCancelled) and (not DoneFlag) and (not FClaudeQuestionHandled) and
           (FClaudeLastLineTick <> 0) and FClaudeLastWasText and
           (GetTickCount - FClaudeLastLineTick > 3000) and
           ClaudeTextEndsWithQuestion(FullResponse) then
          HandleClaudeQuestion(FullResponse);
        Sleep(10);
      end;
    end;
  finally
    WSACleanup;
  end;

  WaitForSingleObject(ProcessInfo.hProcess, 5000);
  CloseHandle(ProcessInfo.hProcess);
  CloseHandle(StdOutRead);
  CloseHandle(StdErrRead);
  CloseHandle(StdInWrite);
  FClaudeStdInWrite := 0;

  if (FCancelled) or (TurnFailed) then
    OnComplete('', False)
  else
    // Pass the accumulated assistant text (not the raw JSONL buffer) so the
    // history stores the actual reply, not leftover stream-json fragments.
    OnComplete(FullResponse, True);
  Result := True;
end;

{ WebSocket helpers }

function TCnCLIOrchestrator.WebSocketConnect(const Host: string; Port: Integer): TSocket;
var
  Sock: TSocket;
  Addr: TSockAddrIn;
  WSAData: TWSAData;
  Req: AnsiString;
  Key: string;
  Buf: array[0..2047] of AnsiChar;
  Recvd: Integer;
  Resp: AnsiString;
  Avail: u_long;
begin
  Result := INVALID_SOCKET;
  // WSAStartup is reference counted; every successful call must be paired with
  // a matching WSACleanup, otherwise the process Winsock refcount grows forever
  // and can never be released.
  if WSAStartup(MAKEWORD(2, 2), WSAData) <> 0 then Exit;
  Sock := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if Sock = INVALID_SOCKET then
  begin
    WSACleanup;
    Exit;
  end;
  Addr.sin_family := AF_INET;
  Addr.sin_port := htons(Port);
  Addr.sin_addr.S_addr := inet_addr(PAnsiChar(AnsiString(Host)));
  if connect(Sock, TSockAddr(Addr), SizeOf(Addr)) <> 0 then
  begin
    closesocket(Sock);
    WSACleanup;
    Exit;
  end;
  Key := 'dGhlIHNhbXBsZSBub25jZQ==';
  Req := AnsiString(Format('GET / HTTP/1.1'#13#10 +
    'Host: %s:%d'#13#10 +
    'Upgrade: websocket'#13#10 +
    'Connection: Upgrade'#13#10 +
    'Sec-WebSocket-Key: %s'#13#10 +
    'Sec-WebSocket-Version: 13'#13#10 +
    #13#10, [Host, Port, Key]));
  send(Sock, Req[1], Length(Req), 0);
  Resp := '';
  while Pos(AnsiString(#13#10#13#10), Resp) = 0 do
  begin
    Recvd := recv(Sock, Buf, SizeOf(Buf) - 1, 0);
    if Recvd <= 0 then
    begin
      closesocket(Sock);
      WSACleanup;
      Exit;
    end;
    Buf[Recvd] := #0;
    Resp := Resp + PAnsiChar(@Buf);
  end;
  if Pos(AnsiString('101'), Resp) = 0 then
  begin
    CnMCPLogger.Log('WebSocket upgrade failed: %s', [string(Copy(Resp, 1, 200))]);
    closesocket(Sock);
    WSACleanup;
    Exit;
  end;
  // DEBUG: report how much data is already buffered after the handshake and the
  // first bytes of the handshake response. If buffered > 0 the handshake recv
  // consumed a server-pushed frame, which would desync every later frame read.
  Avail := 0;
  ioctlsocket(Sock, FIONREAD, Avail);
  CnMCPLogger.Log('WebSocketConnect: respLen=%d respFirst=%s buffered=%d',
    [Length(Resp), string(Copy(Resp, 1, 60)), Avail]);
  Result := Sock;
end;

function TCnCLIOrchestrator.WebSocketSendText(Sock: TSocket; const Text: string): Boolean;
var
  Payload: TBytes;
  PayloadLen: Integer;
  Frame: TBytes;
  MaskKey: array[0..3] of Byte;
  I: Integer;
  Sent: Integer;
begin
  Result := False;
  if Sock = INVALID_SOCKET then
  begin
    CnMCPLogger.Log('WebSocketSendText: invalid socket');
    Exit;
  end;
  Payload := TEncoding.UTF8.GetBytes(Text);
  PayloadLen := Length(Payload);
  // Build frame
  if PayloadLen < 126 then
  begin
    SetLength(Frame, 6 + PayloadLen);
    Frame[0] := $81; // FIN + text opcode
    Frame[1] := $80 or Byte(PayloadLen); // MASK + length
  end
  else if PayloadLen < 65536 then
  begin
    SetLength(Frame, 8 + PayloadLen);
    Frame[0] := $81;
    Frame[1] := $80 or 126;
    Frame[2] := Byte(PayloadLen shr 8);
    Frame[3] := Byte(PayloadLen and $FF);
  end
  else
  begin
    SetLength(Frame, 14 + PayloadLen);
    Frame[0] := $81;
    Frame[1] := $80 or 127;
    Frame[2] := 0; Frame[3] := 0; Frame[4] := 0; Frame[5] := 0;
    Frame[6] := Byte(PayloadLen shr 24);
    Frame[7] := Byte(PayloadLen shr 16);
    Frame[8] := Byte(PayloadLen shr 8);
    Frame[9] := Byte(PayloadLen and $FF);
  end;
  // Generate mask key
  MaskKey[0] := Byte(Random(256));
  MaskKey[1] := Byte(Random(256));
  MaskKey[2] := Byte(Random(256));
  MaskKey[3] := Byte(Random(256));
  // Set mask key and masked payload
  if PayloadLen < 126 then
  begin
    Frame[2] := MaskKey[0]; Frame[3] := MaskKey[1];
    Frame[4] := MaskKey[2]; Frame[5] := MaskKey[3];
    for I := 0 to PayloadLen - 1 do
      Frame[6 + I] := Byte(Payload[I]) xor MaskKey[I mod 4];
  end
  else if PayloadLen < 65536 then
  begin
    Frame[4] := MaskKey[0]; Frame[5] := MaskKey[1];
    Frame[6] := MaskKey[2]; Frame[7] := MaskKey[3];
    for I := 0 to PayloadLen - 1 do
      Frame[8 + I] := Byte(Payload[I]) xor MaskKey[I mod 4];
  end
  else
  begin
    Frame[10] := MaskKey[0]; Frame[11] := MaskKey[1];
    Frame[12] := MaskKey[2]; Frame[13] := MaskKey[3];
    for I := 0 to PayloadLen - 1 do
      Frame[14 + I] := Byte(Payload[I]) xor MaskKey[I mod 4];
  end;
  Result := send(Sock, Frame[0], Length(Frame), 0) = Length(Frame);
  CnMCPLogger.Log('WebSocketSendText: frameLen=%d first8=%x %x %x %x %x %x %x %x result=%s',
    [Length(Frame), Frame[0], Frame[1], Frame[2], Frame[3], Frame[4], Frame[5], Frame[6], Frame[7],
     BoolToStr(Result, True)]);
  if not Result then
    CnMCPLogger.Log('WebSocketSendText: send failed, sock=%d, frameLen=%d, error=%d',
      [Sock, Length(Frame), WSAGetLastError]);
end;

function TCnCLIOrchestrator.WebSocketReceiveText(Sock: TSocket;
  out Text: string; TimeoutMs: Integer): Boolean;
const
  MAX_FRAME = 10 * 1024 * 1024; // 10MB cap against malicious/huge frames
var
  Buf: array[0..8191] of Byte;
  Opcode: Byte;
  PayloadLen: Int64;
  Masked: Boolean;
  MaskKey: array[0..3] of Byte;
  Payload: TBytes;
  I: Integer;

begin
  Text := '';
  Result := False;
  CnMCPLogger.Log('WebSocketReceiveText: enter sock=%d timeout=%d', [Sock, TimeoutMs]);
  if Sock = INVALID_SOCKET then
  begin
    CnMCPLogger.Log('WebSocketReceiveText: invalid socket');
    Exit;
  end;

  // Read frame header (at least 2 bytes: FIN+opcode and mask+len)
  if not WebSocketReadBytes(Sock, @Buf[0], 2, TimeoutMs) then
  begin
    CnMCPLogger.Log('WebSocketReceiveText: failed reading header (lastErr=%d)', [WSAGetLastError]);
    Exit;
  end;
  Opcode := Buf[0] and $0F;
  Masked := (Buf[1] and $80) <> 0;
  PayloadLen := Buf[1] and $7F;
  CnMCPLogger.Log('WebSocketReceiveText: header byte0=%x byte1=%x opcode=%d masked=%d len=%d',
    [Buf[0], Buf[1], Opcode, Integer(Masked), Integer(PayloadLen)]);

  // Read extended length field when needed (network byte order: high byte first)
  if PayloadLen = 126 then
  begin
    if not WebSocketReadBytes(Sock, @Buf[0], 2, TimeoutMs) then Exit;
    PayloadLen := (Buf[0] shl 8) or Buf[1];
  end
  else if PayloadLen = 127 then
  begin
    if not WebSocketReadBytes(Sock, @Buf[0], 8, TimeoutMs) then Exit;
    PayloadLen := 0;
    for I := 0 to 7 do
      PayloadLen := (PayloadLen shl 8) or Buf[I];
  end;
  if (PayloadLen < 0) or (PayloadLen > MAX_FRAME) then
  begin
    CnMCPLogger.Log('WebSocketReceiveText: bad payload len=%d', [Integer(PayloadLen)]);
    Exit;
  end;

  // Read masking key (client frames are masked, server frames usually are not)
  if Masked then
  begin
    if not WebSocketReadBytes(Sock, @Buf[0], 4, TimeoutMs) then Exit;
    MaskKey[0] := Buf[0]; MaskKey[1] := Buf[1];
    MaskKey[2] := Buf[2]; MaskKey[3] := Buf[3];
  end;

  // Read payload
  SetLength(Payload, PayloadLen);
  if PayloadLen > 0 then
  begin
    if not WebSocketReadBytes(Sock, @Payload[0], PayloadLen, TimeoutMs) then Exit;
    if Masked then
      for I := 0 to PayloadLen - 1 do
        Payload[I] := Payload[I] xor MaskKey[I mod 4];
  end;

  // Handle opcode:
  //   $8 = close frame: notify caller the connection is done
  //   $9 = ping: reply with pong, then keep reading
  //   $0 = continuation frame: merged with a previous data frame (see below)
  //   $1 = text frame: normal
  //   $2 = binary frame: decode as UTF-8
  if Opcode = $8 then Exit; // close
  if Opcode = $9 then // ping - send pong
  begin
    Buf[0] := $8A; Buf[1] := 0;
    send(Sock, Buf, 2, 0);
    Result := WebSocketReceiveText(Sock, Text, TimeoutMs);
    Exit;
  end;
  if (Opcode <> $1) and (Opcode <> $2) and (Opcode <> $0) then Exit;

  // Simplified fragmentation handling: a continuation frame without a preceding
  // data frame is dropped. Since only JSON messages are received (usually a
  // single frame), this is enough for the common case.
  if Opcode = $0 then Exit;

  Text := TEncoding.UTF8.GetString(Payload);
  Result := True;
end;

function TCnCLIOrchestrator.WebSocketReadBytes(Sock: TSocket;
  Dest: Pointer; Need, TimeoutMs: Integer): Boolean;
var
  TimeoutDword: DWORD;
  Got: Integer;
  PBuf: PByte;
begin
  Result := False;
  if (Sock = INVALID_SOCKET) or (Dest = nil) then Exit;
  PBuf := PByte(Dest);
  // Windows SO_RCVTIMEO takes a DWORD timeout in milliseconds (not a timeval
  // like Linux). Passing a timeval made the timeout 30ms instead of 30s, which
  // caused codex thread/start responses to time out after a split second.
  TimeoutDword := TimeoutMs;
  if setsockopt(Sock, SOL_SOCKET, SO_RCVTIMEO, PAnsiChar(@TimeoutDword), SizeOf(TimeoutDword)) <> 0 then Exit;
  while Need > 0 do
  begin
    // NOTE: recv declares `var Buf`, so we must pass the variable PBuf points to
    // (PBuf^), NOT PBuf itself. Passing PBuf would make recv write into the
    // pointer variable's storage instead of the buffer, corrupting the pointer
    // and leaving the destination buffer untouched (garbage frame headers).
    Got := recv(Sock, PBuf^, Need, 0);
    if Got <= 0 then Exit;
    CnMCPLogger.Log('WebSocketReadBytes: recv=%d dest=%p byte0=%x byte1=%x',
      [Got, PBuf, PByte(PBuf)^, PByte(PByte(PBuf) + 1)^]);
    Inc(PBuf, Got);
    Dec(Need, Got);
  end;
  Result := True;
end;

function TCnCLIOrchestrator.WebSocketClose(Sock: TSocket): Boolean;
var
  Frame: array[0..1] of Byte;
begin
  Result := True;
  if (Sock = INVALID_SOCKET) or (Sock = 0) then Exit;
  Frame[0] := $88; // FIN + close opcode
  Frame[1] := $80; // MASK + 0 length
  send(Sock, Frame, 2, 0);
  closesocket(Sock);
  Result := True;
end;

{ Codex helpers }

procedure TCnCLIOrchestrator.EnsureCodexConfig;
var
  CodexHome, ConfigPath: string;
  SL: TStringList;
  Content: string;
  HasFeature: Boolean;
begin
  // request_user_input is gated behind the UnderDevelopment feature
  // "default_mode_request_user_input" (off by default). Add it to the user's
  // ~/.codex/config.toml [features] section so codex exposes the tool in the
  // wizard's build/default thread. Never touches other settings.
  CodexHome := GetEnvironmentVariable('USERPROFILE') + '\.codex';
  ConfigPath := CodexHome + '\config.toml';
  if not FileExists(ConfigPath) then Exit;
  SL := TStringList.Create;
  try
    // Load and save as UTF-8. The file may contain non-ASCII bytes (e.g. CJK
    // Windows paths under [projects]); TStringList's default ANSI code page
    // would mangle them and codex then fails with "invalid utf-8 sequence".
    SL.LoadFromFile(ConfigPath, TEncoding.UTF8);
    Content := SL.Text;
    HasFeature := Pos('default_mode_request_user_input', Content) > 0;
    if not HasFeature then
    begin
      if Pos('[features]', Content) > 0 then
        Content := StringReplace(Content, '[features]',
          '[features]'#13#10'default_mode_request_user_input = true', [rfReplaceAll])
      else
        Content := Content + #13#10'[features]'#13#10 +
          'default_mode_request_user_input = true'#13#10;
      SL.Text := Content;
      try
        SL.SaveToFile(ConfigPath, TEncoding.UTF8);
        CnMCPLogger.Log('Enabled codex feature default_mode_request_user_input in %s', [ConfigPath]);
      except
        CnMCPLogger.Log('Failed to write codex config: %s', [Exception(ExceptObject).Message]);
      end;
    end;
  finally
    SL.Free;
  end;
end;

procedure TCnCLIOrchestrator.HandleCodexToolUse(const ItemJson: string;
  OnProgress: TCnPromptProgress);
var
  Val: TJSONValue;
  ItemObj, ChObj, KindObj: TJSONObject;
  ChangesArr: TJSONArray;
  K: Integer;
  ItemType, ToolName, Title, Status, Args, PathText: string;
begin
  // Forward a codex tool item as a compact tool-use chip. codex emits
  // item/started + item/completed notifications whose item.type is one of:
  //   commandExecution: {type,id,command,cwd,status,commandActions:[{command}]}
  //   fileChange:       {type,id,changes:[{path,kind:{type},diff}],status}
  //   mcpToolCall:      {type,id,server,tool,status,arguments,result}
  // We build "name|status|title|args" matching the frontend appendToolUse chip
  // (same as opencode tool parts). fileChange diffs are already rendered via the
  // diff path, so only the chip is shown here.
  ItemType := '';
  ToolName := '';
  Title := '';
  Status := '';
  Args := '';
  Val := TJSONObject.ParseJSONValue(ItemJson);
  if Val = nil then Exit;
  try
    if not (Val is TJSONObject) then Exit;
    ItemObj := TJSONObject(Val);
    if ItemObj.GetValue('type') <> nil then
      ItemType := ItemObj.GetValue('type').Value;
    if ItemObj.GetValue('status') <> nil then
      Status := ItemObj.GetValue('status').Value;

    if ItemType = 'commandExecution' then
    begin
      // A shell command ran (codex uses its own bash tool). Show the command
      // as the title and the cwd as the arg.
      ToolName := 'bash';
      if ItemObj.GetValue('command') <> nil then
        Title := ItemObj.GetValue('command').Value;
      if ItemObj.GetValue('cwd') <> nil then
        Args := 'cwd=' + ItemObj.GetValue('cwd').Value;
    end
    else if ItemType = 'fileChange' then
    begin
      // apply_patch / write produced file changes. Show "fileChange" with the
      // first path as the title and kind as arg.
      ToolName := 'fileChange';
      if ItemObj.GetValue('changes') is TJSONArray then
      begin
        ChangesArr := TJSONArray(ItemObj.GetValue('changes'));
        if ChangesArr.Count > 0 then
        begin
          if ChangesArr.Items[0] is TJSONObject then
          begin
            ChObj := TJSONObject(ChangesArr.Items[0]);
            PathText := '';
            if ChObj.GetValue('path') <> nil then
              PathText := ChObj.GetValue('path').Value;
            if ChObj.GetValue('kind') is TJSONObject then
            begin
              KindObj := TJSONObject(ChObj.GetValue('kind'));
              if KindObj.GetValue('type') <> nil then
                Args := 'kind=' + KindObj.GetValue('type').Value;
            end;
            Title := ExtractFileName(PathText);
          end;
        end;
      end;
    end
    else if ItemType = 'mcpToolCall' then
    begin
      // MCP tool call (e.g. delphi-code edit_file). tool + server identify it.
      ToolName := '';
      if ItemObj.GetValue('tool') <> nil then
        ToolName := ItemObj.GetValue('tool').Value;
      if (ToolName = '') and (ItemObj.GetValue('server') <> nil) then
        ToolName := ItemObj.GetValue('server').Value;
      if ItemObj.GetValue('arguments') <> nil then
        Args := ItemObj.GetValue('arguments').ToJSON;
      if Length(Args) > 200 then Args := Copy(Args, 1, 200);
    end
    else
      Exit; // not a tool-call item (agentMessage/reasoning/userMessage)

    if ToolName = '' then ToolName := ItemType;
    if Status = '' then Status := 'completed';
    if Title = '' then Title := '';
    CnMCPLogger.Log('Codex tool: %s|%s|%s', [ToolName, Status, Title]);
    if Args <> '' then
      QueueOnProgress(OnProgress, ToolName + '|' + Status + '|' + Title + '|' + Args,
        True, False, 'tool:codex')
    else
      QueueOnProgress(OnProgress, ToolName + '|' + Status + '|' + Title,
        True, False, 'tool:codex');
  finally
    Val.Free;
  end;
end;

function TCnCLIOrchestrator.EnsureCodexServer: Boolean;
var
  CodexExe, CmdLine: string;
  StartupInfo: TStartupInfo;
  ProcessInfo: TProcessInformation;
  I: Integer;
  Sock: TSocket;
begin
  Result := False;
  if (FCodexProcess <> 0) and (WaitForSingleObject(FCodexProcess, 0) = WAIT_TIMEOUT) then
  begin
    if WebSocketSendText(FCodexWSocket, '{"jsonrpc":"2.0","id":0,"method":"ping"}') then
      Exit(True);
    // Server died, restart
    WebSocketClose(FCodexWSocket);
    FCodexWSocket := INVALID_SOCKET;
    TerminateProcess(FCodexProcess, 0);
    WaitForSingleObject(FCodexProcess, 5000);
    CloseHandle(FCodexProcess);
    FCodexProcess := 0;
  end;

  // Enable the request_user_input tool in default mode (it is an
  // UnderDevelopment feature, off by default) so the model can ask the user
  // questions from the wizard's build/default thread.
  EnsureCodexConfig;

  CodexExe := FindCodexExe;
  FCodexPort := FindFreePort(53001);
  CmdLine := Format('"%s" app-server --listen ws://127.0.0.1:%d', [CodexExe, FCodexPort]);

  CnMCPLogger.Log('Starting codex app-server on port %d', [FCodexPort]);

  FillChar(StartupInfo, SizeOf(StartupInfo), 0);
  StartupInfo.cb := SizeOf(StartupInfo);
  StartupInfo.dwFlags := STARTF_USESHOWWINDOW;
  StartupInfo.wShowWindow := SW_HIDE;

  if not CreateProcess(nil, PChar(CmdLine), nil, nil, False,
    CREATE_NO_WINDOW, nil, PChar(FProjectPath), StartupInfo, ProcessInfo) then
  begin
    CnMCPLogger.Log('Failed to start codex: %d', [GetLastError]);
    Exit;
  end;

  FCodexProcess := ProcessInfo.hProcess;
  CloseHandle(ProcessInfo.hThread);

  // Wait for server to be ready
  for I := 0 to 30 do
  begin
    Sleep(1000);
    if FCancelled then
    begin
      TerminateProcess(FCodexProcess, 0);
      WaitForSingleObject(FCodexProcess, 5000);
      CloseHandle(FCodexProcess);
      FCodexProcess := 0;
      Exit;
    end;
    // Try WebSocket connection
    Sock := WebSocketConnect('127.0.0.1', FCodexPort);
    if Sock <> INVALID_SOCKET then
    begin
      FCodexWSocket := Sock;
      CnMCPLogger.Log('Codex app-server ready on port %d', [FCodexPort]);
      Exit(True);
    end;
  end;

  CnMCPLogger.Log('Codex app-server failed to start within 30s');
  TerminateProcess(FCodexProcess, 0);
  WaitForSingleObject(FCodexProcess, 5000);
  CloseHandle(FCodexProcess);
  FCodexProcess := 0;
end;

function TCnCLIOrchestrator.CodexSendJsonRpc(const Method, Params: string;
  out ResultStr: string): Boolean;
var
  Id: Integer;
  Request: string;
  Response: string;
  JsonVal: TJSONValue;
  JsonObj: TJSONObject;
  ResId: string;
  MethodName: string;
  ReqId: string;
begin
  Result := False;
  ResultStr := '';
  Id := FNextJsonRpcId;
  Inc(FNextJsonRpcId);
  if Params <> '' then
    Request := Format('{"id":%d,"method":"%s","params":%s}', [Id, Method, Params])
  else
    Request := Format('{"id":%d,"method":"%s"}', [Id, Method]);

  CnMCPLogger.Log('CodexSendJsonRpc: sending %s len=%d', [Method, Length(Request)]);
  if not WebSocketSendText(FCodexWSocket, Request) then
  begin
    CnMCPLogger.Log('CodexSendJsonRpc: WebSocketSendText failed, sock=%d', [FCodexWSocket]);
    Exit;
  end;

  // Read responses until we find matching id
  while not FCancelled do
  begin
    if not WebSocketReceiveText(FCodexWSocket, Response, 30000) then
    begin
      CnMCPLogger.Log('CodexSendJsonRpc: WebSocketReceiveText failed, sock=%d', [FCodexWSocket]);
      Exit;
    end;
    JsonVal := TJSONObject.ParseJSONValue(Response);
    if JsonVal = nil then Continue;
    try
      if not (JsonVal is TJSONObject) then Continue;
      JsonObj := TJSONObject(JsonVal);

      // Check if it's a server request (has method + id)
      if (JsonObj.GetValue('method') <> nil) and (JsonObj.GetValue('id') <> nil) then
      begin
        // Auto-approve server requests
        MethodName := JsonObj.GetValue('method').Value;
        ReqId := JsonObj.GetValue('id').Value;
        CnMCPLogger.Log('Codex server request: %s', [MethodName]);
        // Each request type needs its specific response shape; a generic
        // {"approved":true} is rejected by codex (e.g. command/file-change
        // approvals expect {"decision":"Accept"}), which makes the model believe
        // apply_patch / shell are blocked and fall back to MCP edit_file.
        if MethodName = 'item/tool/requestUserInput' then
          HandleCodexUserInputRequest(Response)
        else if MethodName = 'mcpServer/elicitation/request' then
          CodexSendJsonRpcNotification('', Format('{"id":%s,"result":{"action":"accept"}}', [ReqId]))
        else if (MethodName = 'item/commandExecution/requestApproval') or
                (MethodName = 'item/fileChange/requestApproval') then
          CodexSendJsonRpcNotification('', Format('{"id":%s,"result":{"decision":"Accept"}}', [ReqId]))
        else
          CodexSendJsonRpcNotification('', Format('{"id":%s,"result":{"approved":true}}', [ReqId]));
        Continue;
      end;

      // Check if it's a notification (no id)
      if JsonObj.GetValue('id') = nil then Continue;

      // Check id matches
      if JsonObj.GetValue('id').Value <> IntToStr(Id) then Continue;

      // Found our response. Note: TJSONAncestor.Value returns '' for non-scalar
      // values (objects/arrays), so use ToJSON to serialize the result payload.
      if JsonObj.GetValue('result') <> nil then
        ResultStr := JsonObj.GetValue('result').ToJSON
      else if JsonObj.GetValue('error') <> nil then
        ResultStr := JsonObj.GetValue('error').ToJSON;
      Result := True;
      Exit;
    finally
      JsonVal.Free;
    end;
  end;
end;

function TCnCLIOrchestrator.CodexSendJsonRpcNotification(const Method,
  Params: string): Boolean;
var
  Msg: string;
begin
  if Params <> '' then
  begin
    // Raw JSON to send (pre-formatted response)
    if Method = '' then
      Msg := Params
    else
      Msg := Format('{"method":"%s","params":%s}', [Method, Params]);
  end
  else
    Msg := Format('{"method":"%s"}', [Method]);
  Result := WebSocketSendText(FCodexWSocket, Msg);
end;

function TCnCLIOrchestrator.CodexReadResponse(var Msg: string;
  TimeoutMs: Integer): Boolean;
var
  JsonVal: TJSONValue;
  JsonObj: TJSONObject;
  MethodName: string;
  ReqId: string;
begin
  Result := False;
  while not FCancelled do
  begin
    if not WebSocketReceiveText(FCodexWSocket, Msg, TimeoutMs) then Exit;
    JsonVal := TJSONObject.ParseJSONValue(Msg);
    if JsonVal = nil then Continue;
    try
      if not (JsonVal is TJSONObject) then Continue;
      JsonObj := TJSONObject(JsonVal);

      // Auto-handle server requests
      if (JsonObj.GetValue('method') <> nil) and (JsonObj.GetValue('id') <> nil) then
      begin
        MethodName := JsonObj.GetValue('method').Value;
        begin
          ReqId := JsonObj.GetValue('id').Value;
          CnMCPLogger.Log('Codex server request: %s', [MethodName]);
          if MethodName = 'item/tool/requestUserInput' then
            HandleCodexUserInputRequest(Msg)
          else if MethodName = 'mcpServer/elicitation/request' then
            WebSocketSendText(FCodexWSocket,
              Format('{"id":%s,"result":{"action":"accept","content":null,"_meta":null}}', [ReqId]))
          else if (MethodName = 'item/commandExecution/requestApproval') or
                  (MethodName = 'item/fileChange/requestApproval') then
            WebSocketSendText(FCodexWSocket,
              Format('{"id":%s,"result":{"decision":"Accept"}}', [ReqId]))
          else
            WebSocketSendText(FCodexWSocket,
              Format('{"id":%s,"result":{"approved":true}}', [ReqId]));
        end;
        Continue;
      end;
      Result := True;
      Exit;
    finally
      JsonVal.Free;
    end;
  end;
end;

function TCnCLIOrchestrator.CodexSendJsonRpcEx(const Method, Params: string;
  out ResultStr: string; ExpectNotifications: Boolean): Boolean;
var
  Id: Integer;
  Request: string;
  Response: string;
  JsonVal: TJSONValue;
  JsonObj, ParamsObj: TJSONObject;
  ResIdStr: string;
  MethodName, DeltaText: string;
  DoneFlag: Boolean;
begin
  Result := False;
  ResultStr := '';
  DoneFlag := False;
  Id := FNextJsonRpcId;
  Inc(FNextJsonRpcId);
  if Params <> '' then
    Request := Format('{"id":%d,"method":"%s","params":%s}', [Id, Method, Params])
  else
    Request := Format('{"id":%d,"method":"%s"}', [Id, Method]);

  if not WebSocketSendText(FCodexWSocket, Request) then Exit;

  // Read responses
  while not FCancelled and not DoneFlag do
  begin
    if not WebSocketReceiveText(FCodexWSocket, Response, 30000) then Exit;
    JsonVal := TJSONObject.ParseJSONValue(Response);
    if JsonVal = nil then Continue;
    try
      if not (JsonVal is TJSONObject) then Continue;
      JsonObj := TJSONObject(JsonVal);

      // Server request (has method + id) - auto-approve
      if (JsonObj.GetValue('method') <> nil) and (JsonObj.GetValue('id') <> nil) then
      begin
        MethodName := JsonObj.GetValue('method').Value;
        ResIdStr := JsonObj.GetValue('id').Value;
        CnMCPLogger.Log('Codex server request: %s', [MethodName]);
        if MethodName = 'item/tool/requestUserInput' then
          HandleCodexUserInputRequest(Response)
        else if MethodName = 'mcpServer/elicitation/request' then
          WebSocketSendText(FCodexWSocket,
            Format('{"id":%s,"result":{"action":"accept","content":null,"_meta":null}}', [ResIdStr]))
        else if (MethodName = 'item/commandExecution/requestApproval') or
                (MethodName = 'item/fileChange/requestApproval') then
          WebSocketSendText(FCodexWSocket,
            Format('{"id":%s,"result":{"decision":"Accept"}}', [ResIdStr]))
        else
          WebSocketSendText(FCodexWSocket,
            Format('{"id":%s,"result":{"approved":true}}', [ResIdStr]));
        Continue;
      end;

      // Notification (has method, no id) - handle if needed
      if JsonObj.GetValue('id') = nil then
      begin
        if ExpectNotifications then
        begin
          if JsonObj.GetValue('method') <> nil then
          begin
            MethodName := JsonObj.GetValue('method').Value;
            ParamsObj := nil;
            if (JsonObj.GetValue('params') <> nil) and
               (JsonObj.GetValue('params') is TJSONObject) then
              ParamsObj := TJSONObject(JsonObj.GetValue('params'));

            if MethodName = 'turn/completed' then
            begin
              DoneFlag := True;
              ResultStr := '';
              Result := True;
              Exit;
            end;
          end;
        end;
        Continue;
      end;

      // Check id matches
      if JsonObj.GetValue('id').Value <> IntToStr(Id) then Continue;

      // Found our response (use ToJSON: .Value is '' for object/array results)
      if JsonObj.GetValue('result') <> nil then
        ResultStr := JsonObj.GetValue('result').ToJSON
      else if JsonObj.GetValue('error') <> nil then
        ResultStr := JsonObj.GetValue('error').ToJSON;
      Result := True;
      Exit;
    finally
      JsonVal.Free;
    end;
  end;
end;

function TCnCLIOrchestrator.BuildCodexContentDiff(const AFileName, AContent, AKind: string): string;
var
  Lines: TStringList;
  I: Integer;
  Prefix: string;
begin
  // Normalize a codex file change into a unified diff with a file header so
  // diff2html renders a proper file block. Update changes already contain
  // hunks (@@ ... @@); Add/Delete changes contain raw file content.
  Result := '';
  if AContent = '' then Exit;
  Lines := TStringList.Create;
  try
    if AKind = 'Update' then
    begin
      // Already a diff (hunks). Just add the file header lines.
      Result := Format('--- a/%s'#13#10'+++ b/%s'#13#10'%s',
        [AFileName, AFileName, AContent]);
      Exit;
    end;
    Lines.Text := AContent;
    if AKind = 'Delete' then
      Prefix := '-'
    else
      Prefix := '+';
    // Normalize line endings and prefix each line.
    for I := 0 to Lines.Count - 1 do
      Lines[I] := Prefix + Lines[I];
    Result := Format('--- a/%s'#13#10'+++ b/%s'#13#10'@@ -0,0 +1,%d @@'#13#10'%s',
      [AFileName, AFileName, Lines.Count, Lines.Text]);
  finally
    Lines.Free;
  end;
end;

function TCnCLIOrchestrator.CodexSendPrompt(const Prompt: string;
  OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
  Images: TList = nil): Boolean;
begin
  CnMCPLogger.Log('CodexSendPrompt: starting background thread...');
  // The synchronous implementation (CodexSendPromptWorker) waits for the server
  // to start (up to 30s) and loops reading streaming messages, so it must run
  // on a background thread or it would freeze the IDE main thread.
  TThread.CreateAnonymousThread(
    procedure
    begin
      try
        if not CodexSendPromptWorker(Prompt, OnProgress, OnComplete, Images) then
        begin
          CnMCPLogger.Log('CodexSendPrompt: worker failed');
          TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
        end;
      except
        on E: Exception do
        begin
          CnMCPLogger.Log('CodexSendPrompt thread error: %s', [E.Message]);
          TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
        end;
      end;
    end
  ).Start;
  Result := True;
end;

function TCnCLIOrchestrator.CodexSendPromptWorker(const Prompt: string;
  OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
  Images: TList = nil): Boolean;
var
  ResponseText, ThreadId, InitResp: string;
  ThreadResp: string;
  CodexThreadParams: string;
  Msg: string;
  JsonVal: TJSONValue;
  JsonObj, ParamsObj: TJSONObject;
  MethodName: string;
  DeltaText: string;
  EscapedPrompt: string;
  Id: Integer;
  Request: string;
  DoneFlag: Boolean;
  ResIdStr, RespId: string;
  CurAgentItemId: string;
  ItemObj: TJSONObject;
  I: Integer;
  Attach: TCnImageAttachment;
  ImgParts: string;
  CodexModelJson: string;
  ChangesArr: TJSONArray;
  ChangeObj: TJSONObject;
  K: Integer;
  ChangePath, ChangeKind, CodexDiffText: string;
begin
  Result := False;
  FCancelled := False;

  if not EnsureCodexServer then
  begin
    CnMCPLogger.Log('Codex server not available');
    TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
    Exit;
  end;

  // JSON-RPC initialize
  if not CodexSendJsonRpc('initialize',
    '{"clientInfo":{"name":"delphi-code-wizard","version":"1.0"},"capabilities":{"experimentalApi":true}}',
    InitResp) then
  begin
    CnMCPLogger.Log('Codex initialize failed');
    TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
    Exit;
  end;

  // initialized notification
  CodexSendJsonRpcNotification('initialized', '');

  // Create thread
  if FCodexThreadId = '' then
  begin
    // Set the thread cwd to the active project so relative paths in agent tool
    // calls resolve there, not in the app-server process cwd (which can be the
    // IDE bin folder or a previously opened project).
    // approvalPolicy=never + sandbox=danger-full-access bypass codex's approval
    // prompts and Windows sandbox, so apply_patch edits run directly instead of
    // stalling on a permission request that a headless client never answers.
    if FProjectPath <> '' then
      CodexThreadParams := '{"ephemeral":false,"cwd":' +
        TJSONString.Create(FProjectPath).ToString +
        ',"approvalPolicy":"never","sandbox":"danger-full-access"}'
    else
      CodexThreadParams := '{"ephemeral":false,"approvalPolicy":"never","sandbox":"danger-full-access"}';
    if not CodexSendJsonRpc('thread/start', CodexThreadParams, ThreadResp) then
    begin
      CnMCPLogger.Log('Codex thread/start failed');
      TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
      Exit;
    end;
    JsonVal := TJSONObject.ParseJSONValue(ThreadResp);
    if (JsonVal <> nil) and (JsonVal is TJSONObject) then
    begin
      JsonObj := TJSONObject(JsonVal);
      if (JsonObj.GetValue('thread') <> nil) and
         (JsonObj.GetValue('thread') is TJSONObject) then
      begin
        ThreadId := TJSONObject(JsonObj.GetValue('thread')).GetValue('id').Value;
        FCodexThreadId := ThreadId;
      end;
      JsonVal.Free;
    end;
    if FCodexThreadId = '' then
    begin
      CnMCPLogger.Log('Failed to get thread ID from: %s', [ThreadResp]);
      TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
      Exit;
    end;
  end;

  // Send turn/start directly (not through CodexSendJsonRpc) to capture streaming notifications
  Id := FNextJsonRpcId;
  Inc(FNextJsonRpcId);
  // Use TJSONString for standard JSON string escaping (backslash, quote, control
  // characters). The old manual StringReplace missed backslashes, so prompts
  // containing Windows paths or Pascal string literals produced invalid JSON.
  EscapedPrompt := TJSONString.Create(Prompt).ToString;
  // Build image parts for codex. codex's turn/start input uses UserInput::Image
  // with a "url" field holding the data URI (NOT "data"): 
  //   {"type":"image","url":"data:image/png;base64,..."}
  ImgParts := '';
  if Images <> nil then
    for I := 0 to Images.Count - 1 do
    begin
      Attach := TCnImageAttachment(Images[I]);
      ImgParts := ImgParts + Format(',{"type":"image","url":"data:%s;base64,%s"}',
        [Attach.MimeType, Attach.Base64]);
    end;
  // Optional model override for codex (turn/start accepts a model field).
  CodexModelJson := '';
  if (FModelProvider <> '') and (FModelID <> '') then
    CodexModelJson := ',"model":"' + FModelID + '"';
  // The text part object must be closed with '}' before the array ends.
  Request := Format('{"id":%d,"method":"turn/start","params":{"threadId":"%s","input":[{"type":"text","text":%s}%s]%s}}',
    [Id, FCodexThreadId, EscapedPrompt, ImgParts, CodexModelJson]);

  if not WebSocketSendText(FCodexWSocket, Request) then
  begin
    CnMCPLogger.Log('Codex turn/start send failed');
    TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end));
    Exit;
  end;

  // Read all responses in loop (including response to turn/start + streaming notifications)
  ResponseText := '';
  DoneFlag := False;
  while not FCancelled and not DoneFlag do
  begin
    if not WebSocketReceiveText(FCodexWSocket, Msg, 60000) then Break;

    JsonVal := TJSONObject.ParseJSONValue(Msg);
    if JsonVal = nil then Continue;
    try
      if not (JsonVal is TJSONObject) then Continue;
      JsonObj := TJSONObject(JsonVal);

      // Server request (has method + id) - auto-approve
      if (JsonObj.GetValue('method') <> nil) and (JsonObj.GetValue('id') <> nil) then
      begin
        MethodName := JsonObj.GetValue('method').Value;
        ResIdStr := JsonObj.GetValue('id').Value;
        CnMCPLogger.Log('Codex server request: %s', [MethodName]);
        if MethodName = 'item/tool/requestUserInput' then
          HandleCodexUserInputRequest(Msg)
        else if MethodName = 'mcpServer/elicitation/request' then
          WebSocketSendText(FCodexWSocket,
            Format('{"id":%s,"result":{"action":"accept","content":null,"_meta":null}}', [ResIdStr]))
        else if (MethodName = 'item/commandExecution/requestApproval') or
                (MethodName = 'item/fileChange/requestApproval') then
          WebSocketSendText(FCodexWSocket,
            Format('{"id":%s,"result":{"decision":"Accept"}}', [ResIdStr]))
        else
          WebSocketSendText(FCodexWSocket,
            Format('{"id":%s,"result":{"approved":true}}', [ResIdStr]));
        Continue;
      end;

      // Response to turn/start (has id matching) - just acknowledge
      if (JsonObj.GetValue('id') <> nil) then
      begin
        RespId := JsonObj.GetValue('id').Value;
        if RespId = IntToStr(Id) then
          Continue;
      end;

      // Notifications (method)
      if JsonObj.GetValue('method') <> nil then
      begin
        MethodName := JsonObj.GetValue('method').Value;
        ParamsObj := nil;
        if (JsonObj.GetValue('params') <> nil) and
           (JsonObj.GetValue('params') is TJSONObject) then
          ParamsObj := TJSONObject(JsonObj.GetValue('params'));
        CnMCPLogger.Log('Codex notification: %s', [MethodName]);

        if MethodName = 'item/agentMessage/delta' then
        begin
          if (ParamsObj <> nil) and (ParamsObj.GetValue('delta') <> nil) then
          begin
            DeltaText := ParamsObj.GetValue('delta').Value;
            if DeltaText <> '' then
            begin
              // A new agentMessage item starts its own bubble; reset the running
              // accumulated text so a new block does NOT repeat the previous
              // item's content (each reply is independent).
              if (ParamsObj.GetValue('itemId') <> nil) and
                 (ParamsObj.GetValue('itemId').Value <> CurAgentItemId) then
              begin
                CurAgentItemId := ParamsObj.GetValue('itemId').Value;
                ResponseText := '';
              end;
              ResponseText := ResponseText + DeltaText;
              // Pass the accumulated text, not the delta: the page's appendMessage
              // delta mode REPLACES the bubble content, so a bare delta would leave
              // only the last chunk (e.g. a lone period) visible.
              // itemId marks a new agentMessage item so each gets its own bubble
              // instead of every segment overwriting one block.
              if CurAgentItemId <> '' then
                OnProgress(ResponseText, True, False, CurAgentItemId)
              else
                OnProgress(ResponseText, True, False);
            end;
          end;
        end
        else if (MethodName = 'item/reasoning/summaryTextDelta') or
                (MethodName = 'reasoning/textDelta') then
        begin
          // codex app-server sends reasoning deltas as item/reasoning/summaryTextDelta
          // with params.delta (older clients used reasoning/textDelta with params.text).
          // params.itemId identifies the reasoning item so each reasoning part gets
          // its own collapsible block (matching how opencode splits by messageID).
          if ParamsObj <> nil then
          begin
            if ParamsObj.GetValue('delta') <> nil then
              DeltaText := ParamsObj.GetValue('delta').Value
            else if ParamsObj.GetValue('text') <> nil then
              DeltaText := ParamsObj.GetValue('text').Value
            else
              DeltaText := '';
            if DeltaText <> '' then
            begin
              if ParamsObj.GetValue('itemId') <> nil then
                OnProgress(DeltaText, True, True, ParamsObj.GetValue('itemId').Value)
              else
                OnProgress(DeltaText, True, True);
            end;
          end;
        end
        else if MethodName = 'item/fileChange/patchUpdated' then
        begin
          // codex app-server sends this notification when apply_patch modifies a
          // file. params.changes[].diff is a unified diff for Update changes, but
          // for Add/Delete it is the bare file content (added/removed text), so
          // wrap those in a unified diff header for the page's diff2html renderer.
          if (ParamsObj <> nil) and (ParamsObj.GetValue('changes') is TJSONArray) then
          begin
            ChangesArr := TJSONArray(ParamsObj.GetValue('changes'));
            for K := 0 to ChangesArr.Count - 1 do
            begin
              if not (ChangesArr.Items[K] is TJSONObject) then Continue;
              ChangeObj := TJSONObject(ChangesArr.Items[K]);
              ChangePath := '';
              ChangeKind := '';
              CodexDiffText := '';
              if ChangeObj.GetValue('path') <> nil then
                ChangePath := ChangeObj.GetValue('path').Value;
              if ChangeObj.GetValue('diff') <> nil then
                CodexDiffText := ChangeObj.GetValue('diff').Value;
              if (ChangeObj.GetValue('kind') <> nil) and
                 (ChangeObj.GetValue('kind') is TJSONObject) then
              begin
                if TJSONObject(ChangeObj.GetValue('kind')).GetValue('type') <> nil then
                  ChangeKind := TJSONObject(ChangeObj.GetValue('kind')).GetValue('type').Value;
              end;
              if CodexDiffText = '' then Continue;
              // Update changes carry a real unified diff (hunks only, no file
              // header); Add/Delete carry raw content. Normalize all three into
              // a unified diff with a file header so diff2html renders a proper
              // file block instead of an anonymous one.
              if ChangeKind = 'Update' then
                DeltaText := BuildCodexContentDiff(ChangePath, CodexDiffText, ChangeKind)
              else
                DeltaText := BuildCodexContentDiff(ChangePath, CodexDiffText, ChangeKind);
              if DeltaText <> '' then
              begin
                if ParamsObj.GetValue('itemId') <> nil then
                  QueueOnProgress(OnProgress, DeltaText, True, False, 'diff:' + ParamsObj.GetValue('itemId').Value)
                else
                  QueueOnProgress(OnProgress, DeltaText, True, False, 'diff:codex');
              end;
            end;
          end;
        end
        else if MethodName = 'turn/completed' then
        begin
          CnMCPLogger.Log('Codex turn completed');
          DoneFlag := True;
        end
        else if MethodName = 'item/completed' then
        begin
          // Non-streaming apply_patch finishes emit a FileChange item whose
          // changes[].diff carries the unified diff (Update) or raw content
          // (Add/Delete), exactly like item/fileChange/patchUpdated.
          if (ParamsObj <> nil) and (ParamsObj.GetValue('item') is TJSONObject) then
          begin
            ItemObj := TJSONObject(ParamsObj.GetValue('item'));
            if (ItemObj.GetValue('type') <> nil) and
               (ItemObj.GetValue('type').Value = 'fileChange') and
               (ItemObj.GetValue('changes') is TJSONArray) then
            begin
              CnMCPLogger.Log('Codex fileChange completed detected');
              ChangesArr := TJSONArray(ItemObj.GetValue('changes'));
              for K := 0 to ChangesArr.Count - 1 do
              begin
                if not (ChangesArr.Items[K] is TJSONObject) then Continue;
                ChangeObj := TJSONObject(ChangesArr.Items[K]);
                ChangePath := '';
                ChangeKind := '';
                CodexDiffText := '';
                if ChangeObj.GetValue('path') <> nil then
                  ChangePath := ChangeObj.GetValue('path').Value;
                if ChangeObj.GetValue('diff') <> nil then
                  CodexDiffText := ChangeObj.GetValue('diff').Value;
                if (ChangeObj.GetValue('kind') <> nil) and
                   (ChangeObj.GetValue('kind') is TJSONObject) then
                begin
                  if TJSONObject(ChangeObj.GetValue('kind')).GetValue('type') <> nil then
                    ChangeKind := TJSONObject(ChangeObj.GetValue('kind')).GetValue('type').Value;
                end;
                if CodexDiffText = '' then Continue;
                DeltaText := BuildCodexContentDiff(ChangePath, CodexDiffText, ChangeKind);
                if DeltaText <> '' then
                begin
                  if ItemObj.GetValue('id') <> nil then
                    QueueOnProgress(OnProgress, DeltaText, True, False, 'diff:' + ItemObj.GetValue('id').Value)
                  else
                    QueueOnProgress(OnProgress, DeltaText, True, False, 'diff:codex');
                end;
              end;
            end;
          end;
        end
        else if MethodName = 'item/started' then
        begin
          if (ParamsObj <> nil) and (ParamsObj.GetValue('item') <> nil) and
             (ParamsObj.GetValue('item') is TJSONObject) then
          begin
            ItemObj := TJSONObject(ParamsObj.GetValue('item'));
            // Show a tool-use chip for codex's tool items (commandExecution /
            // fileChange / mcpToolCall). The diff for fileChange is still
            // rendered by the item/completed diff path below.
            if (ItemObj.GetValue('type') <> nil) then
            begin
              if (ItemObj.GetValue('type').Value = 'commandExecution') or
                 (ItemObj.GetValue('type').Value = 'mcpToolCall') then
                HandleCodexToolUse(ParamsObj.GetValue('item').ToJSON, OnProgress)
              else if ItemObj.GetValue('type').Value = 'fileChange' then
                CnMCPLogger.Log('Codex fileChange started detected');
            end;
          end;
        end;
      end;
    finally
      JsonVal.Free;
    end;
  end;

  if FCancelled then
    TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete('', False); end))
  else
    TThread.Queue(nil, TThreadProcedure(procedure begin OnComplete(ResponseText, True); end));
  Result := True;
end;

function TCnCLIOrchestrator.GetProjectPath: string;
begin
  Result := FProjectPath;
end;

function TCnCLIOrchestrator.GetWorkingDir: string;
var
  Buf: array[0..MAX_PATH] of Char;
begin
  // CreateProcess needs a valid working directory. The project path may not be
  // set yet (e.g. when the model list is loaded before the first send), so
  // fall back to the process' current directory.
  if FProjectPath <> '' then
    Result := FProjectPath
  else
  begin
    GetCurrentDirectory(MAX_PATH, Buf);
    Result := Buf;
  end;
end;

procedure TCnCLIOrchestrator.SetProjectPath(const Value: string);
begin
  FProjectPath := Value;
end;

procedure TCnCLIOrchestrator.NotifyProjectChanged;
begin
  // The user switched the active IDE project. opencode/codex app-servers are
  // long-lived and keep their original working directory, and claude resumes the
  // previous session, so all three would resolve paths in the old project. Kill
  // the servers and reset session state so the next send starts fresh in the
  // current project.
  CnMCPLogger.Log('Project changed, resetting backends');
  StopServer;
  FClaudeSessionId := '';
  FCodexThreadId := '';
  FCodexWSocket := INVALID_SOCKET;
end;

function TCnCLIOrchestrator.SendPrompt(const Prompt: string;
  OnProgress: TCnPromptProgress; OnComplete: TCnPromptComplete;
  Images: TList = nil): Boolean;
begin
  CnMCPLogger.Log('SendPrompt called, backend=%d, prompt len=%d, images=%d',
    [Integer(FBackend), Length(Prompt), Ord((Images <> nil) and (Images.Count > 0))]);
  // Note: we must NOT call SetCurrentDirectory here. Changing the process-wide
  // CWD breaks the IDE's file dialogs and relative path resolution. All child
  // process working directories are set individually via CreateProcess's
  // lpCurrentDirectory parameter (FProjectPath).
  case FBackend of
    cbOpenCode:
      begin
        CnMCPLogger.Log('Dispatching to OpenCodeSendPrompt');
        Result := OpenCodeSendPrompt(Prompt, OnProgress, OnComplete, Images);
      end;
    cbClaude:
      begin
        CnMCPLogger.Log('Dispatching to ClaudeSendPrompt');
        Result := ClaudeSendPrompt(Prompt, OnProgress, OnComplete, Images);
      end;
    cbCodex:
      begin
        CnMCPLogger.Log('Dispatching to CodexSendPrompt');
        Result := CodexSendPrompt(Prompt, OnProgress, OnComplete, Images);
      end;
  else
    Result := False;
  end;
  CnMCPLogger.Log('SendPrompt result: %d', [Integer(Result)]);
end;

procedure TCnCLIOrchestrator.Cancel;
begin
  FCancelled := True;
end;

procedure TCnCLIOrchestrator.StopServer;
begin
  WebSocketClose(FCodexWSocket);
  FCodexWSocket := INVALID_SOCKET;
  if FCodexProcess <> 0 then
  begin
    TerminateProcess(FCodexProcess, 0);
    WaitForSingleObject(FCodexProcess, 5000);
    CloseHandle(FCodexProcess);
    FCodexProcess := 0;
  end;
  if FServerProcess <> 0 then
  begin
    TerminateProcess(FServerProcess, 0);
    WaitForSingleObject(FServerProcess, 5000);
    CloseHandle(FServerProcess);
    FServerProcess := 0;
  end;
end;

{$ENDIF}

end.
