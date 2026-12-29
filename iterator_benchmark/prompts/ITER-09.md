# 建模需求 ITER-09：AEB 考虑制动建压延迟与风阻的动态步进精准停车距离预测器

## 应用背景
AEB 触发时机若按理想恒定减速度估算，在高速下因忽略空气阻力会偏保守，在低速下因忽略液压建压延迟会偏冒进。需在当前时刻内部以小步长持续推演车辆直至完全停稳，精确输出停车距离与停车时间。

## 采样周期
离散定步长 $T_s = 0.02\,\text{s}$。

## 输入接口
1. `v0_mps`：`double` 标量，单位 $\text{m/s}$，当前车速。
2. `a_brake_cmd`：`double` 标量，单位 $\text{m/s}^2$，目标制动减速度幅值（正值，如 $8.0\,\text{m/s}^2$）。
3. `brake_delay_s`：`double` 标量，单位 $\text{s}$，执行器纯延迟时间（如 $0.15\,\text{s}$）。
4. `brake_jerk_mps3`：`double` 标量，单位 $\text{m/s}^3$，制动减速度建立斜率（正值，如 $25.0\,\text{m/s}^3$）。
5. `road_grade_rad`：`double` 标量，单位 $\text{rad}$，道路坡度（上坡为正，下坡为负）。

## 固定参数
- 质量 $m = 1800\,\text{kg}$；风阻系数项 $\rho C_d A / 2 = 0.42\,\text{kg/m}$；滚阻系数 $f_r = 0.012$；重力加速度 $g = 9.81\,\text{m/s}^2$
- 内部积分步长 $\Delta t = 0.05\,\text{s}$
- 停稳速度阈值 $v_{\text{stop}} = 0.05\,\text{m/s}$；最大预测步数 `300` 步（对应 $15\,\text{s}$）

## 输出接口
1. `stop_distance_m`：`double` 标量，单位 $\text{m}$，精确预测停车距离。
2. `stop_time_s`：`double` 标量，单位 $\text{s}$，精确预测停稳耗时。
3. `steps_taken`：`int32` 标量，实际积分步数。
4. `fully_stopped`：`boolean` 标量，在最大步数上限内是否已停稳。

## 核心算法与状态规则
1. 若初始车速 $v_0 \le v_{\text{stop}}$，**不执行积分步骤**，直接输出 `stop_distance_m = 0`, `stop_time_s = 0`, `steps_taken = 0`, `fully_stopped = true`。
2. 否则，每周期重置内部状态 $(v = v_0,\; s = 0,\; t = 0)$，只要当前预测速度 $v > v_{\text{stop}}$ 且步数未达 `300` 就持续步进：
   - 时间中点 $t_{\text{mid}} = t + 0.5 \Delta t$；
   - 实际制动减速度：若 $t_{\text{mid}} \le t_{\text{delay}}$ 则 $a_{\text{act}} = 0$；否则按斜率爬升并上限钳位 $a_{\text{act}} = \min\!\big(j_{\text{brake}} (t_{\text{mid}} - t_{\text{delay}}),\; a_{\text{cmd}}\big)$；
   - 总减速度：$a_{\text{tot}} = a_{\text{act}} + \frac{0.42 v^2}{m} + g (f_r \cos\theta + \sin\theta)$；
   - 若 $v - a_{\text{tot}} \Delta t \le 0$（本步内停稳）：按末段精确停稳时间 $\Delta t_{\text{eff}} = v / \max(a_{\text{tot}}, 10^{-3})$ 更新 $s \leftarrow s + 0.5 v \Delta t_{\text{eff}}$，$t \leftarrow t + \Delta t_{\text{eff}}$，$v \leftarrow 0$；
   - 否则：$v_{\text{next}} = v - a_{\text{tot}} \Delta t$，$s \leftarrow s + 0.5 (v + v_{\text{next}}) \Delta t$，$t \leftarrow t + \Delta t$，$v \leftarrow v_{\text{next}}$。
3. 结束时若 $v \le v_{\text{stop}}$ 则 `fully_stopped = true`，否则为 `false`。

## 验收工况
- **工况 1**：$v_0 = 0\,\text{m/s}$，验证 `steps_taken = 0`，`stop_distance_m = 0`，`fully_stopped = true`。
- **工况 2**：平路 $v_0 = 20\,\text{m/s}$, $a_{\text{cmd}}=8.0$, $t_{\text{delay}}=0.2$, $j_{\text{brake}}=20.0$，验证纯延迟阶段滑行约 $4\,\text{m}$、建压阶段约 $0.4\,\text{s}$，总 `stop_distance_m` 显著大于理想值 $20^2/(2\times 8)=25\,\text{m}$（约 $31\text{–}33\,\text{m}$），`fully_stopped = true`。
