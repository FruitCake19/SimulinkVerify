# 无 Simulink 环境下的跨建模软件（Behavior）实验复现与结果对比指南

本文档说明如何在**无法运行 MATLAB / Simulink 的电脑**上，利用本机提前导出的 SimuVerity 参考基线（`tasks/<TASK_ID>/reference/replay_baseline/`），评测另一款建模软件（**Behavior**）的 AI 辅助建模效果，并与 SimuVerity 论文基线进行客观、可复现的对比。

---

## 一、参考基线目录结构（完全脱离 MATLAB / Simulink）

在有 MATLAB 的机器上运行 `scripts/export_reference_baselines.py` 后，每个任务的 `reference/` 目录下都会生成独立的 `replay_baseline/` 文件夹（**不修改**原有的 `reference/files/` 与 `reference/manifest.json`）：

```text
tasks/<TASK_ID>/reference/replay_baseline/
├── baseline_manifest.json     # 参考模型重放状态、官方总分、全部导出的 CSV 波形清单
├── public_spec.json           # 公开任务提示词与输入/输出契约（唯一应喂给 Behavior AI 的内容）
├── official_scenarios.json    # 全部隐藏测试工况参数（仿真时间窗、标称/边界/故障参数值）
├── evaluation_result.json     # 官方参考模型在 SimuVerity 中的得分回执（G/A/Q/M/C/R/D 及各场景指标）
├── evidence.json              # 官方参考证据 JSON（包含所有参考派生指标、统计量与场景输入）
└── waveforms/                 # 纯文本 CSV 参考波形（完全不依赖 MATLAB！）
    ├── <scenario_id>__<signal_name>.csv   # UTF-8 CSV，首行固定为: time,ch1,ch2,...
    └── ...
```

仓库根目录还会生成总览索引：
- `reference_baselines_summary.json` / `reference_baselines_summary.csv`：全部 101 个任务的参考重放状态、参考得分与导出 CSV 数量汇总。

> **迁移到无 Simulink 电脑时**：只需打包复制整个 `SimuVerity-benchmark/`（或仅复制 `scripts/compare_behavior_baseline.py` 和所有 `tasks/*/reference/replay_baseline/`）即可，目标电脑只需要安装基础 Python 3 + `numpy`。

---

## 二、在 Behavior 电脑上的标准实验流程（保证盲测公平性）

### 第 1 步：盲测建模（Strict Blind Generation）
- 只把 `tasks/<TASK_ID>/reference/replay_baseline/public_spec.json` 中的 `prompt` 提供给 **Behavior 的 AI 辅助建模功能**。
- **注意提示词适配**：如果 `public_spec.json` 中提到“Save as `cand_XXXX.slx` / Simulink Timeseries”，在跨工具评测时应将其映射为 Behavior 的对应模型文件，但**必须严格保留**：
  1. 所有物理系统组件、闭环关系、禁止捷径（如禁止预设波形替代物理动力学）要求；
  2. 所有公开输入参数名称、单位和工作范围；
  3. 所有输出信号名称、通道顺序、物理单位和仿真时间窗。
- **严禁泄题**：建模阶段不得把 `official_scenarios.json`、`evidence.json` 或 `waveforms/*.csv` 暴露给 Behavior 的 AI。

### 第 2 步：多工况批量仿真与导出 CSV
在 Behavior 中完成模型构建后，读取 `official_scenarios.json` 中的每一组测试工况参数，依次注入到 Behavior 模型中运行仿真，并将每个工况的每个输出信号导出为与参考基线一致的 CSV 格式：

- **文件命名（支持两种目录风格）**：
  - 风格 A（扁平）：`<behavior_dir>/<scenario_id>__<signal_name>.csv`
  - 风格 B（按工况子目录）：`<behavior_dir>/<scenario_id>/<signal_name>.csv`
- **文件内容规范**：
  - UTF-8 逗号分隔，第一行为表头 `time,ch1,ch2,...`；
  - 第一列 `time` 为单调递增时间（单位与参考波形一致，通常为秒 `s`）；
  - 其余列 `ch1..chN` 与 `public_spec.json` 规定的通道顺序、物理单位严格一致；
  - 每个任务需要导出哪些 `<scenario_id>` 与 `<signal_name>`、各有多少通道，可直接查看该任务 `baseline_manifest.json` 中的 `waveforms` 列表。

### 第 3 步：运行纯 Python 对比评测脚本
在无 Simulink 电脑上执行：

```bash
python scripts/compare_behavior_baseline.py \
  --task XAUTO-01 \
  --behavior-dir /path/to/behavior_outputs/XAUTO-01 \
  --output /path/to/results/XAUTO-01_behavior_eval.json
```

脚本只依赖 Python 标准库与 `numpy`，无需任何 MATLAB/Simulink 组件。

---

## 三、如何科学对比实验结果（核心指标体系）

