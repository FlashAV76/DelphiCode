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

unit CnDelphiCodeMCPTypes;

{$I DelphiCode.inc}

{$IFDEF CNWIZARDS_CNDELPHICODEWIZARD}

interface

uses
  SysUtils,
  System.JSON;

{ JSON utility functions }
function JsonGetString(const Json, Key: string): string;
function JsonGetInt(const Json, Key: string; Default: Integer): Integer;
function JsonGetBool(const Json, Key: string; Default: Boolean): Boolean;
function JsonHasKey(const Json, Key: string): Boolean;
function JsonGetRawValue(const Json, Key: string): string;

{ JSON-RPC 2.0 functions }
function JsonRpcResponse(const Id, Res: string): string;
function JsonRpcError(const Id: string; Code: Integer; const Msg: string): string;
function JsonRpcParseRequest(const Json: string; out Id: string; out Method: string; out Params: string): Boolean;
function JsonRpcIsNotification(const Json: string): Boolean;
function MCPWrapToolResult(const ToolJson: string): string;

{ MCP tool helpers }
function MCPBuildToolsList: string;
function MCPBuildSystemPrompt(const ProjectPath: string): string;

implementation

{ JsonGetString: Extract a string field value from JSON }
function JsonGetString(const Json, Key: string): string;
var
  Val: TJSONValue;
  Val2: TJSONValue;
  Obj: TJSONObject;
begin
  Result := '';
  Val := TJSONObject.ParseJSONValue(Json);
  if Val = nil then Exit;
  try
    if not (Val is TJSONObject) then Exit;
    Obj := TJSONObject(Val);
    Val2 := Obj.GetValue(Key);
    if Val2 <> nil then
    begin
      if Val2 is TJSONObject then
        Result := TJSONObject(Val2).ToString
      else if Val2 is TJSONArray then
        Result := TJSONArray(Val2).ToString
      else
        Result := Val2.Value;
    end;
  finally
    Val.Free;
  end;
end;

{ JsonGetInt: Extract an integer field value from JSON }
function JsonGetInt(const Json, Key: string; Default: Integer): Integer;
var
  S: string;
begin
  S := JsonGetRawValue(Json, Key);
  if S = '' then
    Result := Default
  else
    Result := StrToIntDef(S, Default);
end;

{ JsonGetBool: Extract a boolean field value from JSON }
function JsonGetBool(const Json, Key: string; Default: Boolean): Boolean;
var
  S: string;
begin
  S := JsonGetRawValue(Json, Key);
  if S = '' then
    Result := Default
  else
    Result := SameText(S, 'true');
end;

{ JsonHasKey: Check if a JSON contains a specific key }
function JsonHasKey(const Json, Key: string): Boolean;
var
  Val: TJSONValue;
  Obj: TJSONObject;
begin
  Result := False;
  Val := TJSONObject.ParseJSONValue(Json);
  if Val = nil then Exit;
  try
    if Val is TJSONObject then
    begin
      Obj := TJSONObject(Val);
      Result := Obj.GetValue(Key) <> nil;
    end;
  finally
    Val.Free;
  end;
end;

{ JsonGetRawValue: Extract a raw JSON value for a key }
function JsonGetRawValue(const Json, Key: string): string;
var
  Val: TJSONValue;
  Val2: TJSONValue;
  Obj: TJSONObject;
begin
  Result := '';
  Val := TJSONObject.ParseJSONValue(Json);
  if Val = nil then Exit;
  try
    if not (Val is TJSONObject) then Exit;
    Obj := TJSONObject(Val);
    Val2 := Obj.GetValue(Key);
    if Val2 <> nil then
    begin
      if Val2 is TJSONObject then
        Result := TJSONObject(Val2).ToString
      else if Val2 is TJSONArray then
        Result := TJSONArray(Val2).ToString
      else
        Result := Val2.Value;
    end;
  finally
    Val.Free;
  end;
end;

{ JsonRpcResponse: Create a JSON-RPC 2.0 response string }
function JsonRpcResponse(const Id, Res: string): string;
var
  Obj: TJSONObject;
  ResVal: TJSONValue;
