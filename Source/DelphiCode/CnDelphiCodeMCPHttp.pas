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

unit CnDelphiCodeMCPHttp;

{$I DelphiCode.inc}

{$IFDEF CNWIZARDS_CNDELPHICODEWIZARD}

interface

uses
  WinSock2, Windows, SysUtils, Classes, CnDelphiCodeMCPLogger;

type
  TCnMCPHttpServer = class(TThread)
  private
    FPort: Integer;
    FListenSocket: TSocket;
    FStopping: Boolean;
    FToken: string;
    function CreateListenSocket: Boolean;
    procedure HandleClient(ClientSocket: TSocket; const PeerAddr: TSockAddrIn);
    function ReadHttpRequest(ClientSocket: TSocket; out Method, URI, Body,
      Token: string): Boolean;
    procedure SendHttpResponse(ClientSocket: TSocket; Status: Integer; const StatusText, Body: string);
    function CheckClientAllowed(ClientSocket: TSocket; const PeerAddr: TSockAddrIn;
      const Token: string): Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(Port: Integer; const Token: string);
    destructor Destroy; override;
    procedure Stop;
  end;

implementation

uses
  CnDelphiCodeMCP,
  System.JSON;

type
  TThreadNameInfo = record
    FType: LongWord;
    FName: PChar;
    FThreadID: LongWord;
    FFlags: LongWord;
  end;

procedure SetThreadName(const Name: string);
var
  Info: TThreadNameInfo;
begin
  Info.FType := $1000;
  Info.FName := PChar(Name);
  Info.FThreadID := $FFFFFFFF;
  Info.FFlags := 0;
  try
    RaiseException($406D1388, 0, SizeOf(Info) div SizeOf(LongWord), @Info);
  except
  end;
end;

{ TCnMCPHttpServer }

constructor TCnMCPHttpServer.Create(Port: Integer; const Token: string);
begin
  inherited Create(True);
  FPort := Port;
  FToken := Token;
  FStopping := False;
  FListenSocket := INVALID_SOCKET;
  FreeOnTerminate := False;
end;

destructor TCnMCPHttpServer.Destroy;
begin
  Stop;
  inherited;
end;

procedure TCnMCPHttpServer.Stop;
begin
  FStopping := True;
  if FListenSocket <> INVALID_SOCKET then
  begin
    closesocket(FListenSocket);
    FListenSocket := INVALID_SOCKET;
  end;
end;

function TCnMCPHttpServer.CreateListenSocket: Boolean;
var
  WSAData: TWSAData;
  Addr: TSockAddrIn;
  Opt: Integer;
begin
  Result := False;
  if WSAStartup(MAKEWORD(2, 2), WSAData) <> 0 then
  begin
    CnMCPLogger.Log('WSAStartup failed');
    Exit;
  end;
  FListenSocket := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if FListenSocket = INVALID_SOCKET then
  begin
    CnMCPLogger.Log('socket() failed: %d', [WSAGetLastError]);
    WSACleanup;
    Exit;
  end;
  Opt := 1;
  setsockopt(FListenSocket, SOL_SOCKET, SO_REUSEADDR, PAnsiChar(@Opt), SizeOf(Opt));
  Addr.sin_family := AF_INET;
  Addr.sin_addr.S_addr := inet_addr(PAnsiChar(AnsiString('127.0.0.1')));
  Addr.sin_port := htons(FPort);
  if bind(FListenSocket, TSockAddr(Addr), SizeOf(Addr)) = SOCKET_ERROR then
  begin
    CnMCPLogger.Log('bind(127.0.0.1:%d) failed: %d', [FPort, WSAGetLastError]);
    closesocket(FListenSocket);
    FListenSocket := INVALID_SOCKET;
    WSACleanup;
    Exit;
  end;
  if listen(FListenSocket, 5) = SOCKET_ERROR then
  begin
    CnMCPLogger.Log('listen() failed: %d', [WSAGetLastError]);
    closesocket(FListenSocket);
    FListenSocket := INVALID_SOCKET;
    WSACleanup;
    Exit;
  end;
  CnMCPLogger.Log('HTTP Server listening on 127.0.0.1:%d', [FPort]);
  Result := True;
end;

function TCnMCPHttpServer.ReadHttpRequest(ClientSocket: TSocket;
  out Method, URI, Body, Token: string): Boolean;
const
  BUFFER_SIZE = 8192;
var
  Buffer: TBytes;
  Received: Integer;
  Data: string;
  HeaderEnd, ContentLength: Integer;
  Lines: string;
  Line: string;
  I, P: Integer;
  Name, Value: string;
  Raw: TBytes;
