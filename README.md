<img src="Assets/AppIcon.png" width="96" height="96" alt="Agent Manager 应用图标">

# Agent Manager

一个用 SwiftUI 编写的 macOS 本地应用，用来搜索和编辑不同 Agent 已有的技能与指令文件。可以直接打开各工具自己的目录，保留原来的文件布局。

## 从源码运行

需要 macOS 13 或更高版本，以及带有 Swift 编译器和 macOS SDK 的 Xcode Command Line Tools。在终端运行：

```sh
git clone https://github.com/v1xingyue/agent-manager.git
cd agent-manager
./build.sh
open "Agent Manager.app"
```

构建脚本生成当前 Mac 架构的应用并进行本机临时签名。应用通过文件系统工作，搜索索引保存在内存中，项目选择与自定义来源保存在本机用户偏好中。

## 使用

- **查找技能**。在「技能库」按 ⌘F，输入技能名、描述、正文或路径中的词。空格分开的词需要全部匹配。通过左侧软件和上方范围、来源目录继续筛选。
- **管理入口**。选择项目根目录，在「Agent 入口」查看个人与项目的指令文件。勾选「仅已有」可隐藏尚未创建的文件。
- **编辑或移除**。编辑器直接保存到原路径，并在检测到外部改动时提示冲突。删除技能会先显示实际路径，确认后移到废纸篓。选中符号链接时移动链接本身，选中原件时移动整个技能目录。
- **扩展来源**。在「配置来源」添加技能根目录或单个入口文件。技能扫描支持分类子目录与链接。其他程序修改文件后，按 ⌘R 刷新索引。

## 内置来源

| 软件 | 识别示例 |
| --- | --- |
| Claude Code、Codex | 个人技能、项目配置、`CLAUDE.md`、`AGENTS.md` |
| Pi、Hermes Agent | Pi 个人和项目技能、Hermes 个人技能与 `SOUL.md` |
| OpenClaw | 默认状态目录内的个人技能、工作区技能及 `AGENTS.md`、`SOUL.md` 等工作区文件 |
| Gemini CLI、OpenCode、Cursor | 工具专用技能目录、所选项目中的指令文件 |
| 共享技能 | 用户及项目的 `.agents/skills` |

非默认位置可手动添加。范围筛选反映文件所在位置；各 Agent 的加载优先级及启用状态由相应工具决定。

## 开发与验证

```sh
./test.sh
./build.sh
```

`Library.swift` 负责来源发现、全文匹配、文件写入及废纸篓操作。`App.swift` 包含 SwiftUI 界面。回归检查使用临时目录，覆盖中英文搜索、软件筛选、保存冲突、链接识别和跨目录删除保护。欢迎通过 Issues 提供复现步骤，或通过 Pull Request 贡献改进。报告目录相关问题时，可将用户名和项目路径替换为示例。

[MIT License](LICENSE)
