# Simulink / MATLAB AI 辅助建模：Agent Skills 全量目录与核心工作流拆解

MathWorks 官方 Agentic Toolkit 在本机共内置了 **240 个结构化 Agent Skills**：
- **`simulink-agentic-toolkit`（SATK-2026.12.c）**：**59 个** Simulink / MBD / Simscape / Stateflow / System Composer / V&V / 代码生成 Skills（**重点**）
- **`matlab-agentic-toolkit`（MATK-2026.12.b）**：**162 个** 跨 24 大领域的 MATLAB Skills
- **`polyspace-agentic-toolkit`（v2026.11.05）**：**19 个** 嵌入式代码静态分析、形式化证明与单元测试 Skills

每个 Skill 目录采用统一标准结构：
```text
<skill-name>/
├── SKILL.md          # YAML 元数据（name/description/version）+ 触发边界 + 分步工作流 + Guardrails + Review Gate
├── manifest.yaml     # 依赖的 MathWorks 产品列表（requires-products）与版本约束
├── references/       # 深度领域参考手册（API Cookbook、排错路径、约束清单，部分 Skill 多达 28 份）
├── assets/           # 标准化模板（规格文档模板、测试计划模板、YAML/Gherkin 示例）
└── scripts/          # 可选辅助 MATLAB 包（如 simscape.agentic 诊断包、test_create 封装脚本）
```

---

## 一、`simulink-agentic-toolkit` 全部 59 个 Simulink Skills 全量清单（15 大分组）

### 1. Model-Based Design Core（MBD 核心，12 个）
| Skill 名称 | 核心能力与适用场景 |
|---|---|
| `simulink-build-model` | **核心建/改模技能**：使用 `model_edit` 构建/修改 Simulink、Simscape、Stateflow、System Composer 模型；含自定义库阻塞门控、命名规范、`#ref` 链式操作与域专属规则 |
| `simulink-simulate-model` | 非破坏性仿真配置：使用 `Simulink.SimulationInput` 覆盖变量/模块参数、`Dataset` 外部输入、`FastRestart`、`parsim` 批量并行仿真与 `logsout` 读取 |
| `generate-mbd-algorithm-specification` | 控制器/估计算法/状态机/诊断逻辑的 MBD 规格文档生成（支持 Quick 2 文档 / Full 4 文档模式：System / Architecture / Implementation Plan / Test Plan） |
| `generate-plant-model-specification` | 闭环仿真被控对象（Plant）规格生成：基于 `u/w/y/z` 信号分类、证据驱动保真度决策、物理域分解与三级验证计划 |
| `simulink-draft-requirements` | 从 Simulink 模型反向生成符合 **EARS 句式**的需求草稿，优先生成带追溯链接的 Requirements Toolbox `.slreqx`，无工具箱时降级为结构化 `.yaml` |
| `simulink-arrange-model-layout` | 整理/美化/重排 Simulink 框图布局，支持增量重排指定块、子系统分组与展开 |
| `stateflow-apply-layout` | 整理 Stateflow 状态图、子图与原子子图布局（支持 `full` / `incremental` / 按 subviewer 排布） |
| `simulink-setup-custom-libraries` | 注册并索引用户自定义 Simulink 模块库，生成 OKF 知识图谱使 AI 优先选用企业自有模块 |
| `simulink-curate-library-knowledge-graph` | 策展模块库知识图谱：完善模块描述、调整分类以提高 AI 选块准确率 |
| `simulink-manage-project` | 管理 Simulink 关联的 MATLAB Project（路径管理、文件注册、标签与版本控制配置） |
| `simulink-sanitize-model` | 模型脱敏与匿名化打包（剥离专有内容、匿名化名称并输出自包含分享包） |
| `simulink-file-toolkit-bug-report` | 基于当前会话上下文自动采集环境、复现步骤与错误日志，生成标准工具包 Bug 报告 |