begin
  Result := False;
  Method := '';
  URI := '';
  Body := '';
  Token := '';

  SetLength(Buffer, BUFFER_SIZE);
  Received := recv(ClientSocket, Buffer[0], BUFFER_SIZE, 0);
  if Received <= 0 then
  begin
    CnMCPLogger.Log('ReadHttpRequest: recv failed, received=%d', [Received]);
    Exit;
  end;
  SetLength(Buffer, Received);
  Data := TEncoding.UTF8.GetString(Buffer);

  HeaderEnd := Pos(#13#10#13#10, Data);
  if HeaderEnd <= 0 then
  begin
    CnMCPLogger.Log('ReadHttpRequest: no header terminator found, received=%d bytes: %s',
      [Received, Copy(Data, 1, 200)]);
    Exit;
  end;

  Lines := Copy(Data, 1, HeaderEnd - 1);
  Lines := StringReplace(Lines, #13, '', [rfReplaceAll]);

  Lines := Lines + #10;
  P := Pos(#10, Lines);
  if P > 0 then
  begin
    Line := Copy(Lines, 1, P - 1);
    Delete(Lines, 1, P);
    if Pos(' ', Line) > 0 then
    begin
      Method := Copy(Line, 1, Pos(' ', Line) - 1);
      Delete(Line, 1, Pos(' ', Line));
      if Pos(' ', Line) > 0 then
        URI := Copy(Line, 1, Pos(' ', Line) - 1);
    end;
  end;

  ContentLength := 0;
  while Length(Lines) > 0 do
  begin
    P := Pos(#10, Lines);
    if P <= 0 then Break;
    Line := Trim(Copy(Lines, 1, P - 1));
    Delete(Lines, 1, P);
    I := Pos(':', Line);
    if I > 0 then
    begin
      Name := Trim(Copy(Line, 1, I - 1));
      Value := Trim(Copy(Line, I + 1, MaxInt));
      if SameText(Name, 'Content-Length') then
        ContentLength := StrToIntDef(Value, 0)
      else if SameText(Name, 'X-MCP-Token') then
        Token := Value;
    end;
  end;

  // Accumulate the request body as raw bytes and decode once at the end.
  // The old code repeatedly converted between string and bytes via
  // TEncoding.UTF8.GetByteCount, which splits multi-byte UTF-8 characters across
  // recv boundaries (very visible with Chinese prompts) and truncates at a byte
  // boundary, corrupting the JSON payload. Working on raw bytes avoids all of it.
  //
  // HeaderEnd is the 1-based position (in Data) of the first #13 of the
  // "\r\n\r\n" separator. That separator occupies positions HeaderEnd..HeaderEnd+3
  // (1-based), so the body starts at 1-based position HeaderEnd+4, which is the
  // 0-based byte index HeaderEnd+3 in the Buffer array.
  Body := '';
  if ContentLength > 0 then
  begin
    SetLength(Raw, 0);
    // Take the body bytes already received in the first recv
    if HeaderEnd + 3 < Received then
    begin
      SetLength(Raw, Received - (HeaderEnd + 3));
      Move(Buffer[HeaderEnd + 3], Raw[0], Length(Raw));
    end;
    while Length(Raw) < ContentLength do
    begin
      SetLength(Buffer, BUFFER_SIZE);
      Received := recv(ClientSocket, Buffer[0], BUFFER_SIZE, 0);
      if Received <= 0 then Break;
      SetLength(Buffer, Received);
      SetLength(Raw, Length(Raw) + Received);
      Move(Buffer[0], Raw[Length(Raw) - Received], Received);
    end;
    if Length(Raw) > ContentLength then
      SetLength(Raw, ContentLength);
    Body := TEncoding.UTF8.GetString(Raw);
  end;
  Result := True;
end;

procedure TCnMCPHttpServer.SendHttpResponse(ClientSocket: TSocket;
  Status: Integer; const StatusText, Body: string);
var
  ResponseBytes: TBytes;
  ResponseStr: string;
  Sent, ToSend: Integer;
begin
  // Note: no Access-Control-Allow-Origin header is emitted. The only legitimate
  // client is the local CLI proxy (a Node process), not a browser, so emitting a
  // permissive CORS header would only let arbitrary web pages drive the IDE.
  ResponseStr := Format(
    'HTTP/1.1 %d %s'#13#10 +
    'Content-Type: application/json; charset=utf-8'#13#10 +
    'Content-Length: %d'#13#10 +
    'Connection: close'#13#10 +
    'Cache-Control: no-store'#13#10 +
    #13#10 +
    '%s',
    [Status, StatusText, TEncoding.UTF8.GetByteCount(Body), Body]);
  ResponseBytes := TEncoding.UTF8.GetBytes(ResponseStr);

  // A large response (e.g. the base64 image from get_form_image) may not fit in
  // a single send() call, so loop until everything is written.
  Sent := 0;
  ToSend := Length(ResponseBytes);
  while Sent < ToSend do
  begin
    Sent := Sent + send(ClientSocket, ResponseBytes[Sent], ToSend - Sent, 0);
    if Sent < 0 then Break; // send failed, give up
  end;
end;

function TCnMCPHttpServer.CheckClientAllowed(ClientSocket: TSocket;
  const PeerAddr: TSockAddrIn; const Token: string): Boolean;
begin
  Result := False;
  // Only allow loopback connections so machines on the LAN cannot drive the IDE.
  if PeerAddr.sin_addr.S_addr <> inet_addr(PAnsiChar(AnsiString('127.0.0.1'))) then
  begin
    CnMCPLogger.Log('Rejected connection from non-loopback address');
    SendHttpResponse(ClientSocket, 403, 'Forbidden',
      '{"error":"Only loopback connections are allowed"}');
    Exit;
  end;
  // If a token is configured, require the matching X-MCP-Token header. The wizard
  // generates the token and writes it to a local file; the CLI proxy (Node script)
  // reads it and sends it with every request, so arbitrary local processes or web
  // pages cannot drive the IDE tools.
  if FToken <> '' then
  begin
    if not SameText(Token, FToken) then
    begin
      CnMCPLogger.Log('Rejected request with invalid MCP token');
      SendHttpResponse(ClientSocket, 401, 'Unauthorized',
        '{"error":"Missing or invalid MCP token"}');
      Exit;
    end;
  end;
  Result := True;
end;

procedure TCnMCPHttpServer.HandleClient(ClientSocket: TSocket; const PeerAddr: TSockAddrIn);
var
  Method, URI, Body, Token, ResponseBody: string;
  StatusCode: Integer;
  StatusText: string;
begin
  try
    if ReadHttpRequest(ClientSocket, Method, URI, Body, Token) then
    begin
      // Auth gate: reject non-loopback peers or requests without the token
      if not CheckClientAllowed(ClientSocket, PeerAddr, Token) then Exit;

      if (Method = 'POST') and (URI = '/mcp') then
      begin
        TThread.Synchronize(nil,
          procedure
          begin
            ResponseBody := CnMCPHandleRequest(Body);
          end);
        StatusCode := 200;
        StatusText := 'OK';
      end
      else if (Method = 'GET') and (URI = '/mcp') then
      begin
        with TJSONObject.Create do
        try
          AddPair('jsonrpc', '2.0');
          AddPair('result', TJSONObject.Create
            .AddPair('protocolVersion', '2024-11-05')
            .AddPair('capabilities', TJSONObject.Create)
            .AddPair('serverInfo', TJSONObject.Create
              .AddPair('name', 'delphi-code-mcp')
              .AddPair('version', '1.0.0')));
          AddPair('id', TJSONNumber.Create(1));
          ResponseBody := ToString;
        finally
          Free;
        end;
        StatusCode := 200;
        StatusText := 'OK';
      end
      else if (URI = '/ping') or (URI = '/') then
      begin
        ResponseBody := '{"status":"ok"}';
        StatusCode := 200;
        StatusText := 'OK';
      end
      else
      begin
        ResponseBody := '{"error":"not found"}';
        StatusCode := 404;
        StatusText := 'Not Found';
      end;

      SendHttpResponse(ClientSocket, StatusCode, StatusText, ResponseBody);
      CnMCPLogger.LogResponse(StatusCode, ResponseBody);
    end;
  except
    on E: Exception do
    begin
      CnMCPLogger.LogError('HandleClient', E);
      SendHttpResponse(ClientSocket, 500, 'Internal Server Error', '{"error":"' + E.Message + '"}');
    end;
  end;
end;

procedure TCnMCPHttpServer.Execute;
var
  ClientSocket: TSocket;
  AddrLen: Integer;
  Addr: TSockAddrIn;
begin
  SetThreadName('MCPHttpServer');

  if not CreateListenSocket then Exit;

  while not FStopping do
  begin
    AddrLen := SizeOf(Addr);
    ClientSocket := accept(FListenSocket, @Addr, @AddrLen);
    if ClientSocket = INVALID_SOCKET then
    begin
      if not FStopping then
        CnMCPLogger.Log('accept() failed: %d', [WSAGetLastError]);
      Break;
    end;

    HandleClient(ClientSocket, Addr);
    closesocket(ClientSocket);
  end;

  if FListenSocket <> INVALID_SOCKET then
    closesocket(FListenSocket);
  WSACleanup;
end;

{$ENDIF}

end.
