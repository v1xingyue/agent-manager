<img src="Assets/AppIcon.png" width="96" height="96" alt="Agent Manager 应用图标">

# Agent Manager

面向各类本地 Agent 的 macOS 管理器。按 Agent 查看软件安装、技能和指令入口，直接编辑工具使用的文件。目前内置 18 个产品的适配，也可以按名称登记其他 Agent 的技能目录与入口文件。

## 从源码运行

需要 macOS 13 或更高版本，以及带有 Swift 编译器和 macOS SDK 的 Xcode Command Line Tools。在终端运行：

```sh
git clone https://github.com/v1xingyue/agent-manager.git
cd agent-manager
./build.sh
open "Agent Manager.app"
```

构建脚本生成当前 Mac 架构的应用并进行本机临时签名。应用通过文件系统工作，扫描结果和用于搜索的技能文本缓存在当前用户的本地缓存目录，项目选择、自定义来源与扫描频率保存在本机用户偏好中。

## 使用

- **扫描设置**。侧栏可选每小时、每 6 小时、每天（默认）、每周或仅手动。技能、入口和软件列表读取缓存；应用运行期间按间隔检查是否到期，重新打开时复用缓存。首次打开新配置范围会建立索引，刷新按钮可立即重扫。软件目录首次查看时建立自己的缓存。
- **查看进度**。扫描显示当前来源或软件和完成数量。删除技能显示移动文件和更新索引两个阶段；卸载软件显示核对、执行清单和结果验证进度。通过应用编辑、新建或删除技能时，只更新涉及的条目。
- **查找技能**。在「技能库」按 ⌘F，输入技能名、描述、正文或路径中的词。空格分开的词需要全部匹配。通过左侧软件和上方范围、来源目录继续筛选。
- **管理入口**。选择项目根目录，在「Agent 入口」查看个人与项目的指令文件。勾选「仅已有」可隐藏尚未创建的文件。
- **编辑或移除**。编辑器直接保存到原路径，并在检测到外部改动时提示冲突。删除技能会先显示实际路径，确认后移到废纸篓。选中符号链接时移动链接本身，选中原件时移动整个技能目录。
- **扩展来源**。在「配置来源」添加技能根目录或单个入口文件。技能扫描支持分类子目录与链接。其他程序修改文件后，按 ⌘R 刷新索引。

## 技能与入口兼容范围

从「本机软件」选择 Agent 后，点击「查看技能」或「查看入口」。选择项目根目录后，项目规则也会出现在列表中。同一份文件可归属多个 Agent，编辑共享入口会影响所有读取它的工具。

| Agent | 技能目录示例 | 指令或规则入口示例 |
| --- | --- | --- |
| Claude Code | `.claude/skills` | `CLAUDE.md`、`.claude/rules/*.md` |
| Codex CLI | `~/.codex/skills`、`.agents/skills` | `AGENTS.md`、已有的 `AGENTS.override.md` |
| Pi | `~/.pi/agent/skills`、`.pi/skills` | `AGENTS.md`、`~/.pi/agent/SYSTEM.md` |
| OpenClaw | `~/.openclaw/skills`、工作区的 `skills` | 工作区的 `AGENTS.md`、`SOUL.md`、`IDENTITY.md`、`USER.md` |
| Hermes Agent | `.hermes/skills` | `~/.hermes/SOUL.md`、项目 `AGENTS.md` |
| OpenCode | `~/.config/opencode/skills`、`.opencode/skills` | `AGENTS.md` |
| Gemini CLI | `.gemini/skills` | `GEMINI.md` |
| Cursor | `.cursor/skills`、`.agents/skills` | `.cursor/rules/*.mdc`、`AGENTS.md` |
| GitHub Copilot CLI | `~/.copilot/skills`、`.github/skills` | `.github/copilot-instructions.md`、`.github/instructions/*.instructions.md` |
| Qwen Code | `.qwen/skills` | `AGENTS.md`、`QWEN.md`（按版本和配置） |
| Cline | `.cline/skills`、`.clinerules/skills` | `.clinerules` 单文件、`.clinerules/*.md`、`.cline/rules/*.md` |
| Continue | `.continue/skills` | `.continue/rules/*.md` |
| Kilo Code | `~/.kilo/skills`、`.agents/skills` | `AGENTS.md`、`.kilocode/rules/*.md` |
| Goose | `~/.config/goose/skills`、`.agents/skills` | 个人和项目的 `.goosehints` |
| Aider | 约定文件通过配置的 `read` 选项引用 | 个人和项目的 `.aider.conf.yml` |
| OpenHands CLI | `.openhands/skills` | 项目 `AGENTS.md` |
| Amp | `~/.config/agents/skills`、项目 `.agents/skills` | `~/.config/amp/AGENTS.md`、项目 `AGENTS.md` |
| Kimi Code CLI | `.kimi/skills`、`.agents/skills` | 项目 `AGENTS.md` |

- 点击侧栏「技能库」可返回全部技能。Claude Code 和 Codex 的本地插件缓存可按「插件」筛选，Codex 的内置技能位于「系统」范围。插件缓存可能同时包含多个版本。
- 添加自定义技能来源时，可以选择包含多个技能的目录，也可以直接选择一个含有 `SKILL.md` 的目录。后一种情况下，删除操作会移动入口文件并保留所选目录。
- 支持标准目录型 `SKILL.md`；Pi、OpenHands 和 Kimi 的技能目录还会扫描根层独立 Markdown 技能。项目规则目录扫描表中对应后缀的直接子文件。
- 在「配置来源」添加文件或目录时，可选已有 Agent 或输入新的名称。自定义 Agent 会出现在软件列表，也可按名称筛选。安装和卸载操作需要对应的软件适配。
- 列表展示工具可能使用的位置，各版本的启用状态、文件优先级及覆盖关系由 Agent 自身决定。例如 Kimi 可按配置选择不同的技能根目录。OpenClaw 会识别默认工作区及本地配置显式指定的工作区。