### 2. Verification, Validation, and Test（V&V 验证与测试，10 个）
| Skill 名称 | 核心能力与适用场景 | 依赖工具箱 |
|---|---|---|
| `simulink-test-model` | **双轨测试技能**：快速迭代用 `model_test`（TOML+Gherkin，3s Draft）；正式 V&V 用 Simulink Test API（`.mldatx` 持久化 + `.slreqx` 需求追溯） | Simulink Test（+ Requirements / Coverage） |
| `simulink-author-test-inputs` | 为 Simulink Test 用例编写输入激励（常值、阶跃/斜坡/正弦/扫频/脉冲/噪声、分段工况、CSV 导入、响应式 Test Sequence）并映射验证可达性 | Simulink Test |
| `model-advisor-check-model-compliance` | 对照 MISRA、MAB、JMAAB、ISO 26262、DO-178C、AUTOSAR、SLCI 等行业标准执行 Model Advisor 检查并结合 AI 审查不可机检条目 | Simulink Check |
| `model-advisor-author-check` | 编写或升级自定义 Model Advisor 规则检查（DetailStyle 回调、编辑期检查、自动修复、资质测试） | Simulink Check |
| `design-verifier-resolve-design-errors` | 运行 SLDV 设计错误检测（除零、溢出、死逻辑、数组越界），做级联根因分析并提出排序修复方案 | Simulink Design Verifier + Simulink Check |
| `design-verifier-fix-incompatibility` | 诊断并修复模型与 SLDV 不兼容项，在副本上修复并验证一致性 | Simulink Design Verifier |
| `simulink-explain-missing-coverage` | 解释覆盖率（Decision/Condition/MCDC/边界）缺失原因：用 SLDV 区分死逻辑与可达未测逻辑，用 Model Slicer 追溯可控输入 | Simulink Coverage + SLDV + Simulink Check |
| `simulink-collect-metrics` | 通过 `metric.Engine` API 收集模型设计质量（可维护性、复杂度、架构）与测试完备性（单测/SIL/PIL/覆盖率）指标 | Simulink Check |
| `fault-analyzer-inject-fault` | 向 Simulink / Simscape / System Composer 信号注入故障（卡死、噪声、增益漂移等）用于鲁棒性与安全验证 | Simulink Fault Analyzer |
| `fault-analyzer-manage-safety-analysis` | 在 Safety Analysis Manager 中创建并管理 FMEA / FHA / HARA 电子表格与故障树（FTA） | Simulink Fault Analyzer |

### 3. Code Generation（代码生成与检视，9 个）
| Skill 名称 | 核心能力 | 依赖工具箱 |
|---|---|---|
| `simulink-configure-model-for-code-generation` | 配置 ERT / GRT / AUTOSAR 代码生成目标、硬件参数与 MISRA 合规设置 | Embedded Coder / Simulink Coder |
| `simulink-configure-code-interfaces` | 配置数据接口（存储类/数据对象）与服务接口（Code Mapping、Coder Dictionary、函数原型） | Embedded Coder |
| `simulink-optimize-embedded-code` | 面向运行时间、RAM、ROM、栈占用与 MISRA 合规优化生成代码 | Embedded Coder |
| `simulink-convert-to-single-precision` | 将双精度模型/子系统转换为单精度 | Fixed-Point Designer |
| `simulink-author-classic-autosar-swc` | 编写、修改和验证 Classic AUTOSAR SWC（`autosar.api`、Runnables、端口、IRV、BSW、ARXML 往返） | AUTOSAR Blockset + Embedded Coder |
| `simulink-customize-a2l` | 定制 Simulink 生成的 A2L 标定文件 | Embedded Coder |
| `simulink-code-inspector-check-compatibility` | 检查并修复模型与 SLCI（Simulink Code Inspector）的兼容性约束（内置 28 份约束参考文档） | Simulink Code Inspector |
| `simulink-code-inspector-trace-inspection-failure` | 将 SLCI 代码检视失败行追溯至根因配置或已知限制 | Simulink Code Inspector |
| `simulink-code-inspector-reduce-model` | 将 SLCI 失败模型自动约简为可编译的最小复现模型 | Simulink Code Inspector |

