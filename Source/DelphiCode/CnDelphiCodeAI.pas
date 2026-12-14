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

unit CnDelphiCodeAI;

{$I DelphiCode.inc}

{$IFDEF CNWIZARDS_CNDELPHICODEWIZARD}

interface

uses
  Windows, SysUtils, Classes, IniFiles,
  System.JSON;

type
  TAIResponseCallback = procedure(StreamMode, Partly, Success, IsStreamEnd: Boolean;
    SendId: Integer; const Answer: string; ErrorCode: Cardinal; Tag: TObject) of object;

  TCnDelphiCodeAI = class
  private
    FBaseURL: string;
    FApiKey: string;
    FModelName: string;
    FTimeout: Integer;
    FActive: Boolean;
    function BuildRequestBody(const Prompt: string): TBytes;
    function SendHttpRequest(const URL: string; const RequestBody: TBytes;
      out Response: string): Boolean;
    function ExtractContentFromResponse(const Response: string): string;
  public
    constructor Create;
    destructor Destroy; override;

    procedure LoadSettings(Ini: TCustomIniFile);
    procedure SaveSettings(Ini: TCustomIniFile);

    function AskForCodeSync(const Prompt: string; out Response: string): Boolean;
    function AskForComponentSync(const Description: string; out Response: string): Boolean;

    property BaseURL: string read FBaseURL write FBaseURL;
    property ApiKey: string read FApiKey write FApiKey;
    property ModelName: string read FModelName write FModelName;
    property Timeout: Integer read FTimeout write FTimeout;
    property Active: Boolean read FActive write FActive;
  end;

function DelphiCodeAI: TCnDelphiCodeAI;

var
  GlobalDelphiCodeAI: TCnDelphiCodeAI = nil;

implementation

uses
  CnWizConsts, CnDelphiCodeMCPLogger;

function DelphiCodeAI: TCnDelphiCodeAI;
begin
  if GlobalDelphiCodeAI = nil then
    GlobalDelphiCodeAI := TCnDelphiCodeAI.Create;
  Result := GlobalDelphiCodeAI;
end;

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

  TWinHttpAddRequestHeaders = function(hRequest: HINTERNET;
    pwszHeaders: PWideChar; dwHeadersLength: DWORD;
    dwModifiers: DWORD): BOOL; stdcall;

  TWinHttpSendRequest = function(hRequest: HINTERNET;
    pwszHeaders: PWideChar; dwHeadersLength: DWORD;
    lpOptional: Pointer; dwOptionalLength: DWORD;
    dwTotalLength: DWORD; dwContext: DWORD_PTR): BOOL; stdcall;

  TWinHttpReceiveResponse = function(hRequest: HINTERNET;
    lpReserved: Pointer): BOOL; stdcall;

  TWinHttpReadData = function(hRequest: HINTERNET; lpBuffer: Pointer;
    dwNumberOfBytesToRead: DWORD; lpdwNumberOfBytesRead: PDWORD): BOOL; stdcall;

  TWinHttpCloseHandle = function(hInternet: HINTERNET): BOOL; stdcall;

  TWinHttpQueryHeaders = function(hRequest: HINTERNET; dwInfoLevel: DWORD;
    pwszName: PWideChar; dwNameLength: DWORD; lpBuffer: Pointer;
    var lpdwBufferLength: DWORD; lpdwIndex: PDWORD): BOOL; stdcall;

  TWinHttpSetTimeouts = function(hInternet: HINTERNET; dwResolveTimeout,
    dwConnectTimeout, dwSendTimeout, dwReceiveTimeout: DWORD): BOOL; stdcall;

var
  _WinHttpOpen: TWinHttpOpen = nil;
  _WinHttpConnect: TWinHttpConnect = nil;
  _WinHttpOpenRequest: TWinHttpOpenRequest = nil;
  _WinHttpAddRequestHeaders: TWinHttpAddRequestHeaders = nil;
  _WinHttpSendRequest: TWinHttpSendRequest = nil;
  _WinHttpReceiveResponse: TWinHttpReceiveResponse = nil;
  _WinHttpReadData: TWinHttpReadData = nil;
  _WinHttpCloseHandle: TWinHttpCloseHandle = nil;
  _WinHttpQueryHeaders: TWinHttpQueryHeaders = nil;
  _WinHttpSetTimeouts: TWinHttpSetTimeouts = nil;
  WinHttpLoaded: Boolean = False;
  WinHttpModule: HMODULE = 0;

