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
{
  MCP Tool Handlers for Delphi Code Wizard
  Implements ToolsAPI operations: add component, set property, add file,
  create form, compile project.
}

unit CnDelphiCodeMCPTools;

{$I DelphiCode.inc}

{$IFDEF CNWIZARDS_CNDELPHICODEWIZARD}

interface

uses
  SysUtils, TypInfo, ToolsAPI,
  CnDelphiCodeMCPTypes, CnDelphiCodeMCPLogger,
  System.JSON;

function MCPHandleToolCall(const ToolName, ParamsJson: string): string;

// Diff queue: MCP edit tools push the git diff they produced so the chat panel
// (which polls opencode's message stream) can display file edits. Thread-safe.
procedure MCPPushDiff(const DiffText: string);
function MCPPopDiff: string;

function ToolAddComponent(const ParamsJson: string): string;
function ToolSetProperty(const ParamsJson: string): string;
function ToolAddFile(const ParamsJson: string): string;
function ToolEditFile(const ParamsJson: string): string;
function ReadSourceEditorText(Editor: IOTASourceEditor): string;
function ToolReadFileInIde(const ParamsJson: string): string;
function ToolIsProjectFile(const ParamsJson: string): string;
function ToolCreateForm(const ParamsJson: string): string;
function ToolCompile(const ParamsJson: string): string;
function ToolGetFormImage(const ParamsJson: string): string;

implementation

uses
  Classes, Windows, Vcl.Controls, Vcl.Graphics, Vcl.Forms, Vcl.Imaging.pngimage,
  System.NetEncoding, CnWizUtils;

var
  MDiffQueue: TStringList = nil;
  MDiffLock: TRTLCriticalSection;
  MDiffLockInit: Boolean = False;

procedure EnsureDiffLock;
begin
  if not MDiffLockInit then
  begin
    InitializeCriticalSection(MDiffLock);
    MDiffLockInit := True;
  end;
end;

procedure MCPPushDiff(const DiffText: string);
begin
  if DiffText = '' then Exit;
  EnsureDiffLock;
  EnterCriticalSection(MDiffLock);
  try
    if MDiffQueue = nil then
      MDiffQueue := TStringList.Create;
    // Cap the queue so it cannot grow unbounded.
    if MDiffQueue.Count > 100 then
      MDiffQueue.Delete(0);
    MDiffQueue.Add(DiffText);
  finally
    LeaveCriticalSection(MDiffLock);
  end;
end;

function MCPPopDiff: string;
begin
  Result := '';
  EnsureDiffLock;
  EnterCriticalSection(MDiffLock);
  try
    if (MDiffQueue <> nil) and (MDiffQueue.Count > 0) then
    begin
      Result := MDiffQueue[0];
      MDiffQueue.Delete(0);
    end;
  finally
    LeaveCriticalSection(MDiffLock);
  end;
end;

// Simple unified diff between two strings (line based). Emits a compact
// diff --git style block sufficient for diff2html.
function BuildUnifiedDiff(const OldText, NewText, FileName: string): string;
var
  OldLines, NewLines: TStringList;
  I, J: Integer;
  LCS: array of array of Integer;
  DiffOps: array of Integer; // 0=common,1=del,2=add
  Ops: array of Integer;
  OpCount: Integer;
  A, B: Integer;
begin
  Result := '';
  if OldText = NewText then Exit;
  OldLines := TStringList.Create;
  NewLines := TStringList.Create;
  try
    OldLines.Text := OldText;
    NewLines.Text := NewText;
    // LCS length matrix
    SetLength(LCS, OldLines.Count + 1, NewLines.Count + 1);
    for I := OldLines.Count - 1 downto 0 do
      for J := NewLines.Count - 1 downto 0 do
      begin
        if OldLines[I] = NewLines[J] then
          LCS[I, J] := LCS[I + 1, J + 1] + 1
        else if LCS[I + 1, J] >= LCS[I, J + 1] then
          LCS[I, J] := LCS[I + 1, J]
        else
          LCS[I, J] := LCS[I, J + 1];
      end;
    // Walk LCS to build ops
    SetLength(Ops, OldLines.Count + NewLines.Count + 1);
    OpCount := 0;
    I := 0; J := 0;
    while (I < OldLines.Count) and (J < NewLines.Count) do
    begin
      if OldLines[I] = NewLines[J] then
      begin
        Ops[OpCount] := 0; Inc(OpCount);
        Inc(I); Inc(J);
      end
      else if LCS[I + 1, J] >= LCS[I, J + 1] then
      begin
        Ops[OpCount] := 1; Inc(OpCount);
        Inc(I);
      end
      else
      begin
        Ops[OpCount] := 2; Inc(OpCount);
        Inc(J);
      end;
    end;
    while I < OldLines.Count do
    begin
      Ops[OpCount] := 1; Inc(OpCount); Inc(I);
    end;
    while J < NewLines.Count do
    begin
      Ops[OpCount] := 2; Inc(OpCount); Inc(J);
    end;
    // Count changed lines
    A := 0; B := 0;
    for I := 0 to OpCount - 1 do
      if Ops[I] = 1 then Inc(A)
      else if Ops[I] = 2 then Inc(B);
    // Emit
    Result := 'diff --git a/' + FileName + ' b/' + FileName + #10;
    Result := Result + '--- a/' + FileName + #10;
    Result := Result + '+++ b/' + FileName + #10;
    Result := Result + '@@ -1,' + IntToStr(OldLines.Count) + ' +1,' + IntToStr(NewLines.Count) + ' @@' + #10;
    I := 0; J := 0;
    for A := 0 to OpCount - 1 do
    begin
      case Ops[A] of
        0: begin
             Result := Result + ' ' + OldLines[I] + #10;
             Inc(I); Inc(J);
           end;
        1: begin
             Result := Result + '-' + OldLines[I] + #10;
             Inc(I);
           end;
        2: begin
             Result := Result + '+' + NewLines[J] + #10;
             Inc(J);
           end;
      end;
    end;
  finally
    OldLines.Free;
    NewLines.Free;
  end;
end;

{ JSON helper functions for building MCP responses }
function JsonError(const Msg: string): string;
var
  I: Integer;
  Escaped: string;
