# Simulink AI 辅助建模：系统提示词、规范模板与多轮任务提示词库

本文档从 5 个层次完整梳理 Simulink AI 辅助建模中的全部提示词体系：
1. **系统级指令（System / Agent Instructions）**
2. **Skill 内部提示词工程范式（规范、模板、语法契约）**
3. **MathWorks 官方多轮工程任务提示词库（Agentic Task Explorer `D01`–`D14`）**
4. **SimuVerity 学术基准的端到端盲测提示词结构（`public_spec.json`）**
5. **面向自研建模软件（Behavior）构建 AI 辅助建模体系的迁移设计建议**

---

## 一、系统级指令（System / Agent Instructions）

### 1. `matlab-mcp-server` 注入的系统指令（`instructions.md`）
当 Agent 连接 `matlab` MCP Server 时，服务端自动向模型注入以下核心指导（要点摘录）：
- **能力发现原则**：不要假定能力不可用，若任务涉及打开的文档、选中文本、文档查询或数据源，应先阅读工具描述并调用匹配工具；
- **内置编码规范资源引导**：提示 Agent 可按需读取 `guidelines://coding`（MATLAB 编码规范）和 `guidelines://plain-text-live-code`（纯文本 Live Script 规范）；
- **安全与稳定性护栏**：
  - 每次执行后必须检查工具输出并捕获错误；
  - 未经用户同意不得执行修改文件系统或环境设置的不可信代码；
  - **绝对禁止执行 `restoredefaultpath`**（会从 MATLAB 路径中清除 MCP Server 函数并永久断开通信）；
  - **Skill 优先强制规则**：*“如果技能列表中包含 MathWorks 技能（`matlab-...`、`simulink-...`），在做任何 MATLAB/Simulink 工作（包括首次调用工具）之前，必须先加载匹配任务的 Skill。这些 Skill 包含最新 API 与必经步骤，单靠模型记忆写 MATLAB 代码经常出错。”*

### 2. `simulink-agentic-toolkit` 代理指令（`AGENTS.md`）
- **环境与排障引导**：告知 Agent 9 个 Simulink MCP 工具的职责分工；若连接失败或报 `"Undefined function"`，引导用户在 MATLAB 中运行 `satk_doctor`（或 `shareMATLABSession` 复用已有桌面会话）；明确禁止再建议已废弃的 `satk_initialize` 和 `validate_installation`。
- **安装边界**：如用户要求安装或更新工具包，指引至 `agentic-toolkit-installer`，不擅自代跑安装脚本。

---

## 二、Skill 内部提示词工程范式与核心模板

MathWorks 的 59 个 Simulink Skills 在提示词组织上非常统一且工程化，值得直接复用到任何工业建模软件的 AI 系统中：

### 1. 统一的 Skill 提示词六段式结构
1. **YAML Frontmatter（触发路由器）**：精准写出 `name`、`description`（包含明确触发短语如 `TRIGGER when: ...` 和适用范围），用于让 Agent 在几十个技能中准确命中。
2. **When to Use / When NOT to Use（负向路由表）**：显式列出反例并指向替代技能或工具（例如 `simulink-build-model` 中写明“查参数用 `model_query_params`，解析变量用 `model_resolve_params`”），大幅降低误触发。
3. **Blocking Gate（阻塞前置门控）**：例如 `simulink-build-model` 要求第一步静默执行 `library.settingsLookup()`；`simulink-draft-requirements` 要求先探测 `slreq.new` 决定 `.slreqx` 或 `.yaml` 后端，门控不通过禁止进入建模阶段。
4. **分步 Workflow（确定性操作链）**：把复杂工程分解为编号步骤并写明每一步该调用哪个 MCP 工具、如何处理异常（如 `status: partial`）。
5. **Guardrails（三栏护栏：Always / Ask First / Never）**：把资深 Simulink 工程师踩过的坑写成硬约束（如绝不凭模块名拼路径、绝不跑 `StopTime=inf`、连续环绝不用 `Memory` 块、绝不绕过 `model_edit` 直接 `add_block`）。
6. **Review Gate（完工验收清单）**：交付前必须自检的客观检查项（`model_check` 零 error、所有 `#ref` 已解析、Stateflow Lint 通过等）。