function LoadWinHttp: Boolean;
begin
  if WinHttpLoaded then
  begin
    Result := WinHttpModule <> 0;
    Exit;
  end;
  WinHttpLoaded := True;
  WinHttpModule := LoadLibrary('Winhttp.dll');
  if WinHttpModule <> 0 then
  begin
    @_WinHttpOpen := GetProcAddress(WinHttpModule, 'WinHttpOpen');
    @_WinHttpConnect := GetProcAddress(WinHttpModule, 'WinHttpConnect');
    @_WinHttpOpenRequest := GetProcAddress(WinHttpModule, 'WinHttpOpenRequest');
    @_WinHttpAddRequestHeaders := GetProcAddress(WinHttpModule, 'WinHttpAddRequestHeaders');
    @_WinHttpSendRequest := GetProcAddress(WinHttpModule, 'WinHttpSendRequest');
    @_WinHttpReceiveResponse := GetProcAddress(WinHttpModule, 'WinHttpReceiveResponse');
    @_WinHttpReadData := GetProcAddress(WinHttpModule, 'WinHttpReadData');
    @_WinHttpCloseHandle := GetProcAddress(WinHttpModule, 'WinHttpCloseHandle');
    @_WinHttpQueryHeaders := GetProcAddress(WinHttpModule, 'WinHttpQueryHeaders');
    @_WinHttpSetTimeouts := GetProcAddress(WinHttpModule, 'WinHttpSetTimeouts');
  end;
  Result := WinHttpModule <> 0;
end;

const
  WINHTTP_ACCESS_TYPE_DEFAULT_PROXY = 0;
  WINHTTP_FLAG_SECURE = $00800000;
  WINHTTP_ADDREQ_FLAG_ADD = $20000000;
  INTERNET_DEFAULT_HTTP_PORT = 80;
  INTERNET_DEFAULT_HTTPS_PORT = 443;
  WINHTTP_QUERY_STATUS_CODE = 19;
  WINHTTP_QUERY_FLAG_NUMBER = $20000000;

{ TCnDelphiCodeAI }

constructor TCnDelphiCodeAI.Create;
begin
  inherited;
  FBaseURL := 'https://api.openai.com/v1/chat/completions';
  FApiKey := '';
  FModelName := 'gpt-3.5-turbo';
  FTimeout := 30000;
  FActive := False;
end;

destructor TCnDelphiCodeAI.Destroy;
begin
  inherited;
end;