begin
  Escaped := '';
  for I := 1 to Length(Msg) do
    case Msg[I] of
      '\': Escaped := Escaped + '\\';
      '"': Escaped := Escaped + '\"';
      #13: Escaped := Escaped + '\r';
      #10: Escaped := Escaped + '\n';
      #9:  Escaped := Escaped + '\t';
    else
      Escaped := Escaped + Msg[I];
    end;
  Result := '{"error":"' + Escaped + '"}';
end;

function JsonSuccess: string;
begin
  Result := '{"success":true}';
end;

function FindFormEditor(const FormModule: IOTAModule): IOTAFormEditor;
var
  I: Integer;
  Editor: IOTAEditor;
begin
  Result := nil;
  for I := 0 to FormModule.GetModuleFileCount - 1 do
  begin
    Editor := FormModule.GetModuleFileEditor(I);
    if Supports(Editor, IOTAFormEditor, Result) then
      Exit;
  end;
end;

{ TSourceFile }

type
  TSourceFile = class(TInterfacedObject, IOTAFile)
  private
    FSource: string;
  public
    constructor Create(const Source: string);
    function GetSource: string;
    function GetAge: TDateTime;
  end;

constructor TSourceFile.Create(const Source: string);
begin
  inherited Create;
  FSource := Source;
end;

function TSourceFile.GetSource: string;
begin
  Result := FSource;
end;

function TSourceFile.GetAge: TDateTime;
begin
  Result := -1;
end;

{ TFormCreator }

type
  TFormCreator = class(TInterfacedObject, IOTACreator, IOTAModuleCreator)
  private
    FFormName: string;
    FAncestor: string;
    FOwner: IOTAModule;
  public
    constructor Create(const FormName, Ancestor: string; Owner: IOTAModule);
    function GetCreatorType: string;
    function GetExisting: Boolean;
    function GetFileSystem: string;
    function GetOwner: IOTAModule;
    function GetUnnamed: Boolean;
    function GetAncestorName: string;
    function GetImplFileName: string;
    function GetIntfFileName: string;
    function GetFormName: string;
    function GetMainForm: Boolean;
    function GetShowForm: Boolean;
    function GetShowSource: Boolean;
    function NewFormFile(const FormIdent, AncestorIdent: string): IOTAFile;
    function NewImplSource(const ModuleIdent, FormIdent, AncestorIdent: string): IOTAFile;
    function NewIntfSource(const ModuleIdent, FormIdent, AncestorIdent: string): IOTAFile;
    procedure FormCreated(const FormEditor: IOTAFormEditor);
  end;

constructor TFormCreator.Create(const FormName, Ancestor: string; Owner: IOTAModule);
begin
  inherited Create;
  FFormName := FormName;
  FAncestor := Ancestor;
  FOwner := Owner;
end;

function TFormCreator.GetCreatorType: string;
begin
  Result := 'Form';
end;

function TFormCreator.GetExisting: Boolean;
begin
  Result := False;
end;

function TFormCreator.GetFileSystem: string;
begin
  Result := '';
end;

function TFormCreator.GetOwner: IOTAModule;
begin
  Result := FOwner;
end;

function TFormCreator.GetUnnamed: Boolean;
begin
  Result := True;
end;

function TFormCreator.GetAncestorName: string;
begin
  if FAncestor = '' then
    Result := 'TForm'
  else
    Result := FAncestor;
end;

function TFormCreator.GetImplFileName: string;
begin
  Result := '';
end;

function TFormCreator.GetIntfFileName: string;
begin
  Result := '';
end;

function TFormCreator.GetFormName: string;
begin
  Result := FFormName;
end;

function TFormCreator.GetMainForm: Boolean;
begin
  Result := False;
end;

function TFormCreator.GetShowForm: Boolean;
begin
  Result := True;
end;

function TFormCreator.GetShowSource: Boolean;
begin
  Result := True;
end;

function TFormCreator.NewFormFile(const FormIdent, AncestorIdent: string): IOTAFile;
begin
  Result := nil;
end;

function TFormCreator.NewImplSource(const ModuleIdent, FormIdent, AncestorIdent: string): IOTAFile;
var
  Source: string;
begin
  Source :=
    'unit ' + ModuleIdent + ';'#13#10 +
    ''#13#10 +
    'interface'#13#10 +
    ''#13#10 +
    'uses'#13#10 +
    '  Windows, Messages, SysUtils, Variants, Classes, Graphics, Controls, Forms,'#13#10 +
    '  Dialogs;'#13#10 +
    ''#13#10 +
    'type'#13#10 +
    '  T' + FormIdent + ' = class(' + AncestorIdent + ')'#13#10 +
    '  private'#13#10 +
    '    { Private declarations }'#13#10 +
    '  public'#13#10 +
    '    { Public declarations }'#13#10 +
    '  end;'#13#10 +
    ''#13#10 +
    'var'#13#10 +
    '  ' + FormIdent + ': T' + FormIdent + ';'#13#10 +
    ''#13#10 +
    'implementation'#13#10 +
    ''#13#10 +
    '{$R *.dfm}'#13#10 +
    ''#13#10 +
    'end.'#13#10;
  Result := TSourceFile.Create(Source);
end;

function TFormCreator.NewIntfSource(const ModuleIdent, FormIdent, AncestorIdent: string): IOTAFile;
begin
  Result := nil;
end;

procedure TFormCreator.FormCreated(const FormEditor: IOTAFormEditor);
begin
end;

{ TCompileNotifier }

type
  TCompileNotifier = class(TInterfacedObject, IOTANotifier, IOTAModuleNotifier,
    IOTACompileNotifier)
  public
    procedure AfterSave;
    procedure BeforeSave;
    procedure Destroyed;
    procedure Modified;
    function CheckOverwrite: Boolean;
    procedure ModuleRenamed(const NewName: string);
    procedure ProjectCompileStarted(const Project: IOTAProject; Mode: TOTACompileMode);
    procedure ProjectCompileFinished(const Project: IOTAProject; Result: TOTACompileResult);
    procedure ProjectGroupCompileStarted(Mode: TOTACompileMode);
    procedure ProjectGroupCompileFinished(Result: TOTACompileResult);
  end;

procedure TCompileNotifier.AfterSave;
begin
end;

procedure TCompileNotifier.BeforeSave;
begin
end;

