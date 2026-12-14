unit CnDelphiCodeMCPLogger;

{$I DelphiCode.inc}

{$IFDEF CNWIZARDS_CNDELPHICODEWIZARD}

interface

uses
  Windows, SysUtils, Classes;

type
  TCnMCPLogger = class
  private
    FLogFile: string;
    FLogStream: TStream;
    FCriticalSection: TRTLCriticalSection;
    FEnabled: Boolean;
    procedure InternalWrite(const S: string);
  public
    constructor Create;
    destructor Destroy; override;
    function GetLogFilePath: string;
    procedure Log(const Msg: string); overload;
    procedure Log(const Fmt: string; Args: array of const); overload;
    procedure LogRequest(const Method, URI, Body: string);
    procedure LogResponse(const StatusCode: Integer; const Body: string);
    procedure LogError(const Msg: string; E: Exception);
    property Enabled: Boolean read FEnabled write FEnabled;
  end;

function CnMCPLogger: TCnMCPLogger;

implementation

uses
  CnWizConsts;

var
  GlobalMCPLogger: TCnMCPLogger = nil;
  LoggerCriticalSection: TRTLCriticalSection;

function CnMCPLogger: TCnMCPLogger;
begin
  EnterCriticalSection(LoggerCriticalSection);
  try
    if GlobalMCPLogger = nil then
      GlobalMCPLogger := TCnMCPLogger.Create;
    Result := GlobalMCPLogger;
  finally
    LeaveCriticalSection(LoggerCriticalSection);
  end;
end;

{ TCnMCPLogger }

constructor TCnMCPLogger.Create;
var
  LogDir: string;
begin
  inherited Create;
  InitializeCriticalSection(FCriticalSection);
  FEnabled := True;
  LogDir := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'DelphiCode\Logs\';
  ForceDirectories(LogDir);
  FLogFile := LogDir + 'delphicode_' + FormatDateTime('yyyy-mm-dd', Now) + '.log';
  try
    if FileExists(FLogFile) then
    begin
      FLogStream := TFileStream.Create(FLogFile, fmOpenWrite or fmShareDenyNone);
      FLogStream.Seek(0, soEnd);
    end
    else
      FLogStream := TFileStream.Create(FLogFile, fmCreate or fmShareDenyNone);
    Log('=== DelphiCode MCP Server Log Started ===');
    Log('PID: %d, Port: 53000', [GetCurrentProcessId]);
  except
    FLogStream := nil;
    FEnabled := False;
  end;
end;

destructor TCnMCPLogger.Destroy;
begin
  if FLogStream <> nil then
  begin
    Log('=== DelphiCode MCP Server Log Ended ===');
    FLogStream.Free;
  end;
  DeleteCriticalSection(FCriticalSection);
  inherited;
end;

procedure TCnMCPLogger.InternalWrite(const S: string);
var
  Bytes: TBytes;
begin
  if (FLogStream = nil) or not FEnabled then Exit;
  Bytes := TEncoding.UTF8.GetBytes(S + #13#10);
  EnterCriticalSection(FCriticalSection);
  try
    FLogStream.Write(Bytes[0], Length(Bytes));
  finally
    LeaveCriticalSection(FCriticalSection);
  end;
end;

procedure TCnMCPLogger.Log(const Msg: string);
begin
  InternalWrite(FormatDateTime('[hh:nn:ss.zzz] ', Now) + Msg);
end;

function TCnMCPLogger.GetLogFilePath: string;
begin
  Result := FLogFile;
end;

procedure TCnMCPLogger.Log(const Fmt: string; Args: array of const);
begin
  Log(Format(Fmt, Args));
end;

procedure TCnMCPLogger.LogRequest(const Method, URI, Body: string);
begin
  Log('>> REQ %s %s', [Method, URI]);
  if Body <> '' then
    Log('>> Body: %s', [Body]);
end;

procedure TCnMCPLogger.LogResponse(const StatusCode: Integer; const Body: string);
begin
  Log('<< RES %d', [StatusCode]);
  if Body <> '' then
    Log('<< Body: %s', [Body]);
end;

procedure TCnMCPLogger.LogError(const Msg: string; E: Exception);
begin
  Log('!! ERROR: %s: %s', [Msg, E.Message]);
end;

{$ENDIF}

initialization
  InitializeCriticalSection(LoggerCriticalSection);

finalization
  DeleteCriticalSection(LoggerCriticalSection);
  FreeAndNil(GlobalMCPLogger);

end.
