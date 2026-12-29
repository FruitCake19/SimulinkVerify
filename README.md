# SimulinkVerify

基于论文 **SimuVerity** ([arXiv:2610.02304](https://arxiv.org/abs/2610.02304)) 的本地复现、MATLAB/Simulink R2025b 兼容修复、无 MATLAB 跨建模软件（如 **Behavior**）离线基准对比套件，以及 MathWorks Simulink AI 辅助建模体系深度调研文档。

## 目录结构

| 目录 | 说明 |
|---|---|
| `SimuVerity/` | 上游 [SimuVerity](https://github.com/SimuVerity/SimuVerity)（基准 commit `92adeffb`）的本地复现版本，包含 R2025b 兼容修复、各任务 `reference/replay_baseline/` 便携离线 CSV 基线，以及纯 Python 跨软件评估脚本 `scripts/compare_behavior_baseline.py` 与使用指南 `BEHAVIOR_CROSS_TOOL_EVALUATION.md`。 |
| `simulinkAI/` | MathWorks 官方 Simulink/MATLAB Agentic Toolkit（`matlab-mcp-server`、`simulink-agentic-toolkit`、`matlab-agentic-toolkit`、`polyspace-agentic-toolkit`）全量 MCP 工具、240 个 Skills（含全部 59 个 Simulink Skills）及多轮提示词体系详细总结。 |
| `paper/` | SimuVerity 论文 PDF、LaTeX 源码及完整中英对照翻译 (`SimuVerity_中英对照.md`)。 |
| `runs/` | 盲测实验结果与生成模型（覆盖机械系统 `XMECH-01`~`XMECH-11` 与生物医学系统 `XMED-01`~`XMED-10`）。 |
| `iterator_benchmark/` | 面向 Behavior 的 15 道汽车领域循环迭代建模盲测题库（单层定次、单层条件收敛与双层嵌套循环，含独立单题规格文件 `prompts/ITER-01.md`~`ITER-15.md`）。 |
| `mcp/` | 本地 Simulink MCP Server 配置文件示例 (`simuverity_mcp_config.json`)。 |

## 注意事项（Git 忽略项）

为满足 GitHub 单文件 ≤ 100 MB 的限制，以下大文件或缓存未纳入仓库：
- `SimuVerity/SimuVerity-benchmark.zip`（重复压缩包，已展开在 `SimuVerity/SimuVerity-benchmark/`）
- `runs/**/raw_evidence.mat`（单文件 250 MB 的原始仿真波形缓存，评分与提取结果 JSON 已保留）
- `mcp/agentic-toolkit-installer-macos-arm64`、`slprj/`、`*.slxc`、`.DS_Store`