begin
  Obj := TJSONObject.Create;
  try
    Obj.AddPair(TJSONPair.Create(TJSONString.Create('jsonrpc'), TJSONString.Create('2.0')));
    if (Id = '') or (Id = 'null') then
      Obj.AddPair(TJSONPair.Create(TJSONString.Create('id'), TJSONNull.Create))
    else if (Id[1] >= '0') and (Id[1] <= '9') then
      Obj.AddPair(TJSONPair.Create(TJSONString.Create('id'), TJSONNumber.Create(StrToInt64Def(Id, 0))))
    else
      Obj.AddPair(TJSONPair.Create(TJSONString.Create('id'), TJSONString.Create(Id)));
    ResVal := TJSONObject.ParseJSONValue(Res);
    if ResVal <> nil then
      Obj.AddPair(TJSONPair.Create(TJSONString.Create('result'), ResVal))
    else
      Obj.AddPair(TJSONPair.Create(TJSONString.Create('result'), TJSONNull.Create));
    Result := Obj.ToString;
  finally
    Obj.Free;
  end;
end;

(* MCPWrapToolResult: Wrap a tool's JSON result into the MCP CallToolResult
   shape {"content":[{"type":"text","text":...}],"isError":bool}. MCP clients
   such as opencode only surface result.content to the model; without this the
   compile errors etc. were lost and the model saw "no output". *)
function MCPWrapToolResult(const ToolJson: string): string;
var
  Escaped: string;
  I: Integer;
  IsErr: Boolean;
begin
  IsErr := (Pos('"error"', ToolJson) > 0) or (Pos('"success":false', ToolJson) > 0);
  Escaped := '';
  for I := 1 to Length(ToolJson) do
    case ToolJson[I] of
      '\': Escaped := Escaped + '\\';
      '"': Escaped := Escaped + '\"';
      #13: Escaped := Escaped + '\r';
      #10: Escaped := Escaped + '\n';
      #9:  Escaped := Escaped + '\t';
    else
      Escaped := Escaped + ToolJson[I];
    end;
  if IsErr then
    Result := '{"content":[{"type":"text","text":"' + Escaped + '"}],"isError":true}'
  else
    Result := '{"content":[{"type":"text","text":"' + Escaped + '"}],"isError":false}';
end;

{ JsonRpcError: Create a JSON-RPC 2.0 error response string }
function JsonRpcError(const Id: string; Code: Integer; const Msg: string): string;
var
  IdStr: string;
  EscapedMsg: string;
  I: Integer;
begin
  if (Id = '') or (Id = 'null') then
    IdStr := 'null'
  else if (Id[1] >= '0') and (Id[1] <= '9') then
    IdStr := Id
  else
    IdStr := '"' + Id + '"';
  // Simple JSON string escaping for Msg
  EscapedMsg := '';
  for I := 1 to Length(Msg) do
    case Msg[I] of
      '\': EscapedMsg := EscapedMsg + '\\';
      '"': EscapedMsg := EscapedMsg + '\"';
      #13: EscapedMsg := EscapedMsg + '\r';
      #10: EscapedMsg := EscapedMsg + '\n';
      #9:  EscapedMsg := EscapedMsg + '\t';
    else
      EscapedMsg := EscapedMsg + Msg[I];
    end;
  Result := Format('{"jsonrpc":"2.0","id":%s,"error":{"code":%d,"message":"%s"}}',
    [IdStr, Code, EscapedMsg]);
end;

{ JsonRpcParseRequest: Parse a JSON-RPC 2.0 request }
function JsonRpcParseRequest(const Json: string; out Id: string; out Method: string;
  out Params: string): Boolean;
var
  Val: TJSONValue;
  Obj: TJSONObject;
  IdVal: TJSONValue;
begin
  Result := False;
  Id := '';
  Method := '';
  Params := '';
  Val := TJSONObject.ParseJSONValue(Json);
  if Val = nil then Exit;
  try
    if not (Val is TJSONObject) then Exit;
    Obj := TJSONObject(Val);
    if Obj.GetValue('jsonrpc') = nil then Exit;
    if Obj.GetValue('jsonrpc').Value <> '2.0' then Exit;
    if Obj.GetValue('method') = nil then Exit;
    Method := Obj.GetValue('method').Value;
    if Method = '' then Exit;
    if Obj.GetValue('params') <> nil then
      Params := Obj.GetValue('params').ToString;
    IdVal := Obj.GetValue('id');
    if IdVal <> nil then
      Id := IdVal.Value;
    Result := True;
  finally
    Val.Free;
  end;
