# Simulink 原生循环迭代建模参考示例（ITER-01 ~ ITER-15）

本目录包含面向 `iterator_benchmark` 全部 **15 道汽车领域循环迭代建模题目**的 **纯原生 Simulink 模块参考模型（`.slx`）**、可复现建模脚本与自动化验收测试套件。

## 设计特点
- **100% 原生图形化 Simulink 模块**（零 `MATLAB Function` 代码块绕道）：
  - `ITER-01` ~ `ITER-05`：使用 **`For Iterator Subsystem`**（外部动态次数 `N` / 固定次数 + `ResetStates = 'reset'` + `Selector` / `Assignment` + `Unit Delay` 迭代状态寄存器；`ITER-04` 同时演示跨时间步 16 级移位寄存器与单步内复位累加器的分离）。
  - `ITER-06` ~ `ITER-10`：使用 **`While Iterator Subsystem`**（涵盖 `while` 先判后做与 `do-while` 先做后判、`IC` 入口零次迭代跳过、牛顿法/二分法收敛判据、以及强制 `MaxIters` 防死循环上限）。
  - `ITER-11` ~ `ITER-15`：使用 **双层嵌套 Iterator Subsystem**：
    - `ITER-11` ~ `ITER-13`：外层 `For Iterator Subsystem` × 内层 `While Iterator Subsystem`（外层每次切换车轮/电芯/候选策略时，内层 `ResetStates = 'reset'` 自动隔离状态）。
    - `ITER-14` ~ `ITER-15`：外层 `While Iterator Subsystem` × 内层 `For Iterator Subsystem`（外层二分求解母线电压/拉格朗日乘子，内层定次扫描支路/车轮求和）。
- **严格零代数环**（模型级 `AlgebraicLoopMsg = 'error'`），全部在 **MATLAB R2025b** 下通过定步长离散求解器（`FixedStepDiscrete`）编译与全量验收测试。
- **标准复用顶层端口**：每个 `.slx` 的顶层 `Inport` / `Outport` 名称、维度与数据类型严格对齐 `../prompts/ITER-XX.md`。

## 目录结构

| 路径 | 说明 |
|---|---|
| `models/ITER01_*.slx` ~ `models/ITER15_*.slx` | 全部 15 个自动排布好的原生 Simulink 参考模型（R2025b） |
| `models_R2018b/ITER01_*.slx` ~ `models_R2018b/ITER15_*.slx` | 全部 15 个兼容 **Simulink R2018b** 的历史版本 `.slx` 导出模型（均已验证 `MDLInfo.ReleaseName = R2018b` 且编译通过） |
| `scripts/export_all_to_r2018b.m` | 一键批量调用 `Simulink.exportToVersion(..., 'R2018b')` 导出历史版本并校验 |
| `scripts/sl_iter_utils.m` | 公共构图工具类（封装零代数环迭代状态寄存器 `addIterState`、`For/While Iterator` 构建与自动排布） |
| `scripts/build_group1_for.m` | 一键构建 `ITER-01` ~ `ITER-05`（For Iterator 组） |
| `scripts/build_group2_while.m` | 一键构建 `ITER-06` ~ `ITER-10`（While Iterator 组） |
| `scripts/build_group3_nested.m` | 一键构建 `ITER-11` ~ `ITER-15`（双层嵌套组） |
| `scripts/build_and_verify_all.m` | 一键全量构建并运行全部 15 个模型的验收工况测试，导出数值基准 `reference_results.json` |
| `reference_results.json` | MATLAB R2025b 实跑生成的全量 15 题验收数值基准（可直接用于与 Behavior 仿真结果核对） |

## 快速复现与运行（MATLAB）

```matlab
addpath('iterator_benchmark/simulink_examples/scripts', '-begin');
report = build_and_verify_all();
```

单独打开任意示例模型查看框图结构：

```matlab
open_system('iterator_benchmark/simulink_examples/models/ITER15_4wd_kkt_allocation.slx');
```

## 15 个参考模型清单

| 编号 | 模型文件 | 迭代结构 | 核心关键参数 |
|---|---|---|---|
| `ITER-01` | `models/ITER01_bms_balancing.slx` | 2 级串联 `For Iterator`（external `N`） | `ResetStates=reset`, 外层 `N=0` 安全护栏 |
| `ITER-02` | `models/ITER02_radar_cipv_ttc.slx` | `For Iterator`（external `N_det`） | 20 槽动态扫描、最小 TTC & 索引递推 |
| `ITER-03` | `models/ITER03_4wd_waterfilling.slx` | `For Iterator`（external `K`） | 4 维向量状态寄存器 + `Saturation Dynamic` 逐轮再分配 |
| `ITER-04` | `models/ITER04_imu_adaptive_fir.slx` | 外部 15 级 `Unit Delay` + 内部 `For Iterator`（external `N_tap`） | 跨时间步历史保持 + 单步内累加复位 |
| `ITER-05` | `models/ITER05_eco_acc_rollout.slx` | `For Iterator`（external `N_p`） | 单步 MPC 非线性滚动预测 + `Assignment` 轨迹记录 |
| `ITER-06` | `models/ITER06_ipmsm_mtpa_newton.slx` | `While Iterator`（`while`, `MaxIters=20`） | 零转矩 `IC` 跳过 + 解析导数牛顿求解 |
| `ITER-07` | `models/ITER07_bms_fastcharge_bisect.slx` | `While Iterator`（`while`, `MaxIters=25`） | 上下边界快速直出 + 保守下界二分收敛 |
| `ITER-08` | `models/ITER08_pacejka_slip_inv.slx` | `While Iterator`（`do-while`, `MaxIters=15`） | 峰值能力钳位 + 原生三角函数 Pacejka 反求 |
| `ITER-09` | `models/ITER09_aeb_stop_distance.slx` | `While Iterator`（`while`, `MaxIters=300`） | 延迟/建压斜坡/风阻动态步进 + 末步精确截断 |
| `ITER-10` | `models/ITER10_coolant_flow_balance.slx` | `While Iterator`（`while`, `MaxIters=30`） | 变黏度管网压降 `Q^1.8` 二分平衡求解 |
| `ITER-11` | `models/ITER11_4wd_slip_inversion.slx` | 外 `For(4)` × 内 `While(do-while,15)` | 四轮联合反求 + 跨轮状态隔离 + 全局收敛聚合 |
| `ITER-12` | `models/ITER12_bms_pack_bottleneck.slx` | 外 `For(N_cell)` × 内 `While(while,20)` | 12 串电芯逐节二分定界 + 木桶瓶颈定位 |
| `ITER-13` | `models/ITER13_aeb_multi_trajectory.slx` | 外 `For(M)` × 内 `While(while,200)` | 多候选制动轨迹停稳积分 + 分级安全最优决策 |
| `ITER-14` | `models/ITER14_parallel_cell_sharing.slx` | 外 `While(do-while,25)` × 内 `For(N_p)` | 并联支路等端电压外层二分 + 内层 KCL 求和 |
| `ITER-15` | `models/ITER15_4wd_kkt_allocation.slx` | 外 `While(do-while,25)` × 内 `For(4)` | KKT 拉格朗日乘子外层二分 + 内层四轮投影与损耗汇总 |