由于 SimuVerity 原生评测器的一部分 `G` 门控与 `M` 维度是**针对 Simulink/Simscape 内部模块名的静态拓扑审计**（例如检查是否包含 `Revolute Joint`、`Spatial Contact Force`、`Stateflow.Chart` 等），在换用 **Behavior** 软件时不可能直接套用 Simulink 块名审计。因此建议采用**三层递进对比法**：

### 1. 行为等价性量化对比（`compare_behavior_baseline.py` 输出，主推荐）
脚本自动将 Behavior 波形线性插值对齐到参考时间网格，输出以下核心指标：

| 指标 | 定义 | 对应 SimuVerity 维度 |
|---|---|---|
| **`G_behavior`** | 全部官方场景均跑通、时间窗覆盖 $\ge 90\%$、通道数完全匹配且无 NaN/Inf | 对应行为级资格门控 `G`（不含 Simulink 块名审计） |
| **`A_waveform_accuracy`** (`0–1`) | 跨场景、跨通道综合精度：由 NRMSE（权重 0.45）、Pearson 相关系数 $r$（0.25）、末段稳态相对误差（0.15）、峰值相对误差（0.15）加权构成 | 对应动态精度 `A` + 稳态质量 `Q` |
| **`R_worst_scenario_robustness`** (`0–1`) | 全部工况（含边界、故障、极端参数）中的**最差场景得分** | 对应鲁棒性 `R` |
| **`D_scenario_coverage`** (`0–1`) | 有效通过的场景数 / 官方总场景数 | 对应多场景覆盖度 `D` |
| **`behavioral_gated_score_100`** (`0–100`) | $G_{\text{behavior}} \times 100 \times A^{0.50} R^{0.25} D^{0.25}$ | 对应 SimuVerity 的门控几何平均总分（端到端与 Post-G 均分） |
| **`behavioral_soft_score_100`** (`0–100`) | $100 \times A$（不设一票否决，便于定位部分场景失败时的真实差距） | 诊断辅助指标 |

### 2. 任务级物理特征与工程指标对比（对照 `evidence.json` & `evaluation_result.json`）
对于有明确工程指标的任务（例如 `XMED-01` 的平台压误差、PEEP 误差、潮气量 $V_T$、峰值气道压 $\le 35\text{ cmH}_2\text{O}$、流量守恒残差；`XAUTO-01` 的制动末速比、抱死比例、峰值横摆角速度等），可以直接从 `replay_baseline/evaluation_result.json` 与 `evidence.json` 中读取官方参考模型的指标真值，用 Behavior 导出的 CSV 计算相同物理量进行**逐项工程指标对照**。

### 3. 架构/机理保真度人工或规则核查（对应 SimuVerity 的 `M` 维度）
为了防止 Behavior 的 AI 同样走“纯数学公式/开环拟合捷径”，建议对通过 `G_behavior` 的模型补充记录一项 **`M_behavior_audit`**（人工或针对 Behavior 工程文件的静态脚本核查）：
- 是否真正搭建了多体/液压/电气/状态机等物理因果连接，而非开环查表或硬编码输出；
- 是否按 `public_spec.json` 要求真正接入了所有输入参数并形成闭环反馈。

---

## 四、与论文 SimuVerity 基线对比时的注意事项（实验严谨性）

在论文汇报或内部评测报告中，将 **Behavior + AI** 的分数与论文 Table 17（Simulink + Claude/GPT/Qwen/DeepSeek）并列对比时，**务必明确标注口径差异**：

1. **同口径对齐（最公平）**：
   - 将论文中已开源的 Simulink 候选模型（或本机实测的 Simulink 候选模型）导出的波形，**同样用 `compare_behavior_baseline.py` 打分**，得到统一的 **Behavioral Score（纯行为等价分）**，这样 Simulink 组与 Behavior 组在完全相同的尺度和公式下直接 PK。
2. **与论文原生总分对照（补充参考）**：
   - 论文原生 `End-to-end` 分数包含严苛的 Simulink 静态拓扑门控；而 `behavioral_gated_score_100` 侧重行为与多场景仿真一致性。建议同时报告：
     - **行为门控通过率（`G_behavior` pass rate）**
     - **行为端到端均分（End-to-end Behavioral Mean）**
     - **Post-G 均分（仅统计 `G_behavior = true` 的任务）**
     - **单题分领域均值**（按 `XAERO / XAUTO / XBATT / XCOMM / XELEC / XFLUID / XMECH / XMED / XROBO / XTHERM` 10 个领域汇总，直接对标论文 Table 17）。

---

## 五、在有 MATLAB 的机器上重新导出参考基线（备查）

```bash
conda activate simuverity
cd /Users/ljh/Desktop/SimulinkVerify/SimuVerity/SimuVerity-benchmark

# 导出全部 101 个任务（支持断点续跑，已成功的任务会自动跳过）
python scripts/export_reference_baselines.py --workers 4

# 如需仅导出某个领域或单个任务：
python scripts/export_reference_baselines.py --tasks XAUTO-01 XAUTO-02 --workers 2
```
