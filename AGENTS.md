# AGENTS.md

## Code style

- **Always write detailed comments in the code.** Every non-trivial block,
  method, wire-format payload, and platform quirk must be explained *in the
  source* as it is being written: what it does, why it is done this way, and
  the exact on-the-wire JSON/format when dealing with an external protocol
  (opencode / codex / claude SSE, JSON-RPC, WebSocket, etc.).
- Comments must capture the *why*, not restate the *what*: mention the
  upstream constraint (e.g. "the running server sends no `event:` line"),
  the failing alternative, or the caller contract that must be preserved.
- When adding a feature that mirrors another backend (e.g. the question tool
  for opencode/codex/claude), leave a comment cross-referencing the sibling
  implementation and note any wire-format differences.
- Follow the existing comment style in the file: block comments (`//`) for
  explanations, inline `//` for short notes, and section banners for major
  protocol areas.

## Build


- Delphi 13 Florence (BDS `C:\Program Files (x86)\Embarcadero\Studio\37.0`).
- Build the wizard DLL with MSBuild:
  `C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe Source\DelphiCode_D130F.dproj /t:Build /p:Config=Release /p:Platform=Win32`
  (64-bit IDE: `Source\DelphiCode_D130F64.dproj`). Output goes to
  `Bin\DelphiCode_D130F.dll`.
- Before building, kill any running `bds.exe` so the DLL is not locked.
- **WebView4Delphi is a Git submodule** at `Source\ThirdParty\WebView4Delphi`
  (`https://github.com/salvadordf/WebView4Delphi`), pinned to a known-good
  commit. Every `.dproj` lists `ThirdParty\WebView4Delphi\source` in
  `DCC_UnitSearchPath`, so a fresh clone needs
  `git submodule update --init Source/ThirdParty/WebView4Delphi` before the
  build can resolve `uWVBrowser`/`uWVLoader`. Never edit files under that path
  — patch them upstream or fork the submodule instead.
