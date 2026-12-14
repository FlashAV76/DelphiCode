# DelphiCode

[中文说明](README_zh.md)

DelphiCode is an open-source AI development assistant that runs **inside the
Delphi / C++Builder IDE**. It connects the IDE to the agent harness you already
use — **OpenCode, Claude Code, or Codex** — so the agent can read, edit and build
your project with the IDE's own state instead of stale files on disk.

Each agent harness manages its own account and credentials.

> DelphiCode is developed and sponsored by
> **[FlashAV Soft](https://www.flashavconverter.com)**.

---

## Features

- **In-IDE chat panel** — streaming responses, cancel at any time, collapsible
  thinking blocks, and syntax-highlighted before/after diffs for every edit.
- **Project-aware context** — type `@` to reference any file in the active
  project; paste screenshots (several at once, with previews) as visual input.
- **Persistent history** — conversations survive closing and reopening the panel.
- **Real IDE operations via MCP** — the agent can read unsaved editor buffers,
  edit files through the IDE (keeping undo history in sync), add components and
  set properties in the form designer, create forms, compile the project and
  read back compiler errors, and capture the designer as an image.
- **Bring your own agent** — no proprietary cloud or token lock-in; switch
  between three backends at any time.
- **Per-user installation** — no administrator rights required, easy uninstall.

## Supported environments

| Item | Support |
| --- | --- |
| IDEs | Delphi / C++Builder 10 Seattle → RAD Studio 13 Florence (BDS 17.0 – 37.0) |
| IDE bitness | 32-bit and 64-bit (dedicated DLL for 12/13 x64) |
| Agent harnesses | OpenCode, Claude Code, Codex |

---

## Installation

### Using an installer build

Run the Inno Setup installer (`DelphiCodeSetup_<version>.exe`, produced by
`Tool\CnWizSetup\DelphiCode.iss`). It installs per user into
`{autopf}\DelphiCode` (no admin rights), registers the
wizard DLL under `HKCU\Software\Embarcadero\BDS\<version>\Experts`, and installs
the WebView2 runtime for both x86 and x64 if it is missing. Close the IDE before
running the installer.

> Installer builds shipped as binaries may predate this source checkout. Build
> from source if you need the exact open-source version.

### Manual registration of a built DLL

Copy `Bin\DelphiCode_D130F.dll` (and `WebView2Loader.dll`, `Data\`, `Lang\`,
`Icons\` and `Tool\DelphiMCPProxy\`) into your IDE's wizard directory, then add
a string value under:

```
HKCU\Software\Embarcadero\BDS\37.0\Experts
```

named `DelphiCode_D130F`, with the full path to the DLL as its data. For the
64-bit IDE use `Software\Embarcadero\BDS\37.0\Experts x64` and
`DelphiCode_D130F64.dll`.

---

## Building from source

### Prerequisites

1. **Delphi / RAD Studio 13 Florence (BDS 37.0)** — the MSBuild example below uses
   `C:\Program Files (x86)\Embarcadero\Studio\37.0`. For other IDE versions,
   use the matching `Source\DelphiCode_D<version>.dproj`.
2. **WebView4Delphi submodule** — the chat panel embeds a WebView2 control via
   [WebView4Delphi](https://github.com/salvadordf/WebView4Delphi), which is
   vendored as a Git submodule at `Source\ThirdParty\WebView4Delphi` (the
   `.dproj` search path is `ThirdParty\WebView4Delphi\source`). Clone with
   submodules, or fetch them after a plain clone:
   ```bat
   git clone --recurse-submodules <this repo>
   :: ...or, in an existing checkout:
   git submodule update --init --recursive
   ```
   The submodule is pinned to a known-good commit; bump it with
   `git -C Source\ThirdParty\WebView4Delphi fetch && git -C Source\ThirdParty\WebView4Delphi checkout <tag/commit>`
   and commit the resulting gitlink.
3. **cnvcl submodule** — the shared runtime and VCL helper units come from the
   [cnvcl](https://github.com/cnpack/cnvcl) library, vendored as a Git submodule
   at `Source\ThirdParty\cnvcl` (the `.dproj` search path is
   `ThirdParty\cnvcl\Source\...`). Both submodules come with
   `git submodule update --init --recursive`.
4. **Microsoft WebView2 Runtime** (Evergreen, x86 and x64) — needed by the chat
   panel at runtime.
5. **Node.js** on `PATH` — the MCP stdio-to-HTTP proxy launches
   `node delphi-mcp-proxy.js`.
6. **Close `bds.exe`** before building, otherwise the wizard DLL is locked by
   the IDE.

The `.dproj` files import `$(BDS)\Bin\CodeGear.Delphi.Targets`, so the `BDS`
environment variable must point at the Delphi installation root for
command-line builds.

### Build (32-bit, RAD Studio 13)

`cmd.exe`:

```bat
set BDS=C:\Program Files (x86)\Embarcadero\Studio\37.0
C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe Source\DelphiCode_D130F.dproj /t:Build /p:Config=Release /p:Platform=Win32
```

PowerShell:

```powershell
$env:BDS = 'C:\Program Files (x86)\Embarcadero\Studio\37.0'
& 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe' Source\DelphiCode_D130F.dproj /t:Build /p:Config=Release /p:Platform=Win32
```

Output: `Bin\DelphiCode_D130F.dll`.

### Build (64-bit IDE, RAD Studio 13)

```bat
set BDS=C:\Program Files (x86)\Embarcadero\Studio\37.0
C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe Source\DelphiCode_D130F64.dproj /t:Build /p:Config=Release /p:Platform=Win64
```

Output: `Bin\DelphiCode_D130F64.dll`.

Other project files in `Source\` cover Delphi 10 Seattle through 12 Athens
(`DelphiCode_D10S`, `_D101B`, `_D102T`, `_D103R`, `_D104S`, `_D110A`, `_D120A`,
plus sub-version and x64 variants). Each DLL must be compiled with the matching
IDE version because it links that IDE's design-time packages.

---

## Connecting the three coding agents

DelphiCode does not embed API keys. Install and sign in to the agent CLI you
want to use; the wizard detects the executable automatically and manages the
MCP connection for you.

### Step 1 — Install an agent CLI

Install the CLI of your choice following its official instructions and make
sure it is signed in / configured with your provider account. DelphiCode looks
for the executable on `PATH` and in these common locations:

| Agent | Executable / detection paths |
| --- | --- |
| OpenCode | `opencode.cmd` / `opencode` on `PATH`; `%LOCALAPPDATA%\Programs\opencode\opencode.cmd`; `%APPDATA%\npm\opencode.cmd` |
| Claude Code | `claude` on `PATH`; WinGet package install; `%APPDATA%\npm\claude.exe` |
| Codex | `codex` on `PATH`; `%USERPROFILE%\.codex\codex.exe`; `%LOCALAPPDATA%\OpenAI\Codex\bin\codex.exe`; `%APPDATA%\npm\codex.exe` |

If the agent is not detected, the Options dialog shows `not found` and the
Register / Send actions are disabled — add its directory to `PATH` and restart
the IDE.

### Step 2 — Select the backend

Open the Delphi Code submenu in the IDE and choose **Options...**, then select
the backend in the `CLI:` combo box (also available on the chat panel toolbar):

- `OpenCode`
- `Claude Code`
- `Codex`

The `Model:` combo is populated from the harness's own model catalog. You can
filter it by typing; the chosen model is remembered per backend in
`%LOCALAPPDATA%\DelphiCode\cli-config.json`.

### Step 3 — Register the MCP server

Click **Register MCP** on the chat toolbar, or **Register MCP Server** in the
Options dialog. DelphiCode locates `Tool\DelphiMCPProxy\delphi-mcp-proxy.cmd`
relative to the installed DLL and registers it with the selected agent:

| Agent | What registration does | Config file checked afterwards |
| --- | --- | --- |
| OpenCode | Merges an `mcp.delphi-code` entry (local stdio command, 15 s timeout) into the JSONC config | `%USERPROFILE%\.config\opencode\opencode.jsonc` |
| Claude Code | Runs `claude mcp remove delphi-code` then `claude mcp add --scope user delphi-code -- cmd /c "<proxy>"` | `%USERPROFILE%\.claude.json` |
| Codex | Runs `codex mcp add delphi-code -- cmd /c "<proxy>"` | `%USERPROFILE%\.codex\config.toml` |

The chat panel reminds you with a **MCP Server Not Registered** dialog if the
registration is missing. If the agent still does not see the tools after
registration, restart the IDE and the agent session.

### How the connection works

- The wizard generates a GUID token at startup and writes it to
  `%LOCALAPPDATA%\DelphiCode\mcp-token.txt`.
- It hosts a loopback-only HTTP MCP endpoint at `127.0.0.1:53000`, accepting
  requests with the `X-MCP-Token` header.
- `delphi-mcp-proxy.cmd/.js` is a stdio ↔ HTTP bridge: the agent spawns it as a
  stdio MCP server; it forwards JSON-RPC lines to the local endpoint and
  returns responses. **Node.js must be on `PATH`.**
- Tool names exposed to the agent are `mcp__delphi-code__<tool>` for Claude /
  Codex and `delphi-code_<tool>` for OpenCode.

### Agent-specific notes

- **OpenCode** — the wizard starts `opencode serve` as a long-lived process on
  a free port (53001+) and reloads its model catalog from `/config/providers`.
- **Claude Code** — each turn runs a fresh `claude --print --input-format
  stream-json --output-format stream-json` process with
  `--permission-mode bypassPermissions` (required so MCP tool calls are not
  blocked), and resumes the session with `--resume <id>`. Models come from
  `ANTHROPIC_DEFAULT_OPUS_MODEL` / `SONNET` / `HAIKU` in
  `~/.claude/settings.json`.
- **Codex** — the wizard starts `codex app-server --listen ws://127.0.0.1:<port>`
  and speaks JSON-RPC over WebSocket. Models come from `model_catalog_json` in
  `~/.codex/config.toml` (or `~/.codex/models_cache.json`). The wizard adds
  `default_mode_request_user_input = true` under `[features]` so questions can
  be answered from the IDE.

### MCP tools available to the agent

`add_component`, `set_property`, `add_file`, `edit_file`, `read_file_in_ide`,
`is_project_file`, `create_form`, `compile`, `get_form_image`.

The agent is instructed to use these tools for project files instead of direct
disk edits, so unsaved IDE state and undo history stay consistent.

---

## Data locations

| Path | Contents |
| --- | --- |
| `%LOCALAPPDATA%\DelphiCode\cli-config.json` | Selected backend and per-backend model choices |
| `%LOCALAPPDATA%\DelphiCode\chat_history.txt` | Chat history (JSONL) |
| `%LOCALAPPDATA%\DelphiCode\mcp-token.txt` | Local MCP access token (regenerated each IDE session) |

## Repository layout

```
Source\DelphiCode\        Wizard, chat panel, CLI backends, MCP server and tools
Source\Framework\         IDE wizard framework and shared constants
Source\DelphiCode_D*.dpr  Per-IDE-version project sources
Tool\DelphiMCPProxy\      stdio ↔ HTTP MCP bridge used by all three agents
Tool\CnWizSetup\          Inno Setup installer script
Bin\                      Build outputs, HTML chat UI, language files, icons
docs\                     Product overview and design documents
```

## Acknowledgements

DelphiCode grew out of the **CnPack IDE Wizards (CnWizards)** project: the
wizard framework, the IDE integration helpers and several of the classic experts
are CnPack code and remain copyright of the CnPack Team. Many thanks to the
CnPack Team — https://www.cnpack.org.

The chat panel embeds the Edge/Chromium WebView2 control through
[WebView4Delphi](https://github.com/salvadordf/WebView4Delphi), which is vendored
as a Git submodule.

## License

DelphiCode is released under the **MIT License** — see [`LICENSE`](LICENSE).
In short: you may use, modify and redistribute the code, including in
commercial or closed-source products, as long as the copyright notice and this
permission notice are preserved.

## Links

- Project source: https://github.com/FlashAV76/DelphiCode
- FlashAV Soft (project sponsor): https://www.flashavconverter.com
- CnPack: https://www.cnpack.org
- Embarcadero RAD Studio: https://www.embarcadero.com/products/rad-studio