### 4. Simulink Simulation（仿真工作流，4 个）
| Skill 名称 | 核心能力 |
|---|---|
| `simulink-author-input-signals` | 用 `createInputDataset` 从零合成带完整元数据的输入激励数据集 |
| `simulink-create-data-inspector-run` | 将 MAT/CSV/Excel/工作区变量或仿真结果导入 Simulation Data Inspector（SDI） |
| `simulink-check-rapid-accelerator-compatibility` | 静态分析 Rapid Accelerator 兼容问题，按 `BLOCKER/WARNING` 分级报告 |
| `simulink-run-parallel-simulations` | 使用 `parsim`、`batchsim`、`DesignStudy` 执行参数扫描与蒙特卡洛并行仿真 |

### 5. Real-Time Simulation and Testing（实时仿真与 HIL，4 个）
| Skill 名称 | 核心能力（依赖 Simulink Real-Time） |
|---|---|
| `simulink-configure-real-time-model` | 配置 SLRT 目标文件、定步长求解器与实时编译选项 |
| `simulink-configure-real-time-target` | 管理实时目标机（凭据、网络、TLS、启动应用、重启与连接诊断） |
| `simulink-run-real-time-application` | 编译部署运行监控调参：`slbuild`、`load`/`start`/`stop`、激励、录波与导入 |
| `simulink-instrument-real-time-application` | 用 `slrealtime.Instrument` 配置信号采集、流式徽章与 `generateScript` 持久化 |

### 6. Model-Based System Engineering（MBSE 架构与变体，3 个）
| Skill 名称 | 核心能力 |
|---|---|
| `system-composer-build-architecture-model` | 构建多层系统架构模型（组件、接口、分配、构造型、需求追溯；需 System Composer） |
| `system-composer-author-software-architecture` | 构建软件架构模型（函数、接口与行为模型绑定；需 System Composer） |
| `simulink-manage-variant-configurations` | 探索、创建、验证和激活 Simulink Variant Configurations |

### 7. Simulink Modeling（异构代码与数据字典集成，3 个）
| Skill 名称 | 核心能力 |
|---|---|
| `simulink-configure-c-function-block` | 用 `SymbolSpec` API 编程配置 C Function 模块集成遗留/自定义 C/C++ 代码 |
| `simulink-integrate-python-code` | 使用 R2025a+ Python Code 模块将通用 Python 函数/类/库集成到 Simulink |
| `simulink-import-data-into-data-dictionary` | 将 JSON/Excel/CSV/XML 数据引导映射并导入 Simulink Data Dictionary（SLDD） |

### 8. Control Systems（控制系统，3 个）
| Skill 名称 | 核心能力 |
|---|---|
| `simulink-linearize-model` | 模型线性化提取 LTI / LPV 状态空间模型（需 Simulink Control Design） |
| `simulink-estimate-frequency-response` | 基于仿真的频率响应估计（需 Simulink Control Design） |
| `simulink-design-motor-control` | 电机控制实现：PMSM/BLDC/感应/SynRM 电机的 FOC、无感、六步换相与弱磁控制（需 Motor Control Blockset） |

### 9. Physical Modeling（Simscape 物理建模，2 个）
| Skill 名称 | 核心能力 |
|---|---|
| `simscape-diagnose-simulation-error` | **内置专用诊断包 `simscape.agentic`**：按“模式抖振 → 不连续输入 → t=0 指标约简 → 刚性/寄生参数”决策树分流诊断 Simscape 最小步长/初始化失败错误 |
| `simscape-write-language-code` | 编写与验证 Simscape Language（`.ssc`）自定义组件、物理域或函数 |

### 10. Simulink Block and Blockset Authoring（模块与封装开发，2 个）
| Skill 名称 | 核心能力 |
|---|---|
| `simulink-author-audit-mask` | 创建、修改、审计和调试模块 Mask（参数/自定义表/布局/回调/自修改与变体 Mask） |
| `simulink-create-block-icon` | 用推荐 IconEditor 规范编程创建动态 SVG 模块图标（含可见性条件、实时文本与公式） |