- `cnvcl` is still an external *sibling* repo (`..\..\cnvcl` relative to
  `Source\`); it is not a submodule.

## WinSock pitfalls (WebView / MCP / codex)

### recv takes `var Buf` — pass a VARIABLE, not a pointer

In Delphi's `Winapi.WinSock`, `recv` is declared as:

```pascal
function recv(s: TSocket; var Buf; len, flags: Integer): Integer; stdcall;
```

`Buf` is a **by-reference (`var`) parameter**. You must pass a variable whose
address is the destination buffer, i.e. a static array or `P^` for a pointer.

WRONG (silently corrupts everything):

```pascal
var PBuf: PByte;
Got := recv(Sock, PBuf, Need, 0);   // writes into the pointer variable's own
                                    // 4 bytes, NOT into the buffer it points to
```

Symptoms of the wrong form: the destination buffer is never written (caller
reads stale stack bytes as data — e.g. `0x7A`/`0x6D` garbage that looks like
request payload letters), the pointer gets overwritten, and you can get random
access violations.

RIGHT:

```pascal
Got := recv(Sock, PBuf^, Need, 0);  // pass the byte variable PBuf points to
```

Passing a static array works fine because `var` binds to the array variable
whose address is the buffer:

```pascal
var Buffer: array[0..8191] of Byte;
Got := recv(Sock, Buffer, SizeOf(Buffer)-1, 0);   // OK
```

The same rule applies to `send` / `recvfrom` / `sendto` (`const`/`var` by-ref
params): pass the element or array, not a pointer variable.

### SO_RCVTIMEO takes a DWORD of milliseconds on Windows

Windows `setsockopt(SOL_SOCKET, SO_RCVTIMEO, ...)` expects a **DWORD timeout in
milliseconds**, NOT a `timeval` (that is Linux). Passing a `TTimeVal` makes the
timeout a few dozen ms instead of the intended seconds, so slow responses (e.g.
codex `thread/start`) fail instantly with `WSAETIMEDOUT` (10060).

```pascal
var TimeoutDword: DWORD;
TimeoutDword := TimeoutMs;
setsockopt(Sock, SOL_SOCKET, SO_RCVTIMEO, @TimeoutDword, SizeOf(TimeoutDword));
```

### select + nested closures can access-violate

A nested function inside a `TForm`/orchestrator method that captures a local
`TFDSet` / `TTimeVal` and passes `@ReadSet` to `select` can raise access
violations. Prefer a flat class method with explicit `Sock`/`TimeoutMs`
parameters, or use `SO_RCVTIMEO` + blocking `recv` instead of `select`.

## System.JSON pitfalls

### `.Value` returns '' for objects/arrays — use `.ToJSON`

`TJSONAncestor.Value` is overridden only by scalar types (`TJSONString`,
`TJSONNumber`, `TJSONBool`). For a `TJSONObject` or `TJSONArray` it returns an
**empty string**.

WRONG (silently yields empty string when result/params is an object):

```pascal
ResultStr := JsonObj.GetValue('result').Value;   // '' for {"thread":{...}}
```

RIGHT:

```pascal
ResultStr := JsonObj.GetValue('result').ToJSON;  // '{"thread":{...}}'
```

Symptom: a JSON-RPC response such as `thread/start` whose `result` is an object
comes back empty, so `ParseJSONValue('')` returns nil and downstream field
extraction (e.g. `thread.id`) silently fails with "Failed to get thread ID from:"
(a blank message).

Scalar `.Value` is fine (e.g. `GetValue('id').Value`, `GetValue('delta').Value`,
`GetValue('method').Value`).

## Codex app-server integration (Ws 530xx)

- `codex app-server --listen ws://127.0.0.1:PORT` speaks standard JSON-RPC over
  WebSocket: `initialize` -> `initialized` notification -> `thread/start` ->
  `turn/start`. Response envelopes are `{"id":N,"result":{...}}`.
- app-server pushes `remoteControl/status/changed` notifications (no id) that
  must be skipped when waiting for a request response.
- The model list shown for codex comes from the catalog configured in
  `~/.codex/config.toml` (`model_catalog_json`, falls back to
  `models_cache.json`); do not hardcode model ids.
- Registry: prefer `codex mcp add delphi-code -- cmd /c <proxy>` so codex uses
  the IDE MCP server directly.
- `EnsureCodexConfig` writes `default_mode_request_user_input = true` into
  `~/.codex/config.toml` `[features]` so the request_user_input question tool is
  exposed in default/build mode (it is an UnderDevelopment feature, off by
  default). **Load/save the file as UTF-8** (`TStringList.LoadFromFile(path,
  TEncoding.UTF8)` / `SaveToFile(path, TEncoding.UTF8)`): the file commonly
  contains non-ASCII bytes in `[projects]` paths (e.g. CJK OneDrive folder
  names). Saving with the default ANSI code page mangles those bytes and codex
  then fails `thread/start` with "invalid utf-8 sequence ... from index N".

### Codex file-change diff notifications
- codex notifies file edits two ways (both carry `changes[].diff` per file):
  - `item/fileChange/patchUpdated` — streamed apply_patch (incremental hunks).
  - `item/completed` with `item.type == "fileChange"` — non-streaming
    apply_patch result (the common case). `thread/read` history items also
    contain the same `FileChange` shape.
- `diff` field semantics: `kind.type == "Update"` → a unified diff with **only
  hunks** (`@@ ... @@`, no `---`/`+++` file header); `Add`/`Delete` → **raw file
  content**, not a diff. `BuildCodexContentDiff` prepends `--- a/<f>`/`+++ b/<f>`
  headers (Update) or wraps content in hunks (Add/Delete) so diff2html shows a
  proper file block. The frontend `isDiffText` matches `@@ -`-leading text.
- The wizard forwards each change via `OnProgress(diff, True, False, 'diff:'+itemId)`;
  repeated patchUpdated for the same itemId overwrite the bubble (frontend delta
  mode), which is acceptable since the final state is complete.

### Todo lists (todowrite / Task tools)
The chat panel renders a todo checklist bubble (checked = completed, dot =
in_progress, strikethrough for completed/cancelled). Payload is forwarded via
`OnProgress(todosJson, True, False, 'todo:<backend>')` and the frontend
`appendTodos`/`renderTodos` key off the `todo:` marker. Wire shapes per backend:
- **opencode**: `GET /session/{id}/todo` (polled each loop) returns
  `[{"content","status":"pending|in_progress|completed|cancelled","priority"}]`.
  `todo.updated` SSE is not reliably delivered on `/api/event`, so poll instead.
  Forward as `todo:opencode`.
- **claude**: Task tools (`TaskCreate`/`TaskUpdate`/`TaskList`) each return a
  `tool_use_result` with `{"task":{"id","subject"}}` (TaskUpdate may carry a
  `status`). Accumulate by id in `FClaudeTasks` and forward the whole list as
  `todo:claude`. `TodoWrite` (older builds) sends `{todos:[{content,status,
  activeForm}]}` in one shot.
- **codex**: no native structured todo; the model uses `update_plan` and only
  narrates the list as agentMessage text (renders as normal markdown).

## WebView2 notes

- A custom context menu item ("Clear Chat") requires registering
  `ICoreWebView2ContextMenuItem.add_CustomItemSelected` yourself; WebView4Delphi
  does not subscribe to that event, so its `OnCustomItemSelected` never fires.
- Keep default menu items and append custom ones; replacing them can leave an
  empty menu when the runtime lacks `ICoreWebView2Environment9`.
- `CreateContextMenuItem` lives on `ICoreWebView2Environment9`; get the
  environment via `ICoreWebView2_2.Get_Environment`, then `Supports`-cast.

## Backend process models (opencode / codex / claude)

| Backend | Process model | Persistent? |
|---|---|---|
| opencode | `opencode serve --port N` (long-lived HTTP server) | yes — server stays up; sessions by id |
| codex | `codex app-server --listen ws://...` (long-lived WS server) | yes — `FCodexProcess` reused; threads by id |
| claude | `claude -p "prompt"` (one-shot child per request) | **no** — new process every turn, context resets |

### Claude: session resume (current, Option 1)
- `ClaudeSendPromptWorker` records the `session_id` from the `system/init` line
  into `FClaudeSessionId`; the next request builds `claude --resume <id> -p ...`
  so the conversation history is restored. Verified: after `--resume` the model
  remembers earlier facts (e.g. a code word).
- Caveat: `FClaudeSessionId` is a field of `TCnCLIOrchestrator`, which is owned
  by the chat form; reopening the panel (recreating the form) clears it, so the
  context resets across panel opens. Resume only helps within one form lifetime.
- `--permission-mode bypassPermissions` is required or claude blocks MCP tool
  calls on permission prompts (non-interactive mode never gets approval).
- Do NOT pass `--bare`: it disables MCP server loading entirely.

### Claude: persistent process (future, Option 2)
Goal: keep one claude process alive so the model never forgets the session and
avoid per-request startup cost. Approach (verified with a prototype):
- Launch once: `claude --print --input-format stream-json --output-format
  stream-json --verbose --permission-mode bypassPermissions`, keep stdin open.
- Per request, write one JSON line: `{"type":"user","message":{"role":"user","content":"<prompt>"}}`.
- Read stream-json from stdout (same parsing as now: system/init, assistant
  thinking/text, result). The process stays alive and the model retains the
  conversation (verified: it remembered a code word across two prompts and even
  wrote it to `~/.claude/projects/<cwd>/memory/MEMORY.md`).
- Lifecycle: start on first send, reuse for subsequent turns, kill on form
  close / "New Chat". Handle concurrent-send protection (one prompt at a time).
- Input format gotcha: `{"type":"user","message":{...}}` — using
  `{"type":"user","message":"text"}` errors with
  "Expected message role 'user', got 'undefined'".

### Claude: file-change diff notifications
- claude's `--output-format stream-json` does NOT put the diff in the
  `tool_result` text (that is only "The file ... has been updated successfully").
  It exposes the diff in the **top-level `tool_use_result.structuredPatch`**
  field of the `user` message (outside `message.content`).
- `tool_use_result` shape (Edit/Write tools):
  `{ filePath, oldString, newString, originalFile, structuredPatch: [
    { oldStart, oldLines, newStart, newLines, lines: [" context", "-del", "+add", ...] }
  ] }`.
  `lines[]` entries carry a space (context) / `-` (delete) / `+` (add) prefix.
- Rebuild a unified diff from the hunks + `--- a/<f>`/`+++ b/<f>` header and push
  via `OnProgress(diff, True, False, 'diff:claude')`; the frontend diff2html
  renderer displays it. `ClaudeProcessLine` must handle `type == "user"` messages
  (it previously only handled system/assistant/result).
- The old reverse-engineering notes taken from the claude-code npm source map
  match this: `FileEditTool`/`FileWriteTool` compute
  `gitDiff` only under `CLAUDE_CODE_REMOTE`; the stream-json `tool_use_result`
  structuredPatch is the reliable channel in normal `-p` mode.

### Claude: question dialog (plain-text, NOT AskUserQuestion tool)
- claude's built-in `AskUserQuestion` tool is **TUI-only** and is auto-denied in
  `-p`/stream-json mode (`tool_result {content:"Answer questions?", is_error:
  true}`), regardless of permission mode. Verified in `permissions.ts:549`:
  `requiresUserInteraction()` returns `ask` unchanged even under
  bypassPermissions, and the `-p` `getCanUseToolFn` skips PreToolUse/
  PermissionRequest hooks entirely (they only run for interactive TUI or async
  subagents with `shouldAvoidPermissionPrompts`). There is no way to answer it
  headlessly.
- Solution: do NOT add `AskUserQuestion` to `--allowedTools`. Instead pass a
  rules-style `--append-system-prompt` (see `cClaudeInterviewPrompt`) that makes
  claude ASK in plain text with an option list and wait, then detect the
  question in the accumulated assistant text.
- Wire format: prompt goes via stdin as
  `{"type":"user","message":{"role":"user","content":"<prompt>"}}`; the answer is
  written back the same way (`User answer: <text>`, multi-select comma-joined).
  `HandleClaudeQuestion(QuestionText)` parses lines: a line ending in `?` is the
  question; numbered/bulleted/lettered lines (`1. X`, `- X`, `A) X`) are options
  (trailing `—`/`–`/`-`/`: ` description stripped).
- Detection heuristic in `ClaudeProcessLine`: surface the dialog when the
  accumulated turn text is short (<=400 chars) AND ends with a question mark,
  guarded by `FClaudeQuestionHandled` so it fires once per turn. This is the
  FAST path only; because claude replies in the user's language, the question
  often ends in the full-width CJK `？` (U+FF1F) instead of ASCII `?` — the
  ASCII-only check silently missed those (and the 400-char cap missed long
  questions), so claude sat waiting on stdin forever and the turn hung
  (`ClaudeTextEndsWithQuestion` handles both forms and strips trailing
  whitespace). The worker loop adds a QUIET-WAIT backstop in
  `ClaudeSendPromptWorker`: if no stream-json line arrives for >3s while the
  last line was an assistant text item AND the accumulated text ends with a
  question mark, claude is parked on the question — pop the dialog. `FClaudeLastLineTick`
  tracks the last parsed line and `FClaudeLastWasText` requires the trailing
  line to be text (not tool_use/thinking), so a long-running tool (which also
  creates a quiet gap) never false-fires.
- Known limitation: the `mimo-v2.5` proxy model does not always comply — some
  runs it answers its own question instead of asking (no dialog pops; the
  injected answer overrides the guess on the next turn).

## Delphi ToolsAPI (source\ToolsAPI\): IDE-only capabilities

The wizard DLL runs inside the IDE and exposes these via the MCP server. The
following can ONLY be done inside the IDE process — editing files on disk does
not achieve them. Source: `C:\Program Files (x86)\Embarcadero\Studio\37.0\source\ToolsAPI\`.

### Live in-memory state (no disk equivalent)
- **`IOTAModuleServices.GetActiveProject`** — which project is "active" is IDE
  state; there is no file that says so. `ToolAddFile`/`ToolCreateForm`/
  `ToolCompile` all need it.
- **`IOTASourceEditor.Buffer` (`IOTAEditBuffer`)** — unsaved edits live only in
  the IDE buffer; reading the disk file is stale. `read_file_in_ide` exists for
  this. Writing goes through `IOTAEditWriter`/`IOTAEditPosition` so the editor
  view and syntax state stay in sync.
- **`IOTAFormEditor` / `IOTAComponent` / `GetRootComponent` / `GetForm`** — a
  form in the designer is a live `TCustomForm` with real component instances.
  Adding a component (`CreateComponent`) or setting a property
  (`INTAComponent` + RTTI) changes the running designer object; editing the
  `.dfm` text does not.
- **`IOTAProjectBuilder.BuildProject`** — compiles through the IDE pipeline and
  raises `IOTAProjectCompileNotifier` / writes to `IOTAMessageServices`.
  `msbuild`/`dcc32` outside the IDE bypasses project context, config selections
  and the message view.

### Services exposed via `BorlandIDEServices` (interfaces to query, then `Supports`)
- `IOTAModuleServices` — modules, active project, open/find/create modules.
- `IOTAMessageServices` — compiler messages / message groups.
- `IOTAActionServices` — IDE actions (open file, compile, run).
- `IOTAEditorServices` / `IOTAEditView` — editor buffers, views, cursor/selection.
- `IOTAProjectManager` — project tree structure (in ToolsAPI.pas).
- `IOTAAIEngineService` (`ToolsAPI.AI.pas`) — register an AI plugin with the
  IDE's built-in AI engine (chat, models, image/speech). Plugin authoring, not
  needed for the MCP tools but available if the IDE exposes an AI panel.

### Guidelines
- Anything touching the active project, designer components, unsaved editor
  buffers, or the IDE compile pipeline must go through an MCP tool (see
  `CnDelphiCodeMCPTools.pas`), never a direct file edit.
- To add a new IDE-only capability, query `BorlandIDEServices as <Interface>`
  and `Supports`-cast; keep it on the main thread and use `IOTAModuleNotifier`
  where a change must be observed.