function StringToJSONStr(const S: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    case S[I] of
      '\': Result := Result + '\\';
      '"': Result := Result + '\"';
      #13: Result := Result + '\r';
      #10: Result := Result + '\n';
      #9: Result := Result + '\t';
    else
      if Ord(S[I]) < 32 then
        Result := Result + '\u' + IntToHex(Ord(S[I]), 4)
      else
        Result := Result + S[I];
    end;
  end;
end;

function TCnDelphiCodeAI.BuildRequestBody(const Prompt: string): TBytes;
var
  RequestStr: string;
begin
  RequestStr := '{"model":"' + FModelName + '","messages":[{"role":"user","content":"' +
    StringToJSONStr(Prompt) + '"}],"temperature":0.7}';
  Result := TEncoding.UTF8.GetBytes(RequestStr);
end;

function TCnDelphiCodeAI.SendHttpRequest(const URL: string;
  const RequestBody: TBytes; out Response: string): Boolean;
var
  hSession, hConnect, hRequest: HINTERNET;
  DataLength: DWORD;
  Buffer: TBytes;
  BytesRead, TotalRead: DWORD;
  ResponseStream: TMemoryStream;
  Host, Path: string;
  P: Integer;
  Port: INTERNET_PORT;
  Header: string;
  IsSecure: Boolean;
  StatusCode: DWORD;
  StatusLen: DWORD;
  ResolveTO, ConnectTO, SendTO, ReceiveTO: DWORD;
begin
  Result := False;
  Response := '';

  if not LoadWinHttp then Exit;

  hSession := nil;
  hConnect := nil;
  hRequest := nil;
  ResponseStream := nil;

  try
    hSession := _WinHttpOpen(PWideChar(WideString(SCnWizardCaption)),
      WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, nil, nil, 0);
    if not Assigned(hSession) then Exit;

    // Apply the configured timeout (FTimeout was never actually used before).
    // Set every WinHTTP stage to the same value.
    if Assigned(_WinHttpSetTimeouts) then
    begin
      if FTimeout <= 0 then
        ResolveTO := 30000
      else
        ResolveTO := DWORD(FTimeout);
      ConnectTO := ResolveTO;
      SendTO := ResolveTO;
      ReceiveTO := ResolveTO;
      _WinHttpSetTimeouts(hSession, ResolveTO, ConnectTO, SendTO, ReceiveTO);
    end;

    // Parse URL scheme and explicit port (the old code ignored the port and
    // always used 80/443, so custom-port API endpoints connected to the wrong
    // place).
    IsSecure := False;
    Host := URL;
    Port := INTERNET_DEFAULT_HTTP_PORT;
    if Copy(Host, 1, 8) = 'https://' then
    begin
      IsSecure := True;
      Port := INTERNET_DEFAULT_HTTPS_PORT;
      Delete(Host, 1, 8);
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

    // host:port form
    P := Pos(':', Host);
    if P > 0 then
    begin
      Port := StrToIntDef(Copy(Host, P + 1, MaxInt), Port);
      Host := Copy(Host, 1, P - 1);
    end;

    hConnect := _WinHttpConnect(hSession, PWideChar(WideString(Host)),
      Port, 0);
    if not Assigned(hConnect) then Exit;

    // WINHTTP_FLAG_SECURE must only be set for https. The old code always set
    // it, so an http URL (e.g. a local proxy) tried to negotiate TLS and failed.
    if IsSecure then
      hRequest := _WinHttpOpenRequest(hConnect, 'POST',
        PWideChar(WideString(Path)), nil, nil, nil, WINHTTP_FLAG_SECURE)
    else
      hRequest := _WinHttpOpenRequest(hConnect, 'POST',
        PWideChar(WideString(Path)), nil, nil, nil, 0);
    if not Assigned(hRequest) then Exit;

    Header := 'Content-Type: application/json';
    _WinHttpAddRequestHeaders(hRequest, PWideChar(WideString(Header)),
      DWORD(Length(Header)), WINHTTP_ADDREQ_FLAG_ADD);

    if FApiKey <> '' then
    begin
      Header := 'Authorization: Bearer ' + FApiKey;
      _WinHttpAddRequestHeaders(hRequest, PWideChar(WideString(Header)),
        DWORD(Length(Header)), WINHTTP_ADDREQ_FLAG_ADD);
    end;

    DataLength := Length(RequestBody);
    if DataLength > 0 then
    begin
      if not _WinHttpSendRequest(hRequest, nil, 0, @RequestBody[0], DataLength,
        DataLength, 0) then Exit;
    end
    else
    begin
      if not _WinHttpSendRequest(hRequest, nil, 0, nil, 0, 0, 0) then Exit;
    end;

    if not _WinHttpReceiveResponse(hRequest, nil) then Exit;

    // Check the HTTP status code: 4xx/5xx responses (401 unauthorized, 429 rate
    // limited...) were previously treated as success with an empty body, so the
    // caller could not distinguish failure. Any non-2xx code now fails.
    StatusCode := 0;
    StatusLen := SizeOf(StatusCode);
    if Assigned(_WinHttpQueryHeaders) then
    begin
      if _WinHttpQueryHeaders(hRequest, WINHTTP_QUERY_STATUS_CODE or
        WINHTTP_QUERY_FLAG_NUMBER, nil, 0, @StatusCode, StatusLen, nil) then
      begin
        if (StatusCode < 200) or (StatusCode >= 300) then
        begin
          CnMCPLogger.Log('HTTP error status: %d', [StatusCode]);
          Exit;
        end;
      end;
    end;

    ResponseStream := TMemoryStream.Create;
    SetLength(Buffer, 4096);
    repeat
      if not _WinHttpReadData(hRequest, @Buffer[0], 4096, @BytesRead) then
        Break;
      if BytesRead > 0 then
        ResponseStream.Write(Buffer[0], BytesRead);
    until BytesRead = 0;

    TotalRead := ResponseStream.Size;
    if TotalRead > 0 then
    begin
      SetLength(Buffer, TotalRead);
      ResponseStream.Position := 0;
      ResponseStream.Read(Buffer[0], TotalRead);
      Response := TEncoding.UTF8.GetString(Buffer);
      Result := True;
    end;
  finally
    if Assigned(hRequest) then _WinHttpCloseHandle(hRequest);
    if Assigned(hConnect) then _WinHttpCloseHandle(hConnect);
    if Assigned(hSession) then _WinHttpCloseHandle(hSession);
    ResponseStream.Free;
  end;
end;

function TCnDelphiCodeAI.ExtractContentFromResponse(const Response: string): string;
var
  Val: TJSONValue;
  Obj, ChoiceObj, MsgObj: TJSONObject;
  ChoicesArr: TJSONArray;
begin
  Result := '';
  Val := TJSONObject.ParseJSONValue(Response);
  if Val = nil then Exit;
  try
    if not (Val is TJSONObject) then Exit;
    Obj := TJSONObject(Val);
    if Obj.GetValue('choices') = nil then Exit;
    if not (Obj.GetValue('choices') is TJSONArray) then Exit;
    ChoicesArr := TJSONArray(Obj.GetValue('choices'));
    if ChoicesArr.Count = 0 then Exit;
    if not (ChoicesArr.Items[0] is TJSONObject) then Exit;
    ChoiceObj := TJSONObject(ChoicesArr.Items[0]);
    if ChoiceObj.GetValue('message') = nil then Exit;
    if not (ChoiceObj.GetValue('message') is TJSONObject) then Exit;
    MsgObj := TJSONObject(ChoiceObj.GetValue('message'));
    if MsgObj.GetValue('content') <> nil then
      Result := MsgObj.GetValue('content').Value;
  finally
    Val.Free;
  end;
end;

function TCnDelphiCodeAI.AskForCodeSync(const Prompt: string;
  out Response: string): Boolean;
var
  RequestBody: TBytes;
  RawResponse: string;
begin
  Result := False;
  Response := '';

  RequestBody := BuildRequestBody(Prompt);
  if not SendHttpRequest(FBaseURL, RequestBody, RawResponse) then
    Exit;

  Response := ExtractContentFromResponse(RawResponse);
  Result := True;
end;

function TCnDelphiCodeAI.AskForComponentSync(const Description: string;
  out Response: string): Boolean;
var
  Prompt: string;
begin
  Prompt := 'Generate Delphi Pascal code to create and configure the following components on a form: '
    + Description + '. Only output the Pascal code without explanations.';
  Result := AskForCodeSync(Prompt, Response);
end;

procedure TCnDelphiCodeAI.LoadSettings(Ini: TCustomIniFile);
begin
  FBaseURL := Ini.ReadString('DelphiCode', 'BaseURL', FBaseURL);
  FApiKey := Ini.ReadString('DelphiCode', 'ApiKey', FApiKey);
  FModelName := Ini.ReadString('DelphiCode', 'ModelName', FModelName);
  FTimeout := Ini.ReadInteger('DelphiCode', 'Timeout', FTimeout);
  FActive := Ini.ReadBool('DelphiCode', 'Active', FActive);
end;

procedure TCnDelphiCodeAI.SaveSettings(Ini: TCustomIniFile);
begin
  Ini.WriteString('DelphiCode', 'BaseURL', FBaseURL);
  Ini.WriteString('DelphiCode', 'ApiKey', FApiKey);
  Ini.WriteString('DelphiCode', 'ModelName', FModelName);
  Ini.WriteInteger('DelphiCode', 'Timeout', FTimeout);
  Ini.WriteBool('DelphiCode', 'Active', FActive);
end;

{$ENDIF CNWIZARDS_CNDELPHICODEWIZARD}

end.