procedure TCompileNotifier.Destroyed;
begin
end;

procedure TCompileNotifier.Modified;
begin
end;

function TCompileNotifier.CheckOverwrite: Boolean;
begin
  Result := True;
end;

procedure TCompileNotifier.ModuleRenamed(const NewName: string);
begin
end;

procedure TCompileNotifier.ProjectCompileStarted(const Project: IOTAProject; Mode: TOTACompileMode);
begin
  CnMCPLogger.Log('Compile started: %s', [Project.FileName]);
end;

procedure TCompileNotifier.ProjectCompileFinished(const Project: IOTAProject;
  Result: TOTACompileResult);
const
  ResultStrs: array[TOTACompileResult] of string = (
    'Succeeded', 'Failed', 'Aborted');
begin
  CnMCPLogger.Log('Compile finished: %s', [ResultStrs[Result]]);
end;

procedure TCompileNotifier.ProjectGroupCompileStarted(Mode: TOTACompileMode);
begin
end;

procedure TCompileNotifier.ProjectGroupCompileFinished(Result: TOTACompileResult);
begin
end;

{ MCPHandleToolCall }

function MCPHandleToolCall(const ToolName, ParamsJson: string): string;
begin
  CnMCPLogger.Log('MCPHandleToolCall: %s', [ToolName]);
  if ToolName = 'add_component' then
    Result := ToolAddComponent(ParamsJson)
  else if ToolName = 'set_property' then
    Result := ToolSetProperty(ParamsJson)
  else if ToolName = 'add_file' then
    Result := ToolAddFile(ParamsJson)
  else if ToolName = 'edit_file' then
    Result := ToolEditFile(ParamsJson)
  else if ToolName = 'read_file_in_ide' then
    Result := ToolReadFileInIde(ParamsJson)
  else if ToolName = 'is_project_file' then
    Result := ToolIsProjectFile(ParamsJson)
  else if ToolName = 'create_form' then
    Result := ToolCreateForm(ParamsJson)
  else if ToolName = 'compile' then
    Result := ToolCompile(ParamsJson)
  else if ToolName = 'get_form_image' then
    Result := ToolGetFormImage(ParamsJson)
  else
    Result := JsonError('Unknown tool: ' + ToolName);
end;

{ ToolAddComponent }

function ToolAddComponent(const ParamsJson: string): string;
var
  FormFile: string;
  ComponentClass: string;
  ParentName: string;
  Left, Top, Width, Height: Integer;
  ModuleServices: IOTAModuleServices;
  FormModule: IOTAModule;
  FormEditor: IOTAFormEditor;
  RootComp, NewComp: IOTAComponent;
  NameValue, RootName: string;
  Obj, CompObj: TJSONObject;
  I: Integer;
begin
  CnMCPLogger.Log('ToolAddComponent: START, ParamsJson=%s', [ParamsJson]);
  try
    FormFile := JsonGetString(ParamsJson, 'formFile');
    ComponentClass := JsonGetString(ParamsJson, 'componentClass');
    ParentName := JsonGetString(ParamsJson, 'parent');
    Left := JsonGetInt(ParamsJson, 'left', 100);
    Top := JsonGetInt(ParamsJson, 'top', 100);
    Width := JsonGetInt(ParamsJson, 'width', 75);
    Height := JsonGetInt(ParamsJson, 'height', 25);
    CnMCPLogger.Log('ToolAddComponent: parsed, formFile=%s, componentClass=%s, parent=%s, left=%d, top=%d, w=%d, h=%d',
      [FormFile, ComponentClass, ParentName, Left, Top, Width, Height]);

    if ComponentClass = '' then
      Exit(JsonError('componentClass is required'));

    CnMCPLogger.Log('ToolAddComponent: getting ModuleServices...');
    ModuleServices := BorlandIDEServices as IOTAModuleServices;
    CnMCPLogger.Log('ToolAddComponent: ModuleServices OK, ThreadID=%d', [GetCurrentThreadId]);

    if FormFile = '' then
    begin
      CnMCPLogger.Log('ToolAddComponent: getting CurrentModule...');
      FormModule := ModuleServices.CurrentModule;
      CnMCPLogger.Log('ToolAddComponent: CurrentModule=%d', [NativeInt(Pointer(FormModule))]);
    end
    else
    begin
      CnMCPLogger.Log('ToolAddComponent: FindFormModule...');
      FormModule := ModuleServices.FindFormModule(FormFile);
      CnMCPLogger.Log('ToolAddComponent: FindFormModule=%d', [NativeInt(Pointer(FormModule))]);
      if FormModule = nil then
      begin
        FormModule := ModuleServices.FindFormModule(ChangeFileExt(FormFile, '.dfm'));
        CnMCPLogger.Log('ToolAddComponent: FindFormModule(.dfm)=%d', [NativeInt(Pointer(FormModule))]);
      end;
      if FormModule = nil then
      begin
        CnMCPLogger.Log('ToolAddComponent: trying CurrentModule...');
        if CompareText(ExtractFileName(ModuleServices.CurrentModule.FileName), ExtractFileName(FormFile)) = 0 then
          FormModule := ModuleServices.CurrentModule;
        CnMCPLogger.Log('ToolAddComponent: CurrentModule match=%d', [NativeInt(Pointer(FormModule))]);
      end;
      if FormModule = nil then
      begin
        CnMCPLogger.Log('ToolAddComponent: not found, calling OpenModule...');
        FormModule := ModuleServices.OpenModule(FormFile);
        CnMCPLogger.Log('ToolAddComponent: OpenModule=%d', [NativeInt(Pointer(FormModule))]);
      end;
    end;

    if FormModule = nil then
      Exit(JsonError('Form module not found'));

    CnMCPLogger.Log('ToolAddComponent: FindFormEditor...');
    FormEditor := FindFormEditor(FormModule);
    CnMCPLogger.Log('ToolAddComponent: FormEditor=%d', [NativeInt(Pointer(FormEditor))]);
    if FormEditor = nil then
      Exit(JsonError('No form editor found in module'));

    // Log all editors to verify we have the right one
    CnMCPLogger.Log('ToolAddComponent: ModuleFileCount=%d', [FormModule.GetModuleFileCount]);
    for i := 0 to FormModule.GetModuleFileCount - 1 do
    begin
      if Supports(FormModule.GetModuleFileEditor(i), IOTAFormEditor, FormEditor) then
        CnMCPLogger.Log('ToolAddComponent: Editor[%d] supports IOTAFormEditor', [i]);
    end;
    RootComp := FormEditor.GetRootComponent;
    RootName := '';
    RootComp.GetPropValueByName('Name', RootName);
    CnMCPLogger.Log('ToolAddComponent: RootComponent=%d Name=%s', [NativeInt(Pointer(RootComp)), RootName]);

    // Activate VCL class group for CreateComponent to work
    // FMX projects don't need this
    if ModuleServices.GetActiveProject <> nil then
    begin
      if not SameText(ModuleServices.GetActiveProject.ProjectOptions.Values['FrameworkType'], 'FMX') then
      begin
        CnMCPLogger.Log('ToolAddComponent: ActivateClassGroup(TControl)...');
        ActivateClassGroup(TControl);
      end;
    end;

    CnMCPLogger.Log('ToolAddComponent: CreateComponent %s at (%d,%d) size (%d,%d)...', [ComponentClass, Left, Top, Width, Height]);
    NewComp := FormEditor.CreateComponent(FormEditor.GetRootComponent, ComponentClass, Left, Top, Width, Height);
    CnMCPLogger.Log('ToolAddComponent: NewComp=%d', [NativeInt(Pointer(NewComp))]);
    if NewComp = nil then
      Exit(JsonError('Failed to create component'));

    NameValue := '';
    NewComp.GetPropValueByName('Name', NameValue);
    CnMCPLogger.Log('ToolAddComponent: created component Name=%s', [NameValue]);
    Result := '{"success":true,"component":{"name":"' + NameValue + '","class":"' + ComponentClass + '"}}';
  except
    on E: Exception do
    begin
      CnMCPLogger.LogError('ToolAddComponent', E);
      Result := JsonError(E.Message);
    end;
  end;
  CnMCPLogger.Log('ToolAddComponent: END, Result=%s', [Result]);