### 11–15. 其余 5 个垂直领域分组（共 7 个）
- **Code Verification (3)**：
  - `polyspace-analyze-generated-code`：对 Simulink 生成的 C/C++ 代码执行 Polyspace Bug Finder / Code Prover 分析，并将缺陷追溯回源 Simulink 模块
  - `polyspace-review-generated-code-findings`：只读审查与优先级排序现有生成代码的 Polyspace 结果（缺陷、MISRA/CERT/CWE/AUTOSAR 违规、Code Prover 红/橙/灰检查），追溯到具体模块并建议“修复 vs 豁免”决策或对比两次运行
  - `polyspace-justify-generated-code-findings`：将生成代码的审查豁免结论（`Justified` / `Not a defect` 及理由）以 Polyspace 注解写入源模块或模型关联结果数据库（**严禁直接修改生成代码**，避免重新生成覆盖）
- **Simulink Environment Fundamentals (1)**：`simulink-find-example-model`（调用 `invokeModelFinder` 检索并打开 MathWorks 内置示例模型）
- **Signal Processing (1)**：`simulink-build-streaming-dsp-model`（构建帧级流式 DSP 模型：帧配置、可调滤波器、多速率缓冲）
- **Aerospace (1)**：`simulink-compose-multi-vehicle-system`（多飞行器/无人机编队协同仿真与 `Aero.trajectory` 航迹规划）
- **RF and Mixed-Signal (1)**：`simulink-model-rf-system`（RF Blockset 电路包络与理想基带建模、EVM/ACLR/BER 仿真）

*(全量核对：12 + 10 + 9 + 4 + 4 + 3 + 3 + 3 + 2 + 2 + 3 + 1 + 1 + 1 + 1 = **59 个**，与本机 `simulink-agentic-toolkit/skills-catalog/` 下全部 `SKILL.md` 一一对应。)*

---

## 二、核心 Simulink 建模 Skill 内部工作流深度拆解

### 1. `simulink-build-model` 的 7 步强规范流
1. **阻塞门控（Step 0）**：静默调用 `library.settingsLookup()`；若配置了自定义库但未建 KB（`gatePass=false`），必须先调 `simulink-setup-custom-libraries`，**门控不过禁止任何读/改操作**。
2. **知识图谱查块（Step 1）**：先查 `.satk/library-kg/index.md` 与分类页，确定 `type` 和 `ReferenceBlock`。
3. **先读后改（Step 2）**：调用 `model_read` 获取当前作用域全部 `blk_X` ID。
4. **规划数据流（Step 3）**：勾勒 `输入 → 运算 → 输出` 映射。
5. **单域批量编辑（Step 4）**：调用 `model_edit`（单次仅限一个作用域/一个域；SL 与 SF 混合编辑拆两步；严禁用 `evaluate_matlab_code` + `add_block` 绕过 `model_edit`；新作用域 `layout_mode="full"`，增量修改用 `"incremental"`）。
6. **回读确认（Step 5）**：再调 `model_read` 确认拓扑符合意图（若返回 `status: partial` 必须立刻回读并检查）。
7. **连通性与 Lint 审查门控（Step 6）**：调 `model_check`（无 `error` 级未连口/悬空线/Stateflow Lint 报错才算通过）。

### 2. `generate-plant-model-specification` & `generate-mbd-algorithm-specification` 的规格驱动流程
- **文档规模自适应**：状态数 `<5`、单速率、无强非线性、单人/单 Agent 实现 $\to$ **Quick Mode（2 份文档）**；否则 **Full Mode（4 份文档）**：`<name>-system.md`、`<name>-architecture.md`、`<name>-implementation-plan.md`、`<name>-test-plan.md`。
- **强制信号分类（Plant）**：所有边界信号必须归类为 **`u`**（控制器指令）、**`w`**（外部扰动）、**`y`**（带传感器效应的反馈测量）、**`z`**（调试真值）。
- **Phase 0 接口冻结**：先冻结所有接口端口、单位、符号约定与存根（Stub），才允许并行开发子系统。
- **硬性工程护栏**：
  - 严禁在连续时间路径中用 `Memory` 块破除代数环（离散用 `Unit Delay`，连续用小时间常数 `Transfer Fcn`）；
  - 严禁不定义积分器抗饱和（Anti-windup）与模式无扰切换（Bumpless Transfer）就实现控制器；
  - 严禁建模“没有验证证据可校验”的过度保真动力学。