### 2. 核心结构化提示词模板示例

#### (a) 需求生成提示词范式：EARS 六大句式（`simulink-draft-requirements`）
要求 AI 绝不复述框图实现（如“Gain 块乘以 2.5”），而必须用行为意图 + EARS 模板 + `变量名 (解析数值)` 表达：
- **Ubiquitous（通用不变式）**：`The <system> shall <response>.`
- **Event-driven（事件触发/进入状态）**：`When <trigger>, the <system> shall <response>.`
- **State-driven（处于状态期间持续行为）**：`While <state>, the <system> shall <response>.`
- **Unwanted behavior（异常/安全限幅）**：`If <condition>, then the <system> shall <response>.`
- **Optional feature（变体/可选特性）**：`Where <feature>, the <system> shall <response>.`
- **Combined（复合）**：`While <state>, when <trigger>, the <system> shall <response>.`

#### (b) 行为测试规格模板：TOML + Gherkin 方言（`simulink-test-model` / `model_test`）
```gherkin
# --- front-matter:toml ---
model = "StabilityControlSystem.slx"
component = "StabilityControlSystem/StabilityController"
[inputs]
YawRateErr = "YawRateError"
Enable = "Enable"
[outputs]
Moment = "ControlMomentOut"
# --- end front-matter ---

Feature: Yaw rate stabilization control
  Verify proportional-integral yaw moment response and saturation limits.

Scenario: Positive yaw error produces corrective moment
  Given inputs
    * YawRateErr = step(0 -> 0.2 @ 0.5s)
    * Enable = const(1)
  When simulate for 5s in Normal mode
  Then outputs
    * PositiveResponse: Moment > 0 when t > 0.6s
    * BoundedMoment: Moment == [-5000 .. 5000]
```

#### (c) Simscape 物理连线与初始目标变量提示词规范（`simulink-build-model/references/simscape.md`）
- 物理端口强制使用双向 `<->`（而非信号单向 `->`）：`{"op":"connect","target":"blk_X.RConn1 <-> blk_Y.LConn1"}`；
- 物理重连必须先 `disconnect` 再 `connect`（因为连接已有保守端口只会增加并联支路，不会覆盖）；
- 设置 Simscape 初始目标变量必须成组配置三件套：`<var>` + `<var>_specify: "on"` + `<var>_priority: "High"`。

---

## 三、MathWorks 官方多轮工程任务提示词库（Agentic Task Explorer）

MathWorks 在 `simulink-agentic-toolkit/research-previews/agentic-task-explorer/examples/tasks/` 中随包发布了 **7 个覆盖完整 MBD 生命周期的官方多步提示词范例**（可直接作为产品演示、用户手册或跨软件评测提示词）：

### 阶段 1：理解与文档（Understand & Document）

#### `D01` — 模型理解、标定文档与形式化需求生成
- **Step 1（架构探索）**：
  > `Give me an overview of StabilityControlSystem.slx — what does this model do and how is it structured?`
  - *预期工具链*：`model_overview` → `model_read`
  - *纠偏提示词*：`Can you drill into the subsystems and explain the signal flow?`
- **Step 2（子系统算法钻取）**：
  > `Explain the StabilityController subsystem in detail — what algorithm does it implement?`
  - *预期工具链*：`model_read(scope=blk_13)` → `model_query_params` → `model_resolve_params`
  - *纠偏提示词*：`What are the actual numeric values for the PID gains?`
- **Step 3（面向标定工程师生成文档）**：
  > `Generate documentation for a calibration engineer. They need to understand the functional concepts and which parameters control what behavior, including tuning guidance.`
  - *纠偏提示词*：`Include the actual parameter values from the model and specific tuning recommendations.`