end;

{ ToolSetProperty }

function ToolSetProperty(const ParamsJson: string): string;
var
  FormFile: string;
  ComponentName: string;
  PropName: string;
  Value: string;
  ModuleServices: IOTAModuleServices;
  FormModule: IOTAModule;
  FormEditor: IOTAFormEditor;
  Comp: IOTAComponent;
  PropType: TTypeKind;
  IntVal: Integer;
  DVal: Double;
  BVal: Boolean;
begin
  try
    FormFile := JsonGetString(ParamsJson, 'formFile');
    ComponentName := JsonGetString(ParamsJson, 'componentName');
    PropName := JsonGetString(ParamsJson, 'property');
    Value := JsonGetString(ParamsJson, 'value');

    if (ComponentName = '') or (PropName = '') then
      Exit(JsonError('componentName and property are required'));

    ModuleServices := BorlandIDEServices as IOTAModuleServices;

    if FormFile = '' then
      FormModule := ModuleServices.CurrentModule
    else
    begin
      FormModule := ModuleServices.FindFormModule(FormFile);
      if FormModule = nil then
        FormModule := ModuleServices.FindFormModule(ChangeFileExt(FormFile, '.dfm'));
      if FormModule = nil then
      begin
        if CompareText(ExtractFileName(ModuleServices.CurrentModule.FileName), ExtractFileName(FormFile)) = 0 then
          FormModule := ModuleServices.CurrentModule;
      end;
      if FormModule = nil then
      begin
        CnMCPLogger.Log('Form not found, trying to open: %s', [FormFile]);
        FormModule := ModuleServices.OpenModule(FormFile);
      end;
    end;

    if FormModule = nil then
      Exit(JsonError('Form module not found'));

    FormEditor := FindFormEditor(FormModule);
    if FormEditor = nil then
      Exit(JsonError('No form editor found in module'));

    Comp := FormEditor.FindComponent(ComponentName);
    if Comp = nil then
      Exit(JsonError('Component not found: ' + ComponentName));

    PropType := Comp.GetPropTypeByName(PropName);

    case PropType of
      tkString, tkLString, tkWString, tkUString:
        Comp.SetPropByName(PropName, Value);
      tkInteger, tkInt64:
        begin
          IntVal := StrToIntDef(Value, 0);
          Comp.SetPropByName(PropName, IntVal);
        end;
      tkFloat:
        begin
          // tkFloat is a floating point property. The old code treated it as an
          // integer, so "1.5" parsed to 0. Parse as Double instead.
          DVal := StrToFloatDef(Value, 0);
          Comp.SetPropByName(PropName, DVal);
        end;
      tkEnumeration:
        begin
          if SameText(Value, 'True') then
          begin
            BVal := True;
            Comp.SetPropByName(PropName, BVal);
          end
          else if SameText(Value, 'False') then
          begin
            BVal := False;
            Comp.SetPropByName(PropName, BVal);
          end
          else
            Comp.SetPropByName(PropName, Value);
        end;
    else
      Comp.SetPropByName(PropName, Value);
    end;

    Result := JsonSuccess;
  except
    on E: Exception do
    begin
      CnMCPLogger.LogError('ToolSetProperty', E);
      Result := JsonError(E.Message);
    end;
  end;
end;

{ ToolAddFile }

function ToolAddFile(const ParamsJson: string): string;
var
  FilePath: string;
  IsUnitOrForm: Boolean;
  ModuleServices: IOTAModuleServices;
  Project: IOTAProject;
  Project70: IOTAProject70;
begin
  try
    FilePath := JsonGetString(ParamsJson, 'filePath');
    IsUnitOrForm := JsonGetBool(ParamsJson, 'isUnitOrForm', True);

    if FilePath = '' then
      Exit(JsonError('filePath is required'));

    ModuleServices := BorlandIDEServices as IOTAModuleServices;
    Project := ModuleServices.GetActiveProject;
    if Project = nil then
      Exit(JsonError('No active project'));

    if Supports(Project, IOTAProject70, Project70) then
      Project70.AddFile(FilePath, IsUnitOrForm)
    else
      Exit(JsonError('Active project does not support IOTAProject70'));

    Result := JsonSuccess;
  except
    on E: Exception do
    begin
      CnMCPLogger.LogError('ToolAddFile', E);
      Result := JsonError(E.Message);
    end;
  end;