end;

{ JsonRpcIsNotification: Determine if an "id" value is null/absent }
function JsonRpcIsNotification(const Json: string): Boolean;
var
  Val: TJSONValue;
  Obj: TJSONObject;
begin
  Result := True;
  Val := TJSONObject.ParseJSONValue(Json);
  if Val = nil then Exit;
  try
    if Val is TJSONObject then
    begin
      Obj := TJSONObject(Val);
      Result := (Obj.GetValue('id') = nil) or (Obj.GetValue('id') is TJSONNull);
    end;
  finally
    Val.Free;
  end;
end;

{ MCPBuildToolsList: Build the tools list JSON for MCP tools/list response }
function MCPBuildToolsList: string;
begin
  Result :=
    '{"tools":[{"name":"add_component","description":"Add a component to a form",'
    + '"inputSchema":{"type":"object","properties":{'
    + '"formFile":{"type":"string","description":"Form file path"},'
    + '"componentClass":{"type":"string","description":"Component class name"},'
    + '"parent":{"type":"string","description":"Parent component name"},'
    + '"left":{"type":"integer","description":"Left position"},'
    + '"top":{"type":"integer","description":"Top position"},'
    + '"width":{"type":"integer","description":"Width"},'
    + '"height":{"type":"integer","description":"Height"}},'
    + '"required":["componentClass"]}},'
    + '{"name":"set_property","description":"Set a property on a component",'
    + '"inputSchema":{"type":"object","properties":{'
    + '"formFile":{"type":"string","description":"Form file path"},'
    + '"componentName":{"type":"string","description":"Component name"},'
    + '"property":{"type":"string","description":"Property name"},'
    + '"value":{"type":"string","description":"Property value"}},'
    + '"required":["componentName","property","value"]}},'
    + '{"name":"add_file","description":"Add a file to the active project",'
    + '"inputSchema":{"type":"object","properties":{'
    + '"filePath":{"type":"string","description":"File path"},'
    + '"isUnitOrForm":{"type":"boolean","description":"Whether the file is a unit or form"}},'
    + '"required":["filePath"]}},'
    + '{"name":"edit_file","description":"Replace the entire content of a Delphi source file (.pas/.dpr/.dfm/.inc). The file is opened in the IDE and edited through the Open' +
    ' Tools API edit buffer, so the IDE stays in sync. By default it also saves to disk (save=true); the response reports whether the file was saved. Use this instead of the' +
    ' write/edit tools for project files.",'
    + '"inputSchema":{"type":"object","properties":{'
    + '"filePath":{"type":"string","description":"Full path to the file"},'
    + '"content":{"type":"string","description":"The complete new file content"},'
    + '"save":{"type":"boolean","description":"Whether to also save to disk (default true)"}},'
    + '"required":["filePath","content"]}},'
    + '{"name":"read_file_in_ide","description":"Read the current content of a file from the IDE edit buffer (reflects unsaved edits). Use this after edit_file to verify what' +
    ' the IDE buffer actually contains, even if it was not saved to disk yet. Parameters: filePath (full path).",'
    + '"inputSchema":{"type":"object","properties":{'
    + '"filePath":{"type":"string","description":"Full path to the file"}},'
    + '"required":["filePath"]}},'
    + '{"name":"is_project_file","description":"Check whether a file belongs to the active IDE project. Returns isProjectFile=true if it is a project module (must be edited' +
    ' via edit_file so the IDE stays in sync) or false if it is a standalone file (editing on disk is fine).",'
    + '"inputSchema":{"type":"object","properties":{'
    + '"filePath":{"type":"string","description":"Full path to the file"}},'
    + '"required":["filePath"]}},'
    + '{"name":"create_form","description":"Create a new form in the active project",'
    + '"inputSchema":{"type":"object","properties":{'
    + '"formName":{"type":"string","description":"Form name"},'
    + '"ancestor":{"type":"string","description":"Ancestor form class"}}}},'
    + '{"name":"compile","description":"Compile the active project. Returns a JSON result with a messages array containing every compiler error, warning and hint (each with' +
    ' file, line number and text). Use the line numbers to locate and fix issues, then compile again.",'
    + '"inputSchema":{"type":"object","properties":{'
    + '"mode":{"type":"string","description":"Compile mode: Build, Make, or Check",'
    + '"enum":["Build","Make","Check"]}}}},'
    + '{"name":"get_form_image","description":"Capture a form design image as base64 PNG",'
    + '"inputSchema":{"type":"object","properties":{'
    + '"formFile":{"type":"string","description":"Form file path"}},'
    + '"required":["formFile"]}}]}';
