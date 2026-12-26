# Simulink / MATLAB AI 辅助建模：MCP 工具与资源详细参考

本文档完整梳理 MathWorks 官方 MCP 生态提供的全部 **16 个 MCP 工具**（含 9 个 Simulink 专用扩展工具、5 个 MATLAB 核心工具、2 个 MATLAB 桌面交互扩展工具）、**2 个内置 MCP Resources** 以及 **模块库知识图谱（Library KB）机制**。

---

## 一、Simulink 专用 MCP 工具（9 个，来自 `simulink-agentic-toolkit/tools/tools.json`）

这 9 个工具通过 `matlab-mcp-server --extension-file=.../simulink-agentic-toolkit/tools/tools.json` 挂载到同一个 `matlab` MCP Server 中，构成 **“探索 → 读逻辑 → 查参数 → 改结构 → 查连接 → 读诊断 → 跑测试”** 完整闭环。

### 工具总览表

| # | 工具名称 | 读写属性 | 核心定位 | 典型耗时/特性 |
|---|---|---|---|---|
| 1 | `model_overview` | 只读、幂等 | 宏观架构视图（子系统层级、端口接口、顶层连线） | 首次接触模型必调 |
| 2 | `model_read` | 只读、幂等 | 微观逻辑与拓扑读取（表达式化输出 `y1 = @Gain(Kp) * u1(blk_5.y1)`） | 返回稳定 `blk_X` / `sf_X` ID |
| 3 | `model_query_params` | 只读、幂等 | 随机查询任意模块/信号/配置集参数（支持可选编译前/后查询） | 补足表达式未涵盖的属性 |
| 4 | `model_resolve_params` | 只读、幂等 | 跨作用域解析工作区变量数值（Base / Model / Mask / Data Dictionary） | 识别变量遮蔽（shadowing） |
| 5 | `model_edit` | **写/破坏性** | **核心建模工具**：单作用域内批量增删改连线、建子系统、配参数、自动布局 | 支持 SL / Simscape / Stateflow / System Composer |
| 6 | `model_check` | 只读、幂等 | 静态结构健康检查（未连端口、悬空信号线、Stateflow 编辑期 Lint） | 每次 `model_edit` 后必调 |
| 7 | `model_read_diagnostics` | 只读、幂等 | 读取 Diagnostic Viewer 最新阶段的 Error/Warning/Info（带 `blk_X` 与分页） | 不触发编译，纯读诊断 |
| 8 | `model_scan` | 只读、幂等 | 直接对磁盘 `.slx` 原始 XML 执行 RE2 正则检索（不加载模型） | 极快（<100 ms），返回 `blk_X` |
| 9 | `model_test` | 执行测试 | 基于自定义 TOML + Gherkin `.feature` 规格自动建 Harness 并执行行为测试 | 需 Simulink Test，支持 3s Draft 模式 |

---

### 1. `model_overview` — 宏观架构探索

- **功能**：返回模型的子系统层级树、接口列表及顶层信号连接。输出中常用 `[x | y/z]` 记号表示该节点包含 `x` 个模块、`y` 个输入端口、`z` 个输出端口。
- **必填参数**：
  - `model` (`string`)：模型文件名（如 `MyModel.slx`）或绝对路径（`.slx` / `.mdl`）
  - `scope` (`string`)：`'root'`（整模型）或指定子系统 ID（如 `'blk_10'`）
  - `detail` (`string`)：三级粒度：
    - `'tree'`：仅组件层级树（无端口与信号）
    - `'interfaces'`：层级树 + 各组件输入/输出端口名
    - `'full'`：层级树 + 端口名 + 顶层组件间信号连线

---

### 2. `model_read` — 模块拓扑与算法表达式读取

- **功能**：以高度压缩且语义无损的**表达式记号**返回指定作用域内的模块拓扑、连线和计算逻辑，大幅节省 LLM Token。
- **核心表达式记号**：
  - `uN(source)`：第 `N` 个输入端口及其来源（如 `u1(blk_5.y1)`）
  - `yN`：第 `N` 个输出端口
  - `@Param(value)`：模块参数的实际设定值（字面量直接给数值如 `@Gain(5000)`；变量引用如 `@Gain(Kp)` 需配合 `model_resolve_params` 查数值）
  - 示例：`y1 = @Gain(Kp) * u1(blk_5.y1)`