end;

{ ToolEditFile }

// IsProjectFile: returns True if FileName belongs to the active IDE project
// (i.e. it is one of the project's modules). Such files must be edited through
// the Open Tools API so the IDE refreshs its edit buffer; standalone files
// (not in the project) can be written directly to disk.
function IsProjectFile(const FileName: string): Boolean;
var
  ModuleServices: IOTAModuleServices;
  Project: IOTAProject;
  I: Integer;
  ModuleInfo: IOTAModuleInfo;
  Canonical: string;
begin
  Result := False;
  if FileName = '' then Exit;
  ModuleServices := BorlandIDEServices as IOTAModuleServices;
  Project := ModuleServices.GetActiveProject;
  if Project = nil then Exit;
  Canonical := LowerCase(ExpandFileName(FileName));
  for I := 0 to Project.GetModuleCount - 1 do
  begin
    ModuleInfo := Project.GetModule(I);
    if ModuleInfo = nil then Continue;
    if ModuleInfo.FileName <> '' then
      if LowerCase(ExpandFileName(ModuleInfo.FileName)) = Canonical then
      begin
        Result := True;
        Exit;
      end;
  end;
end;

function ToolEditFile(const ParamsJson: string): string;
var
  FilePath, Content: string;
  OldText: string;
  ModuleServices: IOTAModuleServices;
  Module: IOTAModule;
  SourceEditor: IOTASourceEditor;
  Writer: IOTAEditWriter;
  Size: Integer;
  Utf8Content: UTF8String;
  SL: TStringList;
  SaveToDisk: Boolean;
  Saved: Boolean;
begin
  try
    FilePath := JsonGetString(ParamsJson, 'filePath');
    Content := JsonGetString(ParamsJson, 'content');
    SaveToDisk := JsonGetBool(ParamsJson, 'save', True);
    if FilePath = '' then
      Exit(JsonError('filePath is required'));
    if Content = '' then
      Exit(JsonError('content is required'));

    // .dfm files are owned by the IDE form designer. Editing the text directly
    // (even through the OTA buffer) desyncs the designer: the IDE may strip the
    // component declarations from the .pas and the layout never refreshes. Reject
    // them and direct the caller to the component tools (add_component/set_property).
    if SameText(ExtractFileExt(FilePath), '.dfm') then
      Exit(JsonError('.dfm files cannot be edited with edit_file. Use add_component / set_property to modify the form (the form designer owns .dfm).'));

    if IsProjectFile(FilePath) then
    begin
      // The file belongs to the active IDE project. Edit it through the Open
      // Tools API edit buffer so the IDE stays in sync.
      ModuleServices := BorlandIDEServices as IOTAModuleServices;
      Module := ModuleServices.FindModule(FilePath);
      if Module = nil then
        Module := ModuleServices.OpenModule(FilePath);
      if Module = nil then
        Exit(JsonError('Could not open module: ' + FilePath));

      // FindModule/OpenModule return the module, but the source editor lives on
      // one of the module's file editors. Query it properly instead of
      // Supports(Module, IOTASourceEditor) which fails for form/pas modules.
      SourceEditor := CnOtaGetSourceEditorFromModule(Module, FilePath);
      if SourceEditor = nil then
        Exit(JsonError('Module is not a source editor: ' + FilePath));

      // Capture the old content so we can emit a git diff of the edit for the
      // chat panel.
      OldText := ReadSourceEditorText(SourceEditor);

      // Replace everything: move to offset 0, delete to the buffer end, insert
      // the new text. The buffer end is computed from the last line.
      Writer := SourceEditor.CreateUndoableWriter;
      try
        if (SourceEditor as IOTAEditBuffer).TopView <> nil then
          Size := (SourceEditor as IOTAEditBuffer).TopView.CharPosToPos(OTACharPos(255, SourceEditor.GetLinesInBuffer))
        else
          Size := MaxInt;
        Writer.CopyTo(0);
        Writer.DeleteTo(Size);
        // Delphi source files are UTF-8; IOTAEditWriter has a UTF8String overload.
        Utf8Content := UTF8String(Content);
        if Length(Utf8Content) > 0 then
          Writer.Insert(PAnsiChar(Utf8Content));
      finally
        Writer := nil;
      end;
      // Push the diff so the chat panel can display the file edit.
      MCPPushDiff(BuildUnifiedDiff(OldText, Content, ExtractFileName(FilePath)));

      // Optionally save the buffer to disk so tools that read the file from
      // disk (grep/read) see the change. The IDE buffer is always updated.
      // Module.Save(False, True) is the real module-level save that writes the
      // file to disk; EditPosition.Save alone leaves the buffer marked modified
      // and does not reliably flush to disk.
      Saved := False;
      if SaveToDisk then
      begin
        try
          Saved := Module.Save(False, True);
        except
          on E: Exception do
            CnMCPLogger.Log('ToolEditFile save failed: %s', [E.Message]);
        end;
      end;

      if SaveToDisk and not Saved then
        Result := '{"success":true,"message":"File updated in IDE buffer but SAVE FAILED (disk may be stale): ' +
          TJSONString.Create(ExtractFileName(FilePath)).ToString + '","saved":false}'
      else if SaveToDisk then
        Result := '{"success":true,"message":"File updated via IDE edit buffer and saved to disk: ' +
          TJSONString.Create(ExtractFileName(FilePath)).ToString + '","saved":true}'
      else
        Result := '{"success":true,"message":"File updated in IDE buffer (not saved to disk): ' +
          TJSONString.Create(ExtractFileName(FilePath)).ToString + '","saved":false}';
    end
    else
    begin
      // Not part of the active project: a standalone file. Write directly to
      // disk (no IDE buffer to keep in sync).
      ForceDirectories(ExtractFilePath(FilePath));
      SL := TStringList.Create;
      try
        SL.Text := Content;
        SL.SaveToFile(FilePath, TEncoding.UTF8);
      finally
        SL.Free;
      end;
      Result := '{"success":true,"message":"File written to disk (not in active project): ' +
        TJSONString.Create(ExtractFileName(FilePath)).ToString + '"}';
    end;
  except
    on E: Exception do
    begin
      CnMCPLogger.LogError('ToolEditFile', E);
      Result := JsonError(E.Message);
    end;
  end;
