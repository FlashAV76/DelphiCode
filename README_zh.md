# DelphiCode

[English](README.md)

DelphiCode 是一款运行在 **Delphi / C++Builder IDE 内部**的开源 AI 开发助手。
它把你已经在用的代理工具——**OpenCode、Claude Code 或 Codex**——接入 IDE，
让 AI 基于 IDE 的真实状态（而不是磁盘上的旧文件）读取、修改和编译你的项目。

各代理工具的账号与凭据由工具自身管理。

> DelphiCode 由 **[FlashAV Soft](https://www.flashavconverter.com)** 赞助开发。

---

## 功能特性

- **IDE 内聊天面板**——流式输出、随时取消、可折叠的思考过程，以及每次修改
  的语法高亮前后对比（diff）。
- **理解项目上下文**——输入 `@` 即可引用当前项目中的任意文件；可粘贴截图
  （支持多张并预览）作为视觉参考。
- **会话历史持久化**——关闭再打开面板后仍能继续之前的对话。
- **通过 MCP 操作 IDE**——代理可以读取未保存的编辑器缓冲区、通过 IDE 修改
  文件（保持撤销历史同步）、在窗体设计器中添加组件并设置属性、创建窗体、
  编译项目并取回编译错误，以及截取设计器画面。
- **自带代理**——不绑定专有云端或 token 计费，可随时在三种后端之间切换。
- **按用户安装**——无需管理员权限，卸载干净。

## 支持环境

| 项目 | 支持范围 |
| --- | --- |
| IDE | Delphi / C++Builder 10 Seattle → RAD Studio 13 Florence（BDS 17.0 – 37.0） |
| IDE 位数 | 32 位与 64 位（12/13 提供专用 x64 DLL） |
| 代理工具 | OpenCode、Claude Code、Codex |

---

## 安装

### 使用安装包

运行 Inno Setup 生成的安装包（`DelphiCodeSetup_<版本>.exe`，由
`Tool\CnWizSetup\DelphiCode.iss` 生成）。它按用户安装到 `{autopf}\DelphiCode`
（无需管理员权限），在 `HKCU\Software\Embarcadero\BDS\<版本>\Experts` 下注册
向导 DLL，并在缺少时安装 x86 和 x64 的 WebView2 运行时。运行安装程序前请先
关闭 IDE。

> 以二进制形式发布的旧安装包可能早于当前源码。如需与开源版本完全一致，请从
> 源码编译。

### 手动注册编译好的 DLL

把 `Bin\DelphiCode_D130F.dll`（以及 `WebView2Loader.dll`、`Data\`、`Lang\`、
`Icons\`、`Tool\DelphiMCPProxy\`）复制到 IDE 的向导目录，然后在注册表
`HKCU\Software\Embarcadero\BDS\37.0\Experts` 下新建字符串值
`DelphiCode_D130F`，数据为该 DLL 的完整路径。64 位 IDE 请使用
`Software\Embarcadero\BDS\37.0\Experts x64` 和 `DelphiCode_D130F64.dll`。

---

## 从源码编译

### 前置条件

1. **Delphi / RAD Studio 13 Florence（BDS 37.0）**——下面的命令使用
   `C:\Program Files (x86)\Embarcadero\Studio\37.0`。其他 IDE 版本请使用对应的
   `Source\DelphiCode_D<版本>.dproj`。
2. **WebView4Delphi 子模块**——聊天面板通过
   [WebView4Delphi](https://github.com/salvadordf/WebView4Delphi) 内嵌 WebView2
   控件，该库以 Git submodule 形式放在 `Source\ThirdParty\WebView4Delphi`
   （`.dproj` 的搜索路径为 `ThirdParty\WebView4Delphi\source`）。克隆时带上
   子模块，或在已有检出里初始化：
   ```bat
   git clone --recurse-submodules <本仓库>
   :: ……或者在已有仓库中：
   git submodule update --init --recursive
   ```
   子模块固定在一个已验证可用的提交上；升级方式：
   `git -C Source\ThirdParty\WebView4Delphi fetch` 后 checkout 目标
   tag/commit，再提交更新后的 gitlink。
3. **cnvcl 子模块**——公共运行时与 VCL 辅助单元来自
   [cnvcl](https://github.com/cnpack/cnvcl)，以 Git submodule 形式放在
   `Source\ThirdParty\cnvcl`（`.dproj` 的搜索路径为
   `ThirdParty\cnvcl\Source\...`）。两个子模块都可用
   `git submodule update --init --recursive` 一次取回。
4. **Microsoft WebView2 Runtime**（Evergreen，x86 与 x64）——聊天面板运行时需要。
5. **Node.js** 需在 `PATH` 中——MCP 的 stdio ↔ HTTP 代理会调用
   `node delphi-mcp-proxy.js`。
6. **编译前关闭 `bds.exe`**——否则向导 DLL 会被 IDE 占用。

`.dproj` 会导入 `$(BDS)\Bin\CodeGear.Delphi.Targets`，因此命令行编译时必须把
`BDS` 环境变量指向 Delphi 安装根目录。

### 编译（32 位，RAD Studio 13）

`cmd.exe`：

```bat
set BDS=C:\Program Files (x86)\Embarcadero\Studio\37.0
C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe Source\DelphiCode_D130F.dproj /t:Build /p:Config=Release /p:Platform=Win32
```

PowerShell：

```powershell
$env:BDS = 'C:\Program Files (x86)\Embarcadero\Studio\37.0'
& 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe' Source\DelphiCode_D130F.dproj /t:Build /p:Config=Release /p:Platform=Win32
```

输出：`Bin\DelphiCode_D130F.dll`。

### 编译（64 位 IDE，RAD Studio 13）

```bat
set BDS=C:\Program Files (x86)\Embarcadero\Studio\37.0
C:\Windows\Microsoft.NET\Framework64\v4.0.30319\MSBuild.exe Source\DelphiCode_D130F64.dproj /t:Build /p:Config=Release /p:Platform=Win64
```

输出：`Bin\DelphiCode_D130F64.dll`。

`Source\` 下还有 Delphi 10 Seattle 至 12 Athens 的工程文件（`DelphiCode_D10S`、
`_D101B`、`_D102T`、`_D103R`、`_D104S`、`_D110A`、`_D120A`，以及子版本和 x64
变体）。每个 DLL 必须用对应版本的 IDE 编译，因为它链接的是该 IDE 的设计期包。

---

## 接入三种编码代理

DelphiCode 不内置 API Key。请先按官方文档安装并登录你想使用的代理 CLI，向导
会自动检测可执行文件并替你管理 MCP 连接。

### 第 1 步：安装代理 CLI

安装你选择的代理工具并确保已登录 / 配置好服务商账号。DelphiCode 会在 `PATH`
以及以下常见位置查找可执行文件：

| 代理 | 可执行文件 / 检测路径 |
| --- | --- |
| OpenCode | `PATH` 中的 `opencode.cmd` / `opencode`；`%LOCALAPPDATA%\Programs\opencode\opencode.cmd`；`%APPDATA%\npm\opencode.cmd` |
| Claude Code | `PATH` 中的 `claude`；WinGet 安装版本；`%APPDATA%\npm\claude.exe` |
| Codex | `PATH` 中的 `codex`；`%USERPROFILE%\.codex\codex.exe`；`%LOCALAPPDATA%\OpenAI\Codex\bin\codex.exe`；`%APPDATA%\npm\codex.exe` |

如果检测不到代理，Options 对话框会显示 `not found`，Register / Send 按钮也会
禁用——把该代理所在目录加入 `PATH` 后重启 IDE 即可。

### 第 2 步：选择后端

在 IDE 的 Delphi Code 子菜单中打开 **Options...**，在 `CLI:` 下拉框中选择后端
（聊天面板工具栏上也可以切换）：

- `OpenCode`
- `Claude Code`
- `Codex`

`Model:` 下拉框会从代理自身的模型目录中加载模型，支持输入过滤；所选模型按
后端分别保存在 `%LOCALAPPDATA%\DelphiCode\cli-config.json` 中。

### 第 3 步：注册 MCP Server

点击聊天工具栏上的 **Register MCP**，或者在 Options 对话框中点击
**Register MCP Server**。DelphiCode 会定位 DLL 相对路径下的
`Tool\DelphiMCPProxy\delphi-mcp-proxy.cmd`，并把它注册到所选代理：

| 代理 | 注册时执行的操作 | 随后检查的配置文件 |
| --- | --- | --- |
| OpenCode | 把 `mcp.delphi-code` 项（本地 stdio 命令，15 秒超时）合并进 JSONC 配置 | `%USERPROFILE%\.config\opencode\opencode.jsonc` |
| Claude Code | 执行 `claude mcp remove delphi-code`，再执行 `claude mcp add --scope user delphi-code -- cmd /c "<代理路径>"` | `%USERPROFILE%\.claude.json` |
| Codex | 执行 `codex mcp add delphi-code -- cmd /c "<代理路径>"` | `%USERPROFILE%\.codex\config.toml` |

如果尚未注册，聊天面板会弹出 **MCP Server Not Registered** 提示。注册后代理仍
看不到工具时，请重启 IDE 和代理会话。

### 连接原理

- 向导启动时生成 GUID token，写入 `%LOCALAPPDATA%\DelphiCode\mcp-token.txt`。
- 它在 `127.0.0.1:53000` 提供仅本机可访问的 HTTP MCP 端点，并要求请求携带
  `X-MCP-Token` 头。
- `delphi-mcp-proxy.cmd/.js` 是 stdio ↔ HTTP 桥：代理把它作为 stdio MCP 服务
  启动，它把 JSON-RPC 请求转发到本地端点并把响应写回。**`PATH` 中必须有 Node.js。**
- 暴露给代理的工具名：Claude / Codex 为 `mcp__delphi-code__<工具名>`，
  OpenCode 为 `delphi-code_<工具名>`。

### 各代理的注意事项

- **OpenCode**——向导会启动长驻的 `opencode serve`（使用 53001 起的空闲端口），
  并从 `/config/providers` 重新加载模型目录。
- **Claude Code**——每一轮都会启动新的
  `claude --print --input-format stream-json --output-format stream-json` 进程，
  并使用 `--permission-mode bypassPermissions`（否则 MCP 工具调用会被权限提示
  阻塞）；后续轮次通过 `--resume <id>` 恢复会话。模型来自
  `~/.claude/settings.json` 中的 `ANTHROPIC_DEFAULT_OPUS_MODEL` / `SONNET` /
  `HAIKU` 环境变量。
- **Codex**——向导启动 `codex app-server --listen ws://127.0.0.1:<端口>`，通过
  WebSocket 上的 JSON-RPC 通信。模型来自 `~/.codex/config.toml` 中的
  `model_catalog_json`（或 `~/.codex/models_cache.json`）。向导会在
  `[features]` 下写入 `default_mode_request_user_input = true`，使提问可以在
  IDE 中直接回答。

### 代理可用的 MCP 工具

`add_component`、`set_property`、`add_file`、`edit_file`、`read_file_in_ide`、
`is_project_file`、`create_form`、`compile`、`get_form_image`。

代理会被要求使用这些工具操作项目文件，而不是直接改磁盘文件，从而保证 IDE 中
未保存的状态和撤销历史保持一致。

---

## 数据存放位置

| 路径 | 内容 |
| --- | --- |
| `%LOCALAPPDATA%\DelphiCode\cli-config.json` | 选中的后端与各后端的模型选择 |
| `%LOCALAPPDATA%\DelphiCode\chat_history.txt` | 聊天历史（JSONL） |
| `%LOCALAPPDATA%\DelphiCode\mcp-token.txt` | 本地 MCP 访问 token（每次 IDE 会话重新生成） |

## 仓库结构

```
Source\DelphiCode\        向导、聊天面板、CLI 后端、MCP 服务与工具
Source\Framework\         IDE 向导框架与公共常量
Source\DelphiCode_D*.dpr  各 IDE 版本的工程源文件
Tool\DelphiMCPProxy\      三种代理共用的 stdio ↔ HTTP MCP 桥
Tool\CnWizSetup\          Inno Setup 安装包脚本
Bin\                      编译输出、聊天 UI、语言文件、图标
docs\                     产品说明与设计文档
```

## 致谢

DelphiCode 源自 **CnPack IDE 专家包（CnWizards）**项目：向导框架、IDE 集成辅助
代码以及多个经典专家功能均来自 CnPack 代码，版权归 CnPack 开发组所有。特别感谢
CnPack 开发组——https://www.cnpack.org。

聊天面板通过 [WebView4Delphi](https://github.com/salvadordf/WebView4Delphi) 内嵌
Edge/Chromium WebView2 控件，该库以 Git submodule 形式引入。

## 许可证

DelphiCode 以 **MIT 许可证**发布，完整文本见 [`LICENSE`](LICENSE)。简单说：只要
保留版权声明和本许可声明，你可以自由使用、修改和再分发本代码，包括用于商业或
闭源产品。

## 链接

- 项目源码：https://github.com/FlashAV76/DelphiCode
- FlashAV Soft（项目赞助方）：https://www.flashavconverter.com
- CnPack：https://www.cnpack.org
- Embarcadero RAD Studio：https://www.embarcadero.com/products/rad-studio