- **边界处理规则**：
  - Model Reference、Subsystem Reference、Library 块默认只展示接口不展开内部；
  - 带复杂 Mask（含参数/对话框/初始化脚本，而不仅有图标）的子系统在父级读取时不展开，显示 `MaskHidesBlocks: N`，需将其 `blk_X` 作为 `scope` 单独钻取；
  - 对 Simscape 模块同时返回 `physical_ports` 字段，给出每个物理端口的精确域映射。
- **必填参数**：
  - `model` (`string`)：模型名或绝对路径
  - `scope` (`string`)：`'root'` 或子系统/Chart ID（如 `'blk_16'`）
  - `depth` (`string`)：递归深度字符串：`'0'`（仅当前层）、`'1'`（向下一层）、`'inf'`（全层级）

---

### 3. `model_query_params` — 任意参数随机查询

- **功能**：补充 `model_read` 未展示的模块参数（采样时间、状态名、端口维度）、信号属性（`DataLogging`, `OutDataTypeStr`, `Min`, `Max`）以及模型配置（`Solver`, `StopTime`, `RelTol`, 代码生成选项）。
- **必填参数**：
  - `model` (`string`)：模型名或路径
  - `targets` (`string`)：JSON 数组字符串，支持 3 类目标：
    - 模块：`["blk_5"]`
    - 信号：`["blk_5.y1 -> blk_8.u1"]`
    - 配置集：`["config:ModelName"]`
  - `params` (`string`)：JSON 数组字符串，如 `'["Gain", "SampleTime"]'` 或 `'["all"]'`
  - `compile` (`string`)：`'true'` 或 `'false'`。仅在查询编译后参数（如 `CompiledPortWidths`）时设 `'true'`；若不确定默认 `'false'`，工具会在需要时返回 `PARAM_UNAVAILABLE` 提示。

---

### 4. `model_resolve_params` — 跨作用域变量求值

- **功能**：将 `model_read` 中出现的变量表达式（如 `"Kp"`, `"cfg.gains.Ki"`, `"TableData(1,:)"`）解析为实际数值。
- **搜索范围**：Base Workspace、Model Workspace、Mask Workspaces、Simulink Data Dictionaries。若存在同名遮蔽（shadowing），会按来源分组并列出各定义对应的使用模块（`users`）。
- **局限**：不支持算术表达式（`Kp+Ki`）、函数调用（`sqrt(2)`）或矩阵字面量（`[1 2 3]`）——这些需改用 `evaluate_matlab_code`。
- **必填参数**：
  - `model` (`string`)
  - `expressions` (`string`)：JSON 数组字符串，如 `'["Kp", "cfg.gains.Ki"]'`

---

### 5. `model_edit` — 统一建模与结构修改引擎（最核心）

- **功能**：在**单次调用、单个作用域**内执行一组有序的结构修改与参数配置操作，原生支持 **Simulink、Simscape、Stateflow、System Composer** 四大建模域，并集成**自动布局引擎（Autolayout）**与错误恢复。
- **必填参数**：
  - `model` (`string`)：模型名或路径
  - `scope` (`string`)：`'root'`、子系统 ID `'blk_5'` 或 Stateflow 作用域 `'sf_X'`（传入 Chart 的 `blk_X` 会自动识别为 Stateflow 域）
  - `operations` (`string`)：**必须为单行 JSON 数组（严禁包含换行符）**，按数组顺序依次执行（遇错继续并返回 `status: partial`）
  - `layout_mode` (`enum`: `'full'` | `'incremental'`)：
    - `'full'`：空作用域从零搭建，或配合 `operations: "[]"` 对整个作用域全局重排；
    - `'incremental'`：向已有模型增量添加模块，或配合 `layout` 操作仅重排指定块。