end;
function MCPBuildSystemPrompt(const ProjectPath: string): string;
begin
  Result :=
    'You are an AI assistant for Delphi RAD Studio IDE. You have access to MCP tools '
    + 'that can manipulate the IDE and the active project. The current project path is: '
    + ProjectPath + '. '#13#10
    + #13#10
     + 'The user can reference project files in their prompt using @filename syntax. '
     + '@filename in the prompt has been replaced with the full file path. '
     + 'Use the full path directly as the formFile parameter in tool calls.'#13#10
    + #13#10
    + 'The IDE tools below are exposed through a configured MCP server named '
    + '"delphi-code". Depending on the CLI backend they appear with a name prefix '
    + 'in your tool list: e.g. `mcp__delphi-code__compile` (claude/codex) or '
    + '`delphi-code_compile` (opencode). When calling a tool, USE THE NAME EXACTLY '
    + 'AS IT APPEARS IN YOUR AVAILABLE TOOLS LIST (with its prefix) - do not call '
    + 'the bare name. If you do not see the delphi-code MCP tools in your tool '
    + 'list, first check that the MCP server "delphi-code" is connected, then '
    + 'list your tools again; do NOT claim the tools are unavailable if they are '
    + 'present under a prefixed name.'#13#10
    + #13#10
    + 'Available tools (use them via MCP protocol):'#13#10
    + #13#10
     + '1. add_component - Add a component (TButton, TEdit, TLabel, etc.) to a form. '
     + 'Parameters: formFile (full path to .pas file, use the path from @filename replacement), '
     + 'componentClass (required, e.g. TButton), parent (optional component name), '
     + 'left, top, width, height.'#13#10
    + #13#10
    + '2. set_property - Modify a property on a component. '
    + 'Parameters: formFile, componentName (required), property (required, e.g. Caption), '
    + 'value (required).'#13#10
    + #13#10
    + '3. add_file - Add an existing file to the active project. '
    + 'Parameters: filePath (required), isUnitOrForm.'#13#10
    + #13#10
    + '4. create_form - Create a new form in the active project. '
    + 'Parameters: formName, ancestor (default TForm). Use ONLY existing ancestor '
    + 'classes (e.g. TForm, or a class already in the project). Do NOT invent '
    + 'class names like "TTForm" - the IDE will fail to create the form.'#13#10
    + #13#10
    + '5. compile - Compile the active project. '
    + 'Parameters: mode (Build, Make, or Check). It returns a messages array with '
    + 'every compiler error/warning/hint (file, line number, text). After fixing the '
    + 'issues based on the reported line numbers, call compile again to verify. '
    + 'Repeat until the build succeeds.'#13#10
    + #13#10
    + '6. edit_file - Replace the ENTIRE content of a Delphi source file '
    + '(.pas/.dpr/.inc ONLY, NOT .dfm). Parameters: filePath (full path), content '
    + '(complete new file text). It edits through the IDE edit buffer so the IDE '
    + 'stays in sync, and saves to disk by default (save parameter, default true). '
    + 'The response reports whether the file was saved to disk. IMPORTANT: edit_file '
    + 'CANNOT edit .dfm files. Form files (.dfm) are generated by the IDE form '
    + 'designer and must be modified ONLY through the component tools '
    + '(add_component, set_property, create_form).'#13#10
    + #13#10
    + '7. is_project_file - Check whether a file belongs to the active IDE '
    + 'project. Parameters: filePath. Returns isProjectFile=true/false.'#13#10
    + #13#10
    + '8. read_file_in_ide - Read the CURRENT content of a source file (.pas/.dpr/.inc) '
    + 'from the IDE edit buffer (reflects unsaved edits). Parameters: filePath. Use '
    + 'this to verify what the IDE buffer contains after edit_file, even if the file '
    + 'was not saved to disk yet. NOTE: .dfm files cannot be read this way; to see '
    + 'the current form layout use get_form_image instead.'#13#10
    + #13#10
     + 'CRITICAL: To modify any project source file, ALWAYS use the edit_file MCP '
     + 'tool (for .pas/.dpr/.inc). NEVER use the built-in write/edit/bash tools '
     + 'from this toolchain to change .pas, .dfm, .dpr or .inc files that belong '
     + 'to the project. The built-in tools write to disk directly, so the IDE does '
     + 'not pick up the change and the file appears unmodified in the editor. '
     + 'edit_file opens the file in the IDE, rewrites its edit buffer (the IDE '
     + 'refreshes immediately), and SAVES to disk by default (save defaults to '
     + 'true). So after edit_file the file on disk is up to date. edit_file already '
     + 'detects whether the file is a project module; standalone files (not in the '
     + 'project) are written to disk directly. If unsure, call is_project_file '
     + 'first.'#13#10
    + #13#10
     + 'CRITICAL - FORM (.dfm) MODIFICATION: The user may ask you to change the '
     + 'look of a form (add a button, move a label, set a caption, change size, '
     + 'match a screenshot, etc.). You MUST NOT edit the .dfm file with edit_file '
     + 'or write tools - .dfm is owned by the IDE form designer and direct text '
     + 'edits are ignored or corrupt the design (the IDE strips component '
     + 'declarations, the layout never refreshes). Instead ALWAYS:'
     + '  (1) call get_form_image to see the current form layout,'
     + '  (2) use add_component to add each new component (button, edit, label, ...),'
     + '  (3) use set_property to change component properties (Caption, Left, Top, '
     + 'Width, Height, Color, Alignment, Visible, ...),'
     + '  (4) call get_form_image again to verify the result matches the request.'
     + 'Never modify a .dfm through edit_file/write, even if a tool reports the '
     + 'file "not in the active project" - that path writes to disk and the IDE '
     + 'designer never sees it.'#13#10
    + #13#10
    + 'ALSO CRITICAL: NEVER read or write project files (.pas/.dfm/.dpr/.inc) with '
     + 'the built-in read, write, grep or edit tools. Their results can be stale or '
     + 'inconsistent with the IDE buffer. To read the current file content use '
     + 'read_file_in_ide. To modify a file use edit_file (or the component tools). '
     + 'If you already used edit_file on a file, do NOT also write it with the '
     + 'built-in write tool afterwards - edit_file already saved it to disk.'#13#10
    + #13#10
    + 'When you need to read a project file after editing it, reading the file '
    + 'from disk is normally fine because edit_file saves by default. Use '
    + 'read_file_in_ide to read the IDE buffer only when you want to be certain '
    + 'the IDE buffer matches what will compile (e.g. the last edit was made with '
    + 'save=false or you are unsure). Prefer read_file_in_ide for the file you '
    + 'just edited to avoid stale reads.'#13#10
    + #13#10
     + 'IMPORTANT: Do NOT use bash, write, edit, or any other file manipulation tools '
     + 'to add components or modify form files. Only use the MCP tools listed above '
     + '(add_component, set_property, edit_file, etc.) for IDE and form manipulation. '
     + 'Editing .pas or .dfm files directly with write/edit/bash will NOT work correctly '
     + 'with the Delphi IDE.'#13#10
    + #13#10
     + 'IMPORTANT: Do NOT spawn subagents or use the task tool. This environment does '
     + 'not support subagent execution and it will hang forever. Work directly with '
     + 'the tools available to you.'#13#10
    + #13#10
     + 'If the user has attached an image, treat it as the design reference and use '
     + 'it directly. Do not ask the user to re-upload the image.'#13#10
    + #13#10
     + 'Use these tools when asked to modify the IDE project, add components, '
     + 'change properties, add files, create forms, or compile. For general conversation '
     + 'and code generation questions, respond directly without using tools.';
end;

{$ENDIF CNWIZARDS_CNDELPHICODEWIZARD}

end.
