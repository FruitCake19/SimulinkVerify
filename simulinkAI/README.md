# Simulink AI 辅助建模体系全景总结（MCP 工具 × Agent Skills × Prompt 体系）

> **调研来源**：基于本机实际安装的 MathWorks 官方 Agentic Toolkit 套件（位于 `/Users/ljh/Library/Application Support/MathWorks/Agentic Toolkits/v1`）、Antigravity 实时挂载的 `matlab` MCP Server 协议定义（`/Users/ljh/.gemini/antigravity/mcp/matlab/`）以及 SimuVerity 基准源码实测整理。

---

## 一、文档导航

本目录 `/Users/ljh/Desktop/SimulinkVerify/simulinkAI/` 共包含 4 份深度参考文档：

| 文件 | 核心内容 |
|---|---|
| **[README.md](./README.md)**（本文件） | 整体架构、本机已安装官方组件版本、三大核心层（MCP / Skill / Prompt）协同机理与对自研软件（Behavior）的架构借鉴 |
| **[01_MCP_Tools_详细参考.md](./01_MCP_Tools_详细参考.md)** | 全部 **16 个 MCP 工具**（9 个 Simulink 专用 + 5 个 MATLAB 核心 + 2 个 MATLAB 桌面交互）与 **2 个内置 MCP Resources** 的完整参数 Schema、操作语法、返回格式、最佳实践与自定义库知识图谱机制 |
| **[02_Skills_全量目录与核心工作流.md](./02_Skills_全量目录与核心工作流.md)** | 全部 **240 个官方 Skills** 索引（59 个 Simulink + 162 个 MATLAB + 19 个 Polyspace），以及 7 大核心建模/测试/诊断 Skill 的内部工作流、门控与护栏拆解 |
| **[03_Prompts_系统提示词与多轮任务模板库.md](./03_Prompts_系统提示词与多轮任务模板库.md)** | 系统指令（`instructions.md` / `AGENTS.md`）、Skill 内嵌提示词工程范式、MathWorks 官方 Agentic Task Explorer（`D01`–`D14`）多轮工程提示词库、SimuVerity 基准盲测提示词结构及面向 **Behavior** 的迁移设计建议 |

---

## 二、MathWorks 官方 AI 辅助建模生态总览

MathWorks 并不是只提供了一个“执行 MATLAB 代码”的接口，而是构建了一套完整的 **「能力层（MCP Tools）+ 知识层（Agent Skills）+ 模块知识图谱（Library KB）+ 规范提示词（Prompts/Templates）」** 四层协同架构：

```text
┌─────────────────────────────────────────────────────────────────────────┐
│                    AI Coding Agent（Claude Code / Codex /               │
│                 Antigravity / GitHub Copilot / OpenCode）                │
└───────────────┬─────────────────────────────────────────┬───────────────┘
                │ 读取领域知识与工作流规则                  │ 调用 MCP 工具
                ▼                                         ▼
┌───────────────────────────────┐         ┌───────────────────────────────┐
│   Agent Skills（240 个技能）    │         │  MATLAB MCP Server (v0.18.0)  │
│  • Simulink SATK: 59 skills   │         │  • 5 个核心 MATLAB 执行工具    │
│  • MATLAB MATK:  162 skills   │         │  • 2 个编码规范 Resources     │
│  • Polyspace:     19 skills   │         │  • Extension 扩展机制:        │
│  • 配套 references/ & assets/ │         │    ├─ SATK: 9 个 Simulink工具 │
└───────────────┬───────────────┘         │    └─ MATK: 2 个桌面交互工具   │
                │ 查找可用模块与路径       └───────────────┬───────────────┘
                ▼                                         │ 进程通信/共享会话
┌───────────────────────────────┐                         ▼
│ Library Knowledge Base (OKF)  │         ┌───────────────────────────────┐
│  .satk/library-kg/index.md    │◄───────►│   本地 MATLAB / Simulink      │
│  • 工具箱内置模块库 KB          │         │   (Simscape / Stateflow /     │
│  • 用户自定义库 + 策展元数据     │         │    System Composer / SL Test) │
└───────────────────────────────┘         └───────────────────────────────┘
```

### 本机已安装官方组件版本清单（`state.yaml`）

| 组件包 | 版本 | 仓库地址 | 定位 |
|---|---|---|---|
| **matlab-mcp-server** | `v0.18.0`（Toolbox `0.5.0`） | `https://github.com/matlab/matlab-mcp-server` | MCP 服务端二进制与核心 MATLAB 执行桥接 |
| **simulink-agentic-toolkit** | `SATK-2026.12.c`（Toolbox `1.0.39`） | `https://github.com/matlab/simulink-agentic-toolkit` | **Simulink 建模核心扩展**：9 个结构化 Simulink MCP 工具 + 59 个 MBD/Simulink Skills + 知识图谱 + Task Explorer |
| **matlab-agentic-toolkit** | `MATK-2026.12.b`（Toolbox `0.1.1`） | `https://github.com/matlab/matlab-agentic-toolkit` | 2 个 MATLAB 桌面读写控制工具 + 162 个跨领域 MATLAB Skills |
| **polyspace-agentic-toolkit** | `v2026.11.05` | `https://github.com/mathworks/polyspace-agentic-toolkit` | Polyspace 静态分析/形式化验证 MCP Server + 19 个 Skills |

---

## 三、核心设计哲学（为什么这样设计很有效？）

1. **用声明式结构化工具替代原始脚本拼装**：
   - 传统大模型用 `add_block` / `add_line` / `set_param` 写 MATLAB 脚本极易出现路径拼错、坐标重叠、句柄泄露、无法撤销等问题。
   - MathWorks 专门设计了 `model_overview` → `model_read`（表达式化表示模型逻辑）→ `model_edit`（单次调用内支持 `#ref` 链式建块连线 + 内置自动布局引擎）→ `model_check`（结构断线/悬空端口/Stateflow Lint）→ `model_test`（TOML+Gherkin 行为测试）闭环。
2. **用稳定 ID（`blk_X` / `sf_X`）杜绝模块名换行符陷阱**：
   - Simulink 模块名经常包含不可见换行符 `\n` 或尾部空格，大模型直接拼路径字符串极易报错。SATK 全部工具统一使用基于 SID 的 `blk_X` 和 `sf_X` 稳定标识符。
3. **工具极简 + Skill 按需加载（Progressive Disclosure）**：
   - MCP 工具层保持精炼（总共仅 16 个原子能力），把庞大的领域 API 细节（Simscape 物理端口规范、Stateflow 状态机语法、AUTOSAR 映射、SLDV 排错决策树、Model Advisor 合规检查等）全部沉淀为按需加载的 `SKILL.md` + `references/*.md` + `assets/*` 模板，避免撑爆大模型上下文窗口。
4. **“先规格、后建模、再验证”与强制门控（Blocking Gate / Review Gate）**：
   - 在自定义模块库场景下通过 `library.settingsLookup()` 强制先查知识库再建块；在复杂建模中强制将“系统规格 → 架构规格 → 实现计划 → 测试计划”文档化并经人工确认再执行。
5. **无破坏性仿真与双速测试循环**：
   - 仿真一律推荐 `Simulink.SimulationInput`（不改 `.slx` 原文件即可覆盖参数与外部输入）；行为测试提供 `draft_mode='true'`（~3 秒快速迭代）与 `draft_mode='false'`（全编译真实类型校验）两级验证。