#### 支持的全部 8 种原子操作（`op`）

| `op` | JSON 格式 | 行为说明 |
|---|---|---|
| `add_block` | `{"op":"add_block","type":"Gain","ReferenceBlock?":"...","name?":"MyGain","ref?":"g1","params?":{"Gain":"2.0"},"position?":[...]}` | 添加模块或 Stateflow 元素（`State`, `Junction`, `Box`, `Data`, `Event`, `Message`, `StateflowFunction`, `EMFunction`, `TruthTable`）。标准块用显示名；自定义库/工具箱 KB 块同时传 `type` + `ReferenceBlock` |
| `connect` | `{"op":"connect","target":"...","params?":{...}}` | **Simulink 信号**：`"blk_X.y1 -> blk_Y.u1"`（覆盖目标端已有连线）；<br>**Simscape 物理口**：`"blk_X.RConn1 <-> blk_Y.LConn1"`（双向 `<->`，不会替换已有分支，而是新增并联分支）；<br>**Stateflow 转移**：无端口语法 `"#src -> #dst"` 或默认转移 `"? -> #dst"`，通过 `params` 设置 `LabelString` / `ExecutionOrder` |
| `disconnect` | `{"op":"disconnect","target":"..."}` | 断开信号连线；Simscape `"A <-> B"` 仅拆该支路，支持通配符 `"blk_X.LConn1 <-> ?"`；Stateflow 支持按转移 ID `"sf_50"`、端点对 `"sf_10 -> sf_11"` 或默认转移 `"? -> sf_10"` 断开 |
| `configure` | `{"op":"configure","target":"...","params":{...}}` | 配置模块参数（`blk_X`）、Stateflow 属性（`sf_X`）、信号属性（`blk_X.y1 -> blk_Y.u1`）、求解器配置（`config:ModelName`）或 Chart 属性（`chart:ModelName`，如 `{"ActionLanguage":"MATLAB"}`） |
| `delete` | `{"op":"delete","target":"blk_X"}` | 删除指定模块或元素 |
| `replace_block` | `{"op":"replace_block","target":"blk_X","type":"...","ref?":"...","params?":{...}}` | 替换模块类型，同时保留原模块名、位置与连接关系 |
| `create_subsystem` | `{"op":"create_subsystem","name":"Sub","ref?":"s1","interface":{"inputs":[...],"outputs":[...]}}` | 创建带接口端口的子系统，同次调用内可通过 `#s1.uN` / `#s1.yN` 直接接线 |
| `layout` | `{"op":"layout","targets":["blk_X",...]}` | 仅重排指定块并重新布线（配合 `layout_mode: "incremental"`），保持其余模块位置不动 |

#### 关键机制：`#ref` 单次调用内链式引用
在同一个 `operations` 数组中，新建块通过 `"ref": "g1"` 命名，后续操作直接用 `"#g1.u1"` 引用；响应的 `created` 映射表返回 `{"g1": "blk_42"}`，后续调用统一使用返回的真实 ID（`#ref` 仅在单次调用内有效）。

---

### 6. `model_check` — 静态结构与 Stateflow 编辑期检查

- **功能**：在编译仿真前快速发现结构性缺陷，返回带严重级别（`error` / `warning`）和 `blk_X` ID 的问题列表。
- **必填参数**：
  - `model` (`string`)
  - `scope` (`string`)：`'root'` 或子系统/Chart 的 `blk_X`
  - `checks` (`string`)：JSON 数组，支持 `'["all"]'` 或子集：
    - `unconnected_ports`：未连接输入/输出端口
    - `unconnected_lines`：缺失源或目标的悬空信号线
    - `stateflow_lint`：Stateflow Chart / State Transition Table 编辑期静态检查（缺少默认转移、不可达状态、冲突转移等）

---

### 7. `model_read_diagnostics` — 结构化诊断日志读取

