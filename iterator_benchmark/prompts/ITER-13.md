# 建模需求 ITER-13：智能驾驶多候选紧急制动方案在线精确推演与安全最优决策器

## 应用背景
面对突发前方静止障碍物，ADAS 纵向决策层生成多条候选制动策略（从舒适缓刹到极限满刹，对应不同响应延迟、建压斜率与目标减速度）。系统需在当前周期内逐条精确推演每条策略的真实停稳距离，选出既能避撞（留有足够安全余量）又尽可能减少乘员冲击的最优方案。

## 采样周期
离散定步长 $T_s = 0.05\,\text{s}$。

## 输入接口
1. `v0_mps`：`double` 标量，单位 $\text{m/s}$，当前自车车速。
2. `dist_to_obs_m`：`double` 标量，单位 $\text{m}$，当前距前方障碍物纵向距离。
3. `road_grade_rad`：`double` 标量，单位 $\text{rad}$，道路坡度（上坡为正，下坡为负）。
4. `cand_count`：`int32` 标量，候选制动策略数量 $M \in [1, 8]$。
5. `cand_decel`：`double[8]`，单位 $\text{m/s}^2$，各候选策略目标减速度幅值。
6. `cand_delay`：`double[8]`，单位 $\text{s}$，各候选策略延迟时间。
7. `cand_jerk`：`double[8]`，单位 $\text{m/s}^3$，各候选策略建压斜率。

## 固定参数
- 安全最小剩余车距：$d_{\text{safe}} = 2.0\,\text{m}$
- 车辆参数：$m = 1800\,\text{kg}$，风阻系数项 $\rho C_d A/2 = 0.42\,\text{kg/m}$，滚阻 $f_r = 0.012$，$g = 9.81\,\text{m/s}^2$
- 内部积分步长：$\Delta t = 0.05\,\text{s}$；停稳速度阈值：$0.05\,\text{m/s}$；单方案最大步数：`200` 步
- 舒适性代价函数：$J_m = 1.0 \cdot a_m^2 + 0.05 \cdot j_m$

## 输出接口
1. `best_cand_idx`：`int32` 标量，选中的最优策略 1 基索引。
2. `best_stop_dist_m`：`double` 标量，单位 $\text{m}$，最优策略对应的预测停车距离。
3. `collision_avoidable`：`boolean` 标量，是否存在至少一条策略满足 $d_{\text{obs}} - s_{\text{stop},m} \ge d_{\text{safe}}$。
4. `all_stop_dists`：`double[8]`，单位 $\text{m}$，各候选策略的预测停车距离数组（无效槽位填 `0.0`）。

## 核心算法与状态规则
1. **外层策略遍历**：每周期开始复位选优状态，顺序评估 $m = 1, 2, \dots, \text{clip}(M, 1, 8)$ 条候选制动策略。
2. **内层停稳步进积分**：对第 $m$ 条策略，**必须重置积分初值**为 $(v=v_0, s=0, t=0)$；只要当前预测车速 $v > 0.05\,\text{m/s}$ 且步数 $< 200$，按延迟 $t_{d,m}$、斜坡建压 $j_m$、目标减速度 $a_m$、风阻与坡度持续前向积分（末步停稳精确截断），得到 $s_{\text{stop},m}$ 并写入 `all_stop_dists[m]`。
3. **分级择优准则**：
   - 优先在所有满足安全余量（$d_{\text{obs}} - s_{\text{stop},m} \ge d_{\text{safe}}$）的可行策略中，选择舒适性代价 $J_m$ 最小的一条，并置 `collision_avoidable = true`；
   - 若没有任何一条策略满足安全余量，则退化为选择停车距离 $s_{\text{stop},m}$ 最短的极限避险策略，置 `collision_avoidable = false`。

## 验收工况
- **工况 1**：平路 $v_0 = 20\,\text{m/s}$, $d_{\text{obs}} = 45\,\text{m}$，`cand_count = 4`，`cand_decel = [3.0, 5.0, 7.0, 9.0]`，`cand_delay = [0.2, 0.2, 0.15, 0.1]`，`cand_jerk = [10, 15, 25, 40]`。策略 1（约 $69.7\,\text{m}$）与策略 2（约 $45.7\,\text{m}$）均无法满足 $2\,\text{m}$ 安全余量，策略 3（约 $33.5\,\text{m}$）与策略 4（约 $25.9\,\text{m}$）可行，验证选中舒适性代价最低的可行策略 `3`（`collision_avoidable = true`）。
- **工况 2**：将 $d_{\text{obs}}$ 缩至 `22 m`（全部策略均无法完全避撞），验证 `collision_avoidable = false` 且自动退化选中停车距离最短的策略 `4`。