### 3. `simulink-test-model` 的双轨验证与防挂死护栏
- **核心防挂死规则**：调用任何测试前必须用 `model_query_params` 检查 `StopTime`；若为 `inf` 或未设，**必须强制覆盖为有限时长（如 2–30 s）**，否则会永久挂死共享 MATLAB 会话。
- **快速验证路径（Gherkin）**：`draft_mode='true'`（~3 秒轻量验证语法与逻辑） $\to$ `draft_mode='false'`（全编译验证总线/数据类型/维度） $\to$ `coverage='decision'` 补齐分支测试。
- **正式 V&V 路径（Simulink Test API）**：`提出测试计划 → 工程师审批 → test_create → 提出配置计划 → 工程师审批 → test_edit → test_run`。

### 4. `simscape-diagnose-simulation-error` 的 4 分支排错决策树
1. 报错含 `"Event iteration failed to converge"` $\to$ **模式抖振（Mode Chattering）**，需审查组件模式切换滞回逻辑；
2. 报错在事件时刻出现 `"min step size"` 或仿真中途 `"transient initialization failed"` $\to$ 走 **不连续输入排错路径**（给 `Simulink-PS Converter` 启用输入滤波或平滑跳变）；
3. 报错在 `t=0` 出现初始化失败或 `"cannot solve for one or more variables"` $\to$ 走 **DAE 指标约简路径**（检查约束冲突与初始目标优先级 `_priority`）；
4. 报错含 `"high stiffness"` 或非事件相关 `"min step size"` $\to$ 走 **刚性排查路径**（调用 `simscape.agentic.statistics_viewer_run` 定位最刚性方程及寄生参数）。

---

## 三、配套 `matlab-agentic-toolkit`（162 个）与 `polyspace-agentic-toolkit`（19 个）全景索引

### A. `matlab-agentic-toolkit` 24 大领域分组（共 162 个 Skills）