- **功能**：从 Diagnostic Viewer 读取最近一次更新框图、编译、仿真或代码生成产生的错误/警告/信息，将报错来源统一映射为与 `model_read` 一致的 `blk_X` ID，并支持分页与 Token 预算控制。
- **注意**：本工具**从不触发**编译或仿真；返回为空仅说明没有匹配过滤器的历史诊断，不代表模型无错。
- **必填参数**（共 9 项）：
  - `model`, `severity` (`'all'|'error'|'warning'|'info'` 或 JSON 数组), `scope`, `message_id`（如 `'Simulink:Engine:SolverConsecutiveZCNum'`）, `detail` (`'full'|'summary'`), `sort_by` (`'severity'|'message_id'|'block_path'`), `limit` (`'1'`–`'200'`, 默认 `'50'`), `offset` (`'0'`), `token_limit` (默认 `'25000'`)。

---

### 8. `model_scan` — 磁盘 `.slx` 极速正则检索

- **功能**：不加载模型，直接对磁盘上已保存的 `.slx` 内部原始未转义 XML（模块、参数、Stateflow XML，自动过滤配置集和元数据）执行 Go RE2 正则搜索，耗时 **< 100 ms**，直接返回可用于 `model_edit` 的 `blk_X` ID。
- **明确适用 vs 禁用边界**：
  - **适用**：按名查特定块（`"PID.*Controller"`）、查引用了某工作区变量的块（`"Kp"`）、查被注释块（`"Commented"`）。
  - **禁用**：探索模型层级/接口/连线/算法逻辑时禁用（应使用 `model_overview` / `model_read`）。
- **限制**：仅读磁盘已保存状态；若内存中有未保存修改会返回 `MODEL_LOCKED`（需先保存或在编辑前扫描）。
- **必填参数**：`model`, `command` (`"grep"`), `pattern` (Go RE2 正则，如 `'<P Name="Gain">'`, `'(?i)pid'`)。

---

### 9. `model_test` — TOML + Gherkin 行为测试引擎

- **功能**：读取自定义方言的 `.feature` 行为测试文件，自动创建测试 Harness、激励与断言，运行并返回 pytest 风格通过/失败报告（依赖 **Simulink Test**，覆盖率收集依赖 **Simulink Coverage**）。
- **必填参数**：
  - `model` (`string`)
  - `gherkin_file` (`string`)：`.feature` 文件路径（必须包含 `# --- front-matter:toml ---` 头与自定义 Given/When/Then 步骤语法，见文档 `03`）
  - `scenarios` (`string`)：JSON 数组指定要跑的场景名，`'[]'` 表示全部运行
  - `verbose` (`'true'|'false'`)：失败时是否附带信号轨迹
  - `draft_mode` (`'true'|'false'`)：`true` 时跳过主模型编译使用轻量 Harness（**~3 秒 vs ~60 秒**），适合快速开发测试；若因非 double/Bus/向量类型报错再切 `false` 做全编译校验
  - `coverage` (`'none'|'decision'`)：是否收集决策覆盖率

---

## 二、MATLAB 核心 MCP 工具（5 个，来自 `matlab-mcp-server v0.18.0`）

| # | 工具名称 | 必填参数 | 可选参数 | 功能与关键注意事项 |
|---|---|---|---|---|
| 10 | `detect_matlab_toolboxes` | 无 | 无 | 返回本机已安装的 MATLAB 版本与全部工具箱列表及版本号 |
| 11 | `check_matlab_code` | `script_path` | 无 | 调用 MATLAB 内置 Code Analyzer（`checkcode`）对 `.m` 文件做静态检查（语法、潜在 Bug、弃用函数、性能与风格警告） |
| 12 | `evaluate_matlab_code` | `code` | `project_path` | 在当前 MATLAB 会话执行任意内联 MATLAB 代码并返回命令行输出；可指定 `project_path` 切换工作目录。<br>**严禁调用 `restoredefaultpath`**（会移除 MCP 通信函数导致会话永久断开） |
| 13 | `run_matlab_file` | `script_path` | 无 | 执行指定 `.m` 脚本（自动将工作目录切到脚本所在文件夹）并捕获输出 |
| 14 | `run_matlab_test_file` | `script_path` | 无 | 使用 MATLAB 内置 `runtests` 执行符合 `matlab.unittest` 规范的测试文件并返回详细测试结果 |