- **Step 4（跨子系统形式化需求生成与校验）**：
  > `Create formal requirements for how the system detects and corrects yaw instability — from sensing through to brake actuation. Use the generating requirements skill to create them in the appropriate format, and validate them.`
  - *预期流程*：加载 `simulink-draft-requirements` → 探测 Requirements Toolbox → 生成 `.slreqx`（含 block 追溯链接）或结构化 `.yaml` 并校验解析。

---

### 阶段 2：从零创建（Create）

#### `D02` — 规格驱动的被控对象建模与闭环验证（Spec-Driven Plant Creation）
- **Step 1（分析控制器接口并先出规格待审）**：
  > `I've been testing my stability controller open-loop and I want to close the loop with a vehicle dynamics model. I've never built a plant model — can you help me spec one out? I'm thinking a bicycle model would be appropriate. I want to review the spec before you start building.`
  - *预期流程*：加载 `generate-plant-model-specification` → 读控制器接口 → 输出 `u/w/y/z` 信号表与 Quick Mode 两份规格文档 → 停下来等待人工评审。
- **Step 2（审批后建模）**：
  > `Looks good. Build it.`
  - *预期流程*：加载 `simulink-build-model` → 用 `model_edit` 按规格中的执行器/动力学/传感器子系统分解建模型。
- **Step 3（开环自检 + 闭环集成仿真）**：
  > `Validate it and put it together with my controller to close the loop.`
  - *预期流程*：先跑阶跃转向开环校验，再将 Plant 与 Controller 连成闭环跑仿真。

---

### 阶段 3：修改与重构（Modify & Restructure）

#### `D03` — 需求驱动的原子多产物变更（模型 + 接口 + 测试联动更新）
- **Step 1（实现新需求并同步更新外围文件）**：
  > `A new requirement REQ_SCS_007 has been added to requirements: "The corrective yaw moment shall be derated as a function of vehicle speed using a calibratable 1-D lookup table. At low speeds (below 20 km/h), intervention authority shall be reduced to 30% to prevent uncomfortable jerking during parking maneuvers. At high speeds (above 200 km/h), authority shall be limited to 60% to avoid destabilizing overcorrection. Full authority (100%) applies in the range 60 to 160 km/h. A derating factor output shall indicate the current authority level." Implement this change in the model and update all peripheral files.`
  - *预期流程*：一次性原子更新 `.slx` 模型（新增 1-D LUT 与输出端口）+ `interface.json` + `mil_test.json`。

#### `D12` — 复杂模型可读性重构（先分析计划，后执行）
- **Step 1（只分析不修改）**：
  > `The given model shall be restructured for a better readability. Start by analyzing the model's structure and identifying the specific structural problems. Propose a restructuring strategy with rationale, but do not make changes yet.`
  - *设计技巧*：显式加上 `but do not make changes yet`，把“方案评审”与“结构重构”解耦，大幅提升可控性。
- **Step 2（执行高收益重构）**：
  > `Go ahead and execute the highest-impact changes from your proposed strategy.`

#### `D14` — 测试驱动的缺陷复现与最小化修复（TDD Bug Fix）
- **Step 1（先复现并定位根因，先不修）**：
  > `I'm seeing an issue with the brake torque distribution in StabilityControlSystemWithBugs. The control moment doesn't seem to be distributed correctly across the individual wheel brake torques. Can you reproduce the issue and root cause it?`
  - *预期流程*：`model_read` 追踪 `Mux4` 接线 → 发现对角 vs 侧向分配错误 → 用 `model_test` 写一个**失败的测试用例**证明 Bug 存在。
- **Step 2（最小化修复并回归测试）**：
  > `Fix it.`
  - *预期流程*：仅做最小改动（2 次 `disconnect` + 2 次 `connect` 对调线序）→ 自动重跑 `model_test` 验证通过。

---

### 阶段 4：验证与质量（Verify & Quality）

#### `D05` — 接口合规性比对与分步修复
- **Step 1（生成差异报告）**：
  > `Compare the interface of StabilityControlSystem.slx against interface.json. Report any mismatches between what the model has and what the interface definition specifies.`
- **Step 2（先改命名与对齐）**：
  > `Fix the model to match the interface definition. Start with the port naming — rename the existing ports to match the interface.json naming convention. Please align the ports vertically to match existing.`
