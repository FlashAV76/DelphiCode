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

unit CnDelphiCodeMCP;

{$I DelphiCode.inc}

{$IFDEF CNWIZARDS_CNDELPHICODEWIZARD}

interface

function CnMCPHandleRequest(const RequestBody: string): string;

implementation

uses
  SysUtils, Classes,
  CnDelphiCodeMCPTypes,
  CnDelphiCodeMCPTools,
  CnDelphiCodeMCPLogger;

function CnMCPHandleRequest(const RequestBody: string): string;
var
  Id, Method, Params: string;
  ToolName, ToolArgs: string;
  ResultStr: string;
begin
  CnMCPLogger.LogRequest('POST', '/mcp', RequestBody);
  try
    if not JsonRpcParseRequest(RequestBody, Id, Method, Params) then
    begin
      Result := JsonRpcError(Id, -32600, 'Invalid Request: not valid JSON-RPC 2.0');
      CnMCPLogger.LogResponse(200, Result);
      Exit;
    end;

    if Method = 'initialize' then
      ResultStr := '{"protocolVersion":"2024-11-05","capabilities":{"tools":{}},"serverInfo":{"name":"delphi-code-mcp","version":"1.0.0"}}'
    else if Method = 'notifications/initialized' then
      ResultStr := '{}'
    else if Method = 'notifications/cancelled' then
      ResultStr := '{}'
    else if Method = 'tools/list' then
      ResultStr := MCPBuildToolsList
    else if Method = 'tools/call' then
    begin
      CnMCPLogger.Log('tools/call: Params=%s', [Params]);
      ToolName := JsonGetString(Params, 'name');
      ToolArgs := JsonGetRawValue(Params, 'arguments');
      CnMCPLogger.Log('Calling MCPHandleToolCall: ToolName=%s, ToolArgs=%s', [ToolName, ToolArgs]);
      ResultStr := MCPHandleToolCall(ToolName, ToolArgs);
      CnMCPLogger.Log('MCPHandleToolCall returned: %s', [ResultStr]);
      // MCP clients (opencode) expect a CallToolResult: {"content":[{"type":"text","text":...}],"isError":bool}.
      // Wrapping the tool's JSON result in a text content block ensures the model
      // actually receives the output (e.g. compile errors). Without "content",
      // opencode sees an empty tool result and the model replies "no output".
      ResultStr := MCPWrapToolResult(ResultStr);
    end
    else
    begin
      // Unknown method: return a proper JSON-RPC error response with a top-level
      // "error" field. The old code stuffed {"error":...} into the "result" field,
      // so MCP clients treated unknown methods as a successful call that just
      // happened to produce no result.
      CnMCPLogger.Log('DEBUG: Method not found: %s', [Method]);
      Result := JsonRpcError(Id, -32601, 'Method not found: ' + Method);
      CnMCPLogger.LogResponse(200, Result);
      Exit;
    end;

    CnMCPLogger.Log('DEBUG: Method=%s, Id=%s, ResultStr.Length=%d, ResultStr=%s', [Method, Id, Length(ResultStr), ResultStr]);

    if JsonRpcIsNotification(RequestBody) then
    begin
      CnMCPLogger.Log('DEBUG: IsNotification=true, returning empty');
      Result := '';
    end
    else
    begin
      Result := JsonRpcResponse(Id, ResultStr);
      CnMCPLogger.Log('DEBUG: Response.Length=%d, Response=%s', [Length(Result), Result]);
    end;

    if Result <> '' then
      CnMCPLogger.LogResponse(200, Result);
  except
    on E: Exception do
    begin
      CnMCPLogger.LogError('CnMCPHandleRequest', E);
      if Id = '' then Id := 'null';
      Result := JsonRpcError(Id, -32603, 'Internal error: ' + E.Message);
      CnMCPLogger.LogResponse(200, Result);
    end;
  end;
end;

{$ENDIF}
end.
