# Delphi Code Expert - Design Specification

## Overview

Add a new dockable Delphi expert called "Delphi Code" to CNWizards. It is a comprehensive development assistant panel with AI-powered code generation, code editing, and component placement capabilities.

## Architecture

### Class Hierarchy

```
TCnBaseWizard
  -> TCnIconWizard
    -> TCnActionWizard
      -> TCnSubMenuWizard
        -> TCnDelphiCodeWizard (expert class)
      -> TCnMenuWizard
        -> TCnBookmarkWizard (reference)
```

```
TDockableForm
  -> TCnIdeDockForm
    -> TCnDelphiCodeForm (dockable main panel)
```

### File Structure

```
Source/DelphiCode/
├── CnDelphiCodeWizard.pas          # Expert class
├── CnDelphiCodeFrm.pas             # Dockable main form
├── CnDelphiCodeFrm.dfm             # Main form DFM
├── CnDelphiCodeAI.pas              # AI service encapsulation
└── CnDelphiCodeAction.pas          # Code generation & IDE operation service
```

### Naming Conventions

| Item | Value |
|------|-------|
| Conditional define | `CNWIZARDS_CNDELPHICODEWIZARD` |
| Expert class | `TCnDelphiCodeWizard` |
| Dockable form class | `TCnDelphiCodeForm` |
| AI service class | `TCnDelphiCodeAI` |
| Action service class | `TCnDelphiCodeAction` |
| Resource string prefix | `SCnDelphiCode...` |
| IDForm name | `CnDelphiCodeForm` |

## TCnDelphiCodeWizard

### Base Class

`TCnSubMenuWizard` — supports sub-menu items under the CnPack menu.

### Sub-Actions

| ID | Caption | Purpose |
|----|---------|---------|
| `FIdShowPanel` | "Show Delphi Code Panel" | Show/hide the dockable panel |
| `FIdNewChat` | "New Chat" | Start a new AI conversation |
| `FIdConfig` | "Options..." | Open configuration dialog |

### Lifecycle

```pascal
constructor Create;
  // Register dockable form with IdeDockManager
  IdeDockManager.RegisterDockableForm(TCnDelphiCodeForm, CnDelphiCodeForm, csDelphiCodeForm);

destructor Destroy;
  // Unregister dockable form
  IdeDockManager.UnRegisterDockableForm(CnDelphiCodeForm, csDelphiCodeForm);
  FreeAndNil(CnDelphiCodeForm);

procedure SetActive(Value: Boolean);
  // Handle activation/deactivation, register/unregister dockable form
```

### Methods

| Method | Description |
|--------|-------------|
| `GetCaption` | Returns "Delphi Code" |
| `GetWizardInfo` | Returns name, author, email, comment |
| `AcquireSubActions` | Registers sub-menu items |
| `SubActionExecute` | Handles sub-menu item clicks |
| `Config` | Opens options dialog |
| `LoadSettings` | Loads AI service configuration |
| `SaveSettings` | Saves AI service configuration |

## TCnDelphiCodeForm

### Base Class

`TCnIdeDockForm` — base dockable form from CnWizIdeDock.pas.

### Page Layout (PageControl)

#### Page 1: Chat (tsChat)
- Chat message list (using TCnChatBox or similar)
  - User sends requests (AI code generation, code explanation, etc.)
  - AI returns code with syntax-highlighted code blocks
- Input area + Send button at bottom
- Toolbar: Clear chat, Copy, Settings

#### Page 2: Code Generator (tsCodeGen)
- Pascal code preview (TMemo with syntax highlighting)
- Action buttons:
  - "Insert into Editor" — insert code at current editor cursor
  - "Add to Form" — parse component creation code and add via OpenTools API
  - "Copy to Clipboard"

#### Page 3: Extension (tsExtension)
- Reserved for future features, initially blank

### AI Status
- AI service selector (TComboBox) — choose which AI provider to use
- Status indicator — shows connection/response status

## TCnDelphiCodeAI

### Independent AI Integration
- Does NOT depend on `CnAIEngineManager` from AICoder
- Provides its own configurable AI service abstraction

### Interface

```pascal
TCnDelphiCodeAI = class
private
  FBaseURL: string;
  FApiKey: string;
  FModelName: string;
  FTimeout: Integer;
public
  constructor Create;
  destructor Destroy; override;

  // Asynchronous AI request with callback
  procedure AskForCode(const Prompt: string;
    Callback: TAIResponseCallback); overload;
  procedure AskForComponent(const Description: string;
    Callback: TAIResponseCallback); overload;

  // Configuration
  procedure LoadSettings(Ini: TCustomIniFile);
  procedure SaveSettings(Ini: TCustomIniFile);

  property BaseURL: string read FBaseURL write FBaseURL;
  property ApiKey: string read FApiKey write FApiKey;
  property ModelName: string read FModelName write FModelName;
end;
```

Callbacks follow the pattern used in AICoder:
```pascal
type
  TAIResponseCallback = procedure(StreamMode, Partly, Success, IsStreamEnd: Boolean;
    SendId: Integer; const Answer: string; ErrorCode: Cardinal; Tag: TObject) of object;
```

## TCnDelphiCodeAction

### Code & Component Operations

```pascal
TCnDelphiCodeAction = class
public
  class procedure InsertCodeIntoEditor(const Code: string);
    // Insert generated code at current editor cursor position via OTA

  class procedure AddComponentToForm(const ComponentCode: string);
    // Parse component creation code and add to active form designer via OTA

  class function FormatPascalCode(const Code: string): string;
    // Basic code formatting/indentation

  class function ExtractComponentDeclarations(const Code: string): TStrings;
    // Extract component variable declarations from generated code
end;
```

## Integration Points

### CnWizards.inc

```pascal
// Wizard: CnDelphiCodeWizard
{$DEFINE CNWIZARDS_CNDELPHICODEWIZARD}
```

### CnWizConsts.pas

Add resource strings:
```pascal
SCnDelphiCodeWizardName: string = 'Delphi Code Wizard';
SCnDelphiCodeWizardComment: string = 'AI-powered Delphi Code Assistant';
SCnDelphiCodeWizardMenuCaption: string = 'Delphi Code';
SCnDelphiCodeWizardMenuHint: string = 'Delphi Code Wizard';
SCnDelphiCodeWizardShowPanelCaption: string = 'Show Delphi Code &Panel';
SCnDelphiCodeWizardShowPanelHint: string = 'Show or Hide Delphi Code Panel';
SCnDelphiCodeWizardNewChatCaption: string = '&New Chat...';
SCnDelphiCodeWizardNewChatHint: string = 'Start a New AI Chat';
SCnDelphiCodeWizardConfigCaption: string = '&Options...';
SCnDelphiCodeWizardConfigHint: string = 'Options of Delphi Code';
```

### CnWizards_D*.dpr

All `.dpr` files need the following added to their `uses` clause:
```pascal
CnDelphiCodeWizard in 'DelphiCode\CnDelphiCodeWizard.pas' {CnDelphiCodeConfigForm},
CnDelphiCodeFrm in 'DelphiCode\CnDelphiCodeFrm.pas' {CnDelphiCodeForm},
CnDelphiCodeAI in 'DelphiCode\CnDelphiCodeAI.pas',
CnDelphiCodeAction in 'DelphiCode\CnDelphiCodeAction.pas',
```

## Open Items

- Specific AI provider/protocol to use (REST API, custom protocol, etc.) — TBD during implementation
- The TCnChatBox control from AICoder may need to be referenced or a simpler message list used
- Form designer component injection requires detailed OTA calls to be researched