end;

function ReadSourceEditorText(Editor: IOTASourceEditor): string;
var
  Reader: IOTAEditReader;
  Buf: array[0..4095] of AnsiChar;
  Read: Longint;
  Pos: Longint;
  Text: AnsiString;
begin
  Result := '';
  if Editor = nil then Exit;
  Reader := Editor.CreateReader;
  Pos := 0;
  Text := '';
  repeat
    Read := Reader.GetText(Pos, @Buf, SizeOf(Buf));
    if Read <= 0 then Break;
    Buf[Read] := #0;
    Text := Text + PAnsiChar(@Buf);
    Inc(Pos, Read);
  until Read < SizeOf(Buf);
  // The IDE edit buffer is UTF-8; decode to a Unicode string.
  Result := UTF8ToString(Text);
end;

function ToolReadFileInIde(const ParamsJson: string): string;
var
  FilePath: string;
  ModuleServices: IOTAModuleServices;
  Module: IOTAModule;
  SourceEditor: IOTASourceEditor;
  Text: string;
  Escaped: string;
  I: Integer;
begin
  // Read the current content of a file from the IDE edit buffer. Unlike reading
  // the file from disk, this reflects unsaved edits, which is important after
  // edit_file has modified the buffer (possibly without saving).
  try
    FilePath := JsonGetString(ParamsJson, 'filePath');
    if FilePath = '' then
      Exit(JsonError('filePath is required'));

    // .dfm files are not source editors; reading them is not supported. Tell the
    // caller to use get_form_image to inspect the current form layout instead.
    if SameText(ExtractFileExt(FilePath), '.dfm') then
      Exit(JsonError('.dfm files cannot be read with read_file_in_ide. Use get_form_image to see the current form layout.'));

    ModuleServices := BorlandIDEServices as IOTAModuleServices;
    Module := ModuleServices.FindModule(FilePath);
    if Module = nil then
      Module := ModuleServices.OpenModule(FilePath);
    if Module = nil then
      Exit(JsonError('Could not open module: ' + FilePath));

    SourceEditor := CnOtaGetSourceEditorFromModule(Module, FilePath);
    if SourceEditor = nil then
      Exit(JsonError('Module is not a source editor: ' + FilePath));

    Text := ReadSourceEditorText(SourceEditor);

    // Build a JSON string for the content.
    Escaped := '';
    for I := 1 to Length(Text) do
      case Text[I] of
        '\': Escaped := Escaped + '\\';
        '"': Escaped := Escaped + '\"';
        #13: Escaped := Escaped + '\r';
        #10: Escaped := Escaped + '\n';
        #9:  Escaped := Escaped + '\t';
      else
        Escaped := Escaped + Text[I];
      end;

    Result := '{"success":true,"content":"' + Escaped + '","source":"IDE edit buffer"}';
  except
    on E: Exception do
    begin
      CnMCPLogger.LogError('ToolReadFileInIde', E);
      Result := JsonError(E.Message);
    end;
  end;
end;

function ToolIsProjectFile(const ParamsJson: string): string;
var
  FilePath: string;
  Res: Boolean;
begin
  try
    FilePath := JsonGetString(ParamsJson, 'filePath');
    if FilePath = '' then
      Exit(JsonError('filePath is required'));
    Res := IsProjectFile(FilePath);
    if Res then
      Result := '{"success":true,"isProjectFile":true,"message":"File is part of the active IDE project; use edit_file to edit it through the IDE."}'
    else
      Result := '{"success":false,"isProjectFile":false,"message":"File is NOT part of the active IDE project; editing it on disk is fine."}';
  except
    on E: Exception do
    begin
      CnMCPLogger.LogError('ToolIsProjectFile', E);
      Result := JsonError(E.Message);
    end;
  end;
end;

{ ToolCreateForm }

function ToolCreateForm(const ParamsJson: string): string;
var
  FormName: string;
  Ancestor: string;
  ModuleServices: IOTAModuleServices;
  Project: IOTAProject;
  Creator: IOTAModuleCreator;
  FormModule: IOTAModule;
  ActualFormName: string;
  Obj: TJSONObject;
begin
  try
    FormName := JsonGetString(ParamsJson, 'formName');
    Ancestor := JsonGetString(ParamsJson, 'ancestor');
    // Validate the ancestor class actually exists. Models sometimes invent a
    // class name (e.g. "TTForm"), and creating a form with an unknown ancestor
    // makes the IDE raise "Ancestor for 'X' not found". Fall back to TForm.
    if Ancestor <> '' then
    begin
      if (Pos('T', Ancestor) = 1) and (GetClass(Ancestor) = nil) then
      begin
        CnMCPLogger.Log('Ancestor class %s not found, falling back to TForm', [Ancestor]);
        Ancestor := 'TForm';
      end;
    end;
    if Ancestor = '' then
      Ancestor := 'TForm';

    ModuleServices := BorlandIDEServices as IOTAModuleServices;
    Project := ModuleServices.GetActiveProject;
    if Project = nil then
      Exit(JsonError('No active project'));

    Creator := TFormCreator.Create(FormName, Ancestor, Project);
    FormModule := ModuleServices.CreateModule(Creator);
    if FormModule = nil then
      Exit(JsonError('Failed to create form module'));

    if FormName = '' then
      ActualFormName := Creator.GetFormName
    else
      ActualFormName := FormName;

    Obj := TJSONObject.Create;
    try
      Obj.AddPair(TJSONPair.Create(TJSONString.Create('success'), TJSONTrue.Create));
      Obj.AddPair(TJSONPair.Create(TJSONString.Create('formName'), TJSONString.Create(ActualFormName)));
      Obj.AddPair(TJSONPair.Create(TJSONString.Create('unitName'), TJSONString.Create(ExtractFileName(FormModule.FileName))));
      Result := Obj.ToString;
    finally
      Obj.Free;
    end;
  except
    on E: Exception do
    begin
      CnMCPLogger.LogError('ToolCreateForm', E);
      Result := JsonError(E.Message);
    end;
  end;
end;

{ ToolCompile }

function RunCommandCaptureOutput(const CmdLine: string; out Output: string): Integer;
var
  StartupInfo: TStartupInfo;
  ProcessInfo: TProcessInformation;
  StdOutRead, StdOutWrite: THandle;
  Security: TSecurityAttributes;
  Buffer: array[0..4095] of AnsiChar;
  BytesRead: DWORD;
  Total: string;