[技能目录对照表](https://github.com/vercel-labs/skills/blob/main/docs/agents.md) · [Cline 规则](https://github.com/cline/cline/blob/main/docs/customization/cline-rules.mdx) · [Goose 项目指令](https://github.com/aaif-goose/goose/blob/main/documentation/docs/guides/context-engineering/using-goosehints.md) · [Kimi 技能](https://github.com/MoonshotAI/kimi-cli/blob/main/docs/en/customization/skills.md) · [Aider 配置](https://aider.chat/docs/config/aider_conf.html)

## 开发与验证

```sh
./test.sh
./build.sh
```

`Library.swift` 负责来源发现、全文匹配、文件写入及废纸篓操作。`App.swift` 包含 SwiftUI 界面。回归检查使用临时目录，覆盖中英文搜索、软件筛选、保存冲突、链接识别和跨目录删除保护。欢迎通过 Issues 提供复现步骤，或通过 Pull Request 贡献改进。报告目录相关问题时，可将用户名和项目路径替换为示例。

[MIT License](LICENSE)

## 本机软件

侧栏的「本机软件」检测当前用户的安装记录，支持 18 个本地 Agent 产品。软件目录中的 CLI、桌面应用及编辑器扩展各有独立的安装渠道。

| 产品 | 可选安装渠道 |
| --- | --- |
| Claude Code、Codex CLI、Pi、OpenClaw、OpenCode、Gemini CLI、GitHub Copilot CLI、Qwen Code | Homebrew、npm（按产品提供对应包） |
| Hermes Agent、Goose | Homebrew |
| Cursor | Homebrew 的 Cursor CLI。桌面版通过官方页面获取，应用可识别已安装的 Cursor.app |
| Cline、Continue、Kilo Code | npm CLI、VS Code 扩展 |
| Aider | Homebrew、uv |
| OpenHands CLI、Kimi Code CLI | uv |
| Amp | npm |

- **添加 / 安装**会显示本机可用渠道及具体命令。安装完成后，程序重新检查该渠道的安装记录。
- **卸载**处理所选副本。npm 卸载绑定具体前缀，可区分多个 Node 环境；部分原生安装、pnpm 和 Bun 全局安装也可识别。
- **彻底卸载**先列出可识别的软件副本和已有的专用数据路径，输入产品名后执行。确认清单中的配置、凭据文件、会话和工作区可能具有长期价值，移入废纸篓后可在 Finder 中查看。经核对的 OpenClaw、Hermes 用户级 Gateway 服务会随清单停用，启动配置移入废纸篓。操作中断时会重新检测并报告进度。
- 清理范围以清单为准。系统钥匙串、云账户、项目内配置和跨工具共用的技能目录由使用者单独管理。来源不明的命令、宿主应用内嵌组件、未知后台服务或目录重定向会显示在详情中。此时仍可单独卸载已确认归属的副本。

### 名单依据

2026-12-15 选取编码 Agent、终端助手及个人 Agent 中支持在 Mac 上运行的项目。下表为 npm 在 2026-12-07 至 2026-12-13 记录的包下载量，包含自动化安装和重复下载。GitHub Stars 和 npm 下载量各自反映项目关注度及包分发量，两者都无法直接换算为活跃用户。

| npm 包 | 当周下载量 |
| --- | ---: |
| @openai/codex | 31,190,733 |
| @anthropic-ai/claude-code | 12,169,028 |
| @earendil-works/pi-coding-agent | 10,523,106 |
| opencode-ai | 3,236,446 |
| @github/copilot | 2,366,918 |
| openclaw | 1,925,204 |
| @google/gemini-cli | 635,029 |
| @qwen-code/qwen-code | 373,403 |

[可复核的 npm 周下载量查询示例](https://api.npmjs.org/downloads/point/2026-12-07:2026-12-13/@openai/codex) · [OpenClaw](https://github.com/openclaw/openclaw) · [Hermes Agent](https://github.com/NousResearch/hermes-agent) · [社区维护的 Agent 技能目录表](https://github.com/vercel-labs/skills/blob/main/docs/agents.md)

## 重复技能

技能库按技能声明中的名称分组；缺少名称时使用目录名或单文件技能的文件名。同名位置在列表中高亮，并标注实体或软链类型。选择一个重复项，点击「统一管理」，选择要保留的原件并查看比较结果。

应用比较文件内容、目录结构、执行权限和链接目标。默认只替换内容相同的副本。选择替换有差异的副本时，确认清单中的旧资源会移到废纸篓。目录型副本链接到原件目录，独立 Markdown 技能可以链接到目录型原件的 `SKILL.md`。移动或删除原件会影响指向它的软链。

## 发布 macOS 安装包

推送 Git 标签或发布带标签的 GitHub Release 后，Actions 分别构建 `Agent-Manager-arm64.dmg` 和 `Agent-Manager-x86_64.dmg`。两份镜像均通过挂载、架构和签名检查后，工作流将其附到同一个 Release。Apple Silicon 选择 arm64，Intel Mac 选择 x86_64。应用使用 ad hoc 签名，尚未进行 Apple 公证。

在 Actions 中从分支手动运行 **macOS DMG release** 可以验证打包并下载两个工作流产物。本地打包命令为：

```sh
./scripts/package-dmg.sh arm64
./scripts/package-dmg.sh x86_64
```