| 领域分组 | 数量 | 代表性 Skills |
|---|---:|---|
| **RF and Mixed Signal** | 21 | `matlab-model-rf`, `matlab-model-ams-systems`, `matlab-model-serdes-systems`, `matlab-design-antenna`, `matlab-design-pcb-filter`, `matlab-analyze-em` |
| **Test and Measurement** | 14 | `matlab-build-industrial-hmi`, `matlab-use-vehicle-network`, `matlab-import-export-vehicle-data`, `matlab-use-opcua-client`, `matlab-connect-arduino` |
| **Wireless Communications** | 13 | `matlab-generate-5g-waveform`, `matlab-generate-wlan-waveform`, `matlab-design-ofdm-system`, `matlab-simulate-6g-system`, `matlab-simulate-wireless-network` |
| **Signal Processing** | 12 | `matlab-design-digital-filter`, `matlab-design-adaptive-filter`, `matlab-analyze-spectrum`, `matlab-analyze-time-frequency-content`, `matlab-design-dsphdl-ddc` |
| **MATLAB Software Development** | 11 | `matlab-write-tests`, `matlab-run-tests`, `matlab-optimize-performance`, `matlab-optimize-memory`, `matlab-modernize-code`, `matlab-package-toolbox` |
| **AI and Statistics** | 10 | `matlab-train-network`, `matlab-import-external-ai-model`, `matlab-deploy-embedded-ai`, `matlab-classify-tabular-data`, `matlab-use-experiment-manager` |
| **Image Processing & CV** | 10 | `matlab-process-images`, `matlab-register-point-clouds`, `matlab-display-volume`, `matlab-use-visual-inspection`, `matlab-model-optics` |
| **Automotive** | 9 | `matlab-cosimulate-sumo-simulink`, `matlab-fit-tire-model`, `matlab-use-scenario-builder`, `matlab-use-ncap-protocol`, `roadrunner-author-scenario`, `roadrunner-simulate-scenario` |
| **MATLAB Core** | 6 | `matlab-read-documentation`, `matlab-debug-code`, `matlab-review-code`, `matlab-create-live-script`, `matlab-list-products`, `matlab-install-products` |
| **Radar** | 6 | `matlab-design-radar`, `matlab-design-radar-waveform`, `matlab-simulate-radar-detections`, `matlab-import-tracking-data` |
| **Robotics & Autonomous Systems** | 6 | `matlab-model-robot-kinematics`, `matlab-plan-robot-motion`, `matlab-fuse-inertial-sensors`, `matlab-create-uav-scenario`, `matlab-connect-mavlink` |
| **Code Generation** | 5 | `matlab-generate-code`, `matlab-deploy-embedded-code`, `matlab-deploy-ai-model`, `matlab-optimize-gpu-codegen`, `matlab-review-fi-object-code` |
| **Computational Biology** | 5 | `simbiology-build-model`, `simbiology-simulate-model`, `simbiology-fit-model`, `matlab-analyze-bioinformatics-data` |
| **Computational Finance** | 5 | `matlab-optimize-portfolio`, `matlab-price-instrument`, `matlab-specify-ssm`, `matlab-access-datafeed` |
| **Parallel Computing** | 5 | `matlab-diagnose-parfor`, `matlab-setup-gpu`, `matlab-use-thread-pool`, `matlab-discover-clusters` |
| **Data Import & Analysis** | 4 | `matlab-analyze-data`, `matlab-import-export-data`, `matlab-choose-big-data-solution`, `matlab-secure-credentials` |
| **Reporting & Database** | 4 | `matlab-generate-report`, `matlab-use-database`, `matlab-use-duckdb`, `matlab-connect-databricks` |
| **App Building** | 3 | `matlab-build-app`, `matlab-build-chart`, `matlab-apply-theme` |
| **Control Systems** | 3 | `matlab-identify-linear-system`, `matlab-extract-battery-features`, `matlab-extract-rotating-machinery-features` |
| **External Language Interfaces** | 3 | `matlab-call-python`, `matlab-configure-java`, `matlab-upgrade-mex-ic` |
| **Math and Optimization** | 3 | `matlab-solve-optimization`, `matlab-solve-pde`, `matlab-use-symbolic-math` |
| **Aerospace** | 2 | `matlab-compute-aerospace-environment`, `matlab-convert-aerospace-coordinates` |
| **Cloud / Programming** | 2 | `matlab-share-content`, `matlab-validate-function-arguments` |

### B. `polyspace-agentic-toolkit` 6 大分组（共 19 个 Skills）
- **核心配置 (`polyspace-core`, 3)**：`resolve-polyspace-root`, `polyspace-configure-build-options`, `polyspace-documentation-entry-points`
- **静态分析共享 (`polyspace-static-core`, 8)**：`polyspace-configure-checkers`, `polyspace-review-findings`, `polyspace-fix-findings`, `polyspace-justify-in-code`, `polyspace-justify-in-database`, `polyspace-query-justification-catalog`, `polyspace-find-checker-documentation`, `polyspace-find-option-documentation`
- **产品执行 (5)**：`run-polyspace-as-you-code-analysis`, `run-polyspace-bug-finder-analysis`, `run-polyspace-code-prover-analysis`, `review-polyspace-code-prover-results`, `triage-orange-checks`
- **单元测试 (`polyspace-test`, 2)**：`generate-polyspace-test-xunit-tests`, `run-polyspace-test-xunit-tests`
- **安装引导 (1)**：`polyspace-agentic-toolkit-setup`