begin
  // Runs CmdLine (cmd.exe /c) and captures stdout. Used to run msbuild and
  // read compiler error/warning/hint messages which the Open Tools API does
  // not expose (IOTAMessageServices is write-only).
  Result := -1;
  Output := '';
  Total := '';
  Security.nLength := SizeOf(TSecurityAttributes);
  Security.lpSecurityDescriptor := nil;
  Security.bInheritHandle := True;
  if not CreatePipe(StdOutRead, StdOutWrite, @Security, 0) then Exit;
  try
    FillChar(StartupInfo, SizeOf(StartupInfo), 0);
    StartupInfo.cb := SizeOf(StartupInfo);
    StartupInfo.dwFlags := STARTF_USESTDHANDLES or STARTF_USESHOWWINDOW;
    StartupInfo.hStdOutput := StdOutWrite;
    StartupInfo.hStdError := StdOutWrite;
    StartupInfo.wShowWindow := SW_HIDE;
    if CreateProcess(nil, PChar(CmdLine), nil, nil, True,
      CREATE_NO_WINDOW, nil, nil, StartupInfo, ProcessInfo) then
    begin
      CloseHandle(StdOutWrite);
      StdOutWrite := 0;
      try
        while ReadFile(StdOutRead, Buffer, SizeOf(Buffer), BytesRead, nil) do
        begin
          Buffer[BytesRead] := #0;
          Total := Total + string(PAnsiChar(@Buffer));
        end;
        WaitForSingleObject(ProcessInfo.hProcess, INFINITE);
        GetExitCodeProcess(ProcessInfo.hProcess, Cardinal(Result));
      finally
        CloseHandle(ProcessInfo.hThread);
        CloseHandle(ProcessInfo.hProcess);
      end;
    end
    else
      CloseHandle(StdOutWrite);
  finally
    if StdOutWrite <> 0 then CloseHandle(StdOutWrite);
    CloseHandle(StdOutRead);
  end;
  Output := Total;
end;

function ToolCompile(const ParamsJson: string): string;
var
  Mode: string;
  ModuleServices: IOTAModuleServices;
  Project: IOTAProject;
  DprojFile: string;
  MsBuildPath: string;
  BdsDir: string;
  CmdLine: string;
  Output: string;
  ExitCode: Integer;
  Lines: TStringList;
  I: Integer;
  Obj, MsgObj: TJSONObject;
  MsgArr: TJSONArray;
  Line, Kind, FName, LineNo, Text: string;
  P1, P2: Integer;
  Success: Boolean;
begin
  try
    Mode := JsonGetString(ParamsJson, 'mode');
    if Mode = '' then
      Mode := 'Build';

    ModuleServices := BorlandIDEServices as IOTAModuleServices;
    Project := ModuleServices.GetActiveProject;
    if Project = nil then
      Exit(JsonError('No active project'));

    // The Open Tools API does not expose compile messages, so compile the
    // project with msbuild and parse its stdout for Error/Warning/Hint lines.
    DprojFile := Project.FileName;
    // ParamStr(0) in an IDE plugin is bds.exe; its directory is ...\37.0\bin.
    // BDS must point at ...\37.0 (one level above bin) for $(BDS) in the .dproj
    // import of CodeGear.Delphi.Targets to resolve.
    BdsDir := ExtractFilePath(ParamStr(0));
    if SameText(ExtractFileName(ExcludeTrailingPathDelimiter(BdsDir)), 'bin') then
      BdsDir := ExcludeTrailingPathDelimiter(ExtractFilePath(ExcludeTrailingPathDelimiter(BdsDir)))
    else
      BdsDir := ExcludeTrailingPathDelimiter(BdsDir);
    MsBuildPath := 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe';
    CmdLine := Format('cmd.exe /c set "BDS=%s"&& set "PATH=%s\bin;%s\bin64;%%PATH%%"&& "%s" "%s" /t:Build /p:Config=Debug /p:Platform=Win32 /v:minimal /nologo',
      [BdsDir, BdsDir, BdsDir, MsBuildPath, DprojFile]);
    CnMCPLogger.Log('ToolCompile cmd: %s', [Copy(CmdLine, 1, 300)]);
    ExitCode := RunCommandCaptureOutput(CmdLine, Output);
    CnMCPLogger.Log('ToolCompile exit=%d, output len=%d', [ExitCode, Length(Output)]);
    Success := ExitCode = 0;

    // Parse output lines: "<file>(<line>) Error: Exxxx message"
    Lines := TStringList.Create;
    try
      Lines.Text := Output;
      MsgArr := TJSONArray.Create;
      for I := 0 to Lines.Count - 1 do
      begin
        Line := Trim(Lines[I]);
        if Line = '' then Continue;
        Kind := '';
        // msbuild: "file(24): error E2029: msg [dproj]"  (lowercase, colon)
        // dcc32:   "file(7) Error: E2003 msg"             (capital, no colon)
        P2 := 0;
        if Pos('): error ', Line) > 0 then begin Kind := 'error'; P2 := Pos('): error ', Line) + 3; end
        else if Pos('): warning ', Line) > 0 then begin Kind := 'warning'; P2 := Pos('): warning ', Line) + 3; end
        else if Pos('): hint ', Line) > 0 then begin Kind := 'hint'; P2 := Pos('): hint ', Line) + 3; end
        else if Pos(' Error:', Line) > 0 then begin Kind := 'error'; P2 := Pos(' Error:', Line) + 1; end
        else if Pos(' Warning:', Line) > 0 then begin Kind := 'warning'; P2 := Pos(' Warning:', Line) + 1; end
        else if Pos(' Hint:', Line) > 0 then begin Kind := 'hint'; P2 := Pos(' Hint:', Line) + 1; end;
        if Kind = '' then Continue;
        // Extract file and line: "path\file.pas(12)"
        P1 := Pos('(', Line);
        FName := '';
        LineNo := '';
        if (P1 > 0) then
        begin
          FName := Copy(Line, 1, P1 - 1);
          P2 := P1;
          P2 := Pos(')', Line);
          if P2 > P1 then
            LineNo := Copy(Line, P1 + 1, P2 - P1 - 1);
        end;
        // Extract message text after the kind marker.
        P1 := 0;
        if Pos(' error ', Line) > 0 then P1 := Pos(' error ', Line) + 7
        else if Pos(' Error: ', Line) > 0 then P1 := Pos(' Error: ', Line) + 8
        else if Pos(' warning ', Line) > 0 then P1 := Pos(' warning ', Line) + 9
        else if Pos(' Warning: ', Line) > 0 then P1 := Pos(' Warning: ', Line) + 10
        else if Pos(' hint ', Line) > 0 then P1 := Pos(' hint ', Line) + 6
        else if Pos(' Hint: ', Line) > 0 then P1 := Pos(' Hint: ', Line) + 7;
        if P1 > 0 then
        begin
          P2 := Pos(' [', Line);
          if P2 = 0 then P2 := Length(Line) + 1;
          Text := Trim(Copy(Line, P1, P2 - P1));
        end
        else
          Text := Line;
        MsgObj := TJSONObject.Create;
        MsgObj.AddPair('kind', Kind);
        MsgObj.AddPair('file', FName);
        MsgObj.AddPair('line', LineNo);
        MsgObj.AddPair('text', Text);
        MsgArr.AddElement(MsgObj);
      end;

      Obj := TJSONObject.Create;
      try
        if Success then
          Obj.AddPair('success', TJSONTrue.Create)
        else
          Obj.AddPair('success', TJSONFalse.Create);
        if Success then
          Obj.AddPair('compileResult', 'crOTASucceeded')
        else
          Obj.AddPair('compileResult', 'crOTAFailed');
        Obj.AddPair('messages', MsgArr);
        if Length(Output) > 0 then
        begin
          if Success then
            Obj.AddPair('summary', 'Compile succeeded')
          else
            Obj.AddPair('summary', Format('%d error(s), %d warning(s)', [MsgArr.Count, 0]));
        end;
        Result := Obj.ToString;
      finally
        Obj.Free;
      end;
    finally
      Lines.Free;
    end;
  except
    on E: Exception do
    begin
      CnMCPLogger.LogError('ToolCompile', E);
      Result := JsonError(E.Message);
    end;
  end;