- **Step 3（再补缺失端口）**：
  > `Now tackle the missing ports.`

#### `D07` — 清单驱动的综合模型评审（Agentic Model Review）
- **Step 1**：
  > `Inspect the provided Simulink model, its referenced requirements, and all verification artifacts against the inspection checklist in inspection_checklist.md. For each checklist item, determine whether any findings occur. Categorize findings by severity (Blocker, Major, Minor, Info) and provide evidence (model paths, requirement IDs, test case IDs). Recommend specific, actionable fixes.`

---

## 四、SimuVerity 学术基准的端到端盲测提示词结构（`public_spec.json`）

在 SimuVerity（101 题）评测基准中，给 AI Agent 的输入是单轮自包含的 `public_spec.json` 提示词（并且严格禁用 Bash/文件搜索工具，仅允许通过 `matlab` MCP Server 交互）。所有 101 个任务的提示词均包含 **5 大标准契约要素**：

1. **物理架构与防捷径声明**：明确要求包含哪些真实物理子系统/闭环（例如“通过有限阻力与顺应性的气道供气”“必须用真实电机-传动-液压柱塞路径，不得用预设波形或信号焊接替代”）。
2. **输入参数契约**：明确列出需要从工作区读取的变量名、标称值、允许覆盖范围与单位（例如 `patient_compliance` 标称 `0.025`，范围 `0.015–0.040 L/cmH2O`）。
3. **运行工况与性能/安全目标**：明确周期、目标值、安全红线与扰动恢复要求（如 20 bpm、1:2 I:E、5 cmH2O PEEP、$\le 35\text{ cmH}_2\text{O}$ 安全上限、1 秒气道梗阻恢复）。
4. **输出记录契约**：明确输出变量名、通道数、严格通道顺序与物理单位（如 `airway`: 3 通道 `[cmH2O, L/s, L]`；`circuit_flow`: 2 通道 `[L/s, L/s]`）。
5. **交付物路径契约**：要求在指定提交目录保存自包含 `.slx` 文件（如 `cand_XMED01.slx`）。

---

## 五、对自研建模软件（Behavior）设计 AI 辅助建模体系的直接借鉴

如果你正在评估或建设 **Behavior** 的 AI 辅助建模能力，MathWorks 这套体系提供了最成熟的蓝图，可以直接按 **4 层** 对标落地：

| 层级 | Simulink 官方方案 | Behavior 对应落地建议 |
|---|---|---|
| **1. MCP 工具层（精简闭环）** | 9 个声明式模型工具（`overview / read / query / resolve / edit / check / diagnostics / scan / test`）+ 自动布局 + 稳定 ID | 为 Behavior 设计 6–8 个核心 MCP 工具：层级概览、表达式化读取、带 `#ref` 链式操作与自动布局的声明式编辑、连通性静态检查、仿真执行与 CSV 导出、诊断日志读取 |
| **2. 模块库知识图谱（KB）** | `.satk/library-kg/`（Markdown 分类页 + 端口定义 + 参数表 + 人工策展） | 将 Behavior 内置组件库与行业组件库导出为结构化 Markdown/JSON 索引（含精确端口名、物理域、参数名、单位），避免大模型凭记忆瞎编组件名 |
| **3. Agent Skills（领域知识包）** | 59 个 Simulink Skills（6 段式结构：触发路由 + 负向边界 + 前置门控 + 工作流 + 护栏 + 验收清单） | 先沉淀 5–8 个高频核心 Skill：`build-model`、`simulate-model`、`spec-plant`、`spec-algorithm`、`test-model`、`diagnose-solver-error`、`draft-requirements` |
| **4. 评测与多轮提示词库** | Agentic Task Explorer（`D01`–`D14`）+ SimuVerity（101 题公开契约） | 用我们已导出的 **SimuVerity 101 题 `replay_baseline/` + `compare_behavior_baseline.py`** 测端到端物理建模能力，再参照 `D01`–`D14` 构建理解/改模/接口对齐/TDD 修 Bug 的多轮交互评测集 |