---

## 三、MATLAB 桌面实时交互工具（2 个，来自 `matlab-agentic-toolkit` 扩展）

这两个工具通过 `toolkits/matlab-agentic-toolkit/tools-catalog/matlab-core/tools.json` 挂载（需在 MCP 配置中加载该扩展），用于让 AI 感知并操控用户正在打开的 MATLAB 桌面状态：

| # | 工具名称 | 必填参数 | 功能与安全机制 |
|---|---|---|---|
| 15 | `read_matlab_desktop` | `target`, `properties` | 读取 MATLAB 桌面**实时内存状态**（而非磁盘文件）：已打开的 Editor 文档及**未保存编辑**、当前鼠标选中文本（`selectedText`）、面板布局（`workspace`, `editor`, `sidebar`, `toolstrip`, `documentGrid`）。`target=""` 返回可寻址目录（Catalog）；单文档寻址格式为 `editor:/abs/path/file.m` |
| 16 | `control_matlab_desktop` | `target`, `operation`（单行 JSON `{"op":..., "args":{...}}`） | 操控 MATLAB 桌面：打开/新建/编辑/保存/关闭 Editor 文档、移动光标（`goto_line`）、重排面板与图窗。对破坏性操作（`set_document_text`, `save`, `close` 等）内置防误删护栏：若缓冲区 `modified=true` 或为 Live Script 富文本，默认拒绝覆盖，需显式传入 `discardChanges`/`discardRichText` |

> 注：如果安装了 Polyspace，另有一个独立二进制 `polyspace-mcp-server`（来自 `polyspace-agentic-toolkit`），提供 Bug Finder / Code Prover / Polyspace as You Code / Polyspace Test 专用静态分析与形式化验证工具。

---

## 四、内置 MCP Resources（2 个，只读规范文档）

`matlab-mcp-server` 通过 MCP `resources/read` 协议直接向 Agent 暴露 2 份官方编码规范：

1. **`guidelines://coding`（`matlab_coding_guidelines`）**：MathWorks 官方 MATLAB 编码规范（命名、格式、注释、向量化/预分配性能优化、错误处理与可维护性）。
2. **`guidelines://plain-text-live-code`（`plain_text_live_code_guidelines`）**：MATLAB R2025a+ 纯文本 Live Script（`.m` 格式）生成规范——规定使用 `%[text]` 书写 Markdown 文档、`%%` 分节、`$...$` LaTeX 公式（双反斜杠）、列表末尾反斜杠 `\`、末尾 `%[appendix]` 元数据块等，使其天然适配 Git 版本控制与 AI 辅助开发。

---

## 五、模块库知识图谱（OKF Library Knowledge Base）配置机制

为了让 AI 在调用 `model_edit` 时能准确选出**用户企业自定义模块库**和**特定工具箱模块**（而非只用基础 Simulink 块或凭记忆编造模块路径），SATK 在 MATLAB 侧提供 `satk.Configuration` API，在 `.satk/library-kg/` 下生成 Markdown 知识图谱（OKF 格式）：

- **启用工具箱知识库**：`satk.Configuration.setToolboxes('all' | {'Simscape', 'Aerospace Blockset'} | 'none', Mode="replace"|"add"|"remove")`
- **注册自定义库**：`satk.Configuration.setCustomLibraries("C:\path\to\customLibs", GenerateKB=true, Location="project")`
- **人工策展（Curation）API**（持久化到 `.satk/library-curation.json`，重建不丢失）：
  - `satk.Configuration.listBlocks(Library=..., Category=...)`
  - `satk.Configuration.setBlockDescription(blockName, desc)`
  - `satk.Configuration.setBlockCategory(blockNames, category)`
  - `satk.Configuration.pack()`（打包分享 KB）
- **模型构建前强校验**：`library.settingsLookup()` 返回 `found`, `enabled`, `gatePass`, `kgIndexPath`, `policyPath`，供 `simulink-build-model` 的阻塞门控调用。