end;

{ ToolGetFormImage }

function ToolGetFormImage(const ParamsJson: string): string;
var
  FormFile, RootName, Base64: string;
  ModuleServices: IOTAModuleServices;
  FormModule: IOTAModule;
  FormEditor: IOTAFormEditor;
  RootComp: IOTAComponent;
  RootObj: TComponent;
  FormObj: TCustomForm;
  FormHWND: HWND;
  DC: HDC;
  bmp: TBitmap;
  png: TPNGImage;
  pngStream: TMemoryStream;
  Bytes: TBytes;
  Rect: TRect;
begin
  try
    FormFile := JsonGetString(ParamsJson, 'formFile');
    if FormFile = '' then
      Exit(JsonError('formFile is required'));

    ModuleServices := BorlandIDEServices as IOTAModuleServices;

    FormModule := ModuleServices.FindFormModule(FormFile);
    if FormModule = nil then
      FormModule := ModuleServices.FindFormModule(ChangeFileExt(FormFile, '.dfm'));
    if FormModule = nil then
    begin
      if CompareText(ExtractFileName(ModuleServices.CurrentModule.FileName), ExtractFileName(FormFile)) = 0 then
        FormModule := ModuleServices.CurrentModule;
    end;
    if FormModule = nil then
      FormModule := ModuleServices.OpenModule(FormFile);
    if FormModule = nil then
      Exit(JsonError('Form module not found'));

    FormEditor := FindFormEditor(FormModule);
    if FormEditor = nil then
      Exit(JsonError('No form editor found'));

    RootComp := FormEditor.GetRootComponent;
    RootName := '';
    RootComp.GetPropValueByName('Name', RootName);

    bmp := nil;
    // Prefer rendering the design-time root component: CnOtaGetRootComponentFromEditor
    // returns the real TCustomForm instance living in the designer, and GetFormImage
    // paints it into a TBitmap. The old FindWindow-by-name approach cannot work at
    // design time - a form being edited has no top-level window titled with its name.
    RootObj := CnOtaGetRootComponentFromEditor(FormEditor);
    if (RootObj <> nil) and (RootObj is TCustomForm) then
    begin
      FormObj := TCustomForm(RootObj);
      bmp := FormObj.GetFormImage;
    end;

    // Fallback: if the root component is unavailable (form not open in the designer),
    // capture the running form window, if it exists (e.g. while debugging).
    if bmp = nil then
    begin
      FormHWND := FindWindow(nil, PChar(RootName));
      if FormHWND = 0 then
        Exit(JsonError('Cannot find form: ' + RootName));

      GetWindowRect(FormHWND, Rect);
      DC := GetWindowDC(FormHWND);
      try
        bmp := TBitmap.Create;
        bmp.Width := Rect.Width;
        bmp.Height := Rect.Height;
        BitBlt(bmp.Canvas.Handle, 0, 0, bmp.Width, bmp.Height, DC, 0, 0, SRCCOPY);
      finally
        ReleaseDC(FormHWND, DC);
      end;
    end;

    // TBitmap.SaveToStream writes BMP bytes, but the MCP response claims
    // image/png. Encode a real PNG with TPNGImage so the AI/client can decode it.
    try
      png := TPNGImage.Create;
      try
        png.Assign(bmp);
        pngStream := TMemoryStream.Create;
        try
          png.SaveToStream(pngStream);
          SetLength(Bytes, pngStream.Size);
          pngStream.Position := 0;
          pngStream.Read(Bytes[0], pngStream.Size);
          Base64 := TNetEncoding.Base64.EncodeBytesToString(Bytes);
          Result := '{"success":true,"content":[{"type":"image","data":"' + Base64 + '","mimeType":"image/png"}]}';
        finally
          pngStream.Free;
        end;
      finally
        png.Free;
      end;
    finally
      bmp.Free;
    end;
  except
    on E: Exception do
    begin
      CnMCPLogger.LogError('ToolGetFormImage', E);
      Result := JsonError(E.Message);
    end;
  end;
end;

{$ENDIF CNWIZARDS_CNDELPHICODEWIZARD}

end.
