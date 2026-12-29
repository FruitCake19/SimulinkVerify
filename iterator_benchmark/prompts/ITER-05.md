# 建模需求 ITER-05：智能网联电动车（Eco-ACC）多步前瞻纵向速度与 SOC 滚动预测器

## 应用背景
经济型自适应巡航（Eco-ACC）与预测性能量管理控制器需要在每个决策周期内，依据未来若干步的规划扭矩与前方高精度地图坡度序列，对车辆速度和电池荷电状态（SOC）执行多步前向滚动推演，提前预判超速或低电量风险。

## 采样周期
离散定步长 $T_s = 0.1\,\text{s}$。

## 输入接口
1. `v_init_mps`：`double` 标量，单位 $\text{m/s}$，当前时刻实测车速 $v_0 \ge 0$。
2. `soc_init_pct`：`double` 标量，单位 $\%$，当前时刻实测电池 $\text{SOC}_0 \in [0, 100]$。
3. `horizon_steps`：`int32` 标量，前向预测步数 $N_p \in [1, 15]$。
4. `planned_torque_nm`：`double[15]`，单位 $\text{N}\cdot\text{m}$，未来最多 15 步的轮端驱动/再生制动规划力矩序列。
5. `road_grade_rad`：`double[15]`，单位 $\text{rad}$，未来最多 15 步的道路坡度角序列（上坡为正，下坡为负）。

## 固定车辆参数
- 整备质量 $m = 1850\,\text{kg}$；车轮半径 $r_w = 0.34\,\text{m}$
- 风阻面积乘积 $C_d A = 0.68\,\text{m}^2$；空气密度 $\rho = 1.225\,\text{kg/m}^3$
- 滚阻系数 $f_r = 0.011$；重力加速度 $g = 9.81\,\text{m/s}^2$
- 驱动效率 $\eta_{\text{drv}} = 0.88$；再生制动回收效率 $\eta_{\text{reg}} = 0.78$
- 电池标称可用能量 $E_{\text{nom}} = 60\,\text{kWh} = 2.16 \times 10^8\,\text{J}$；辅助附件功耗 $P_{\text{aux}} = 1200\,\text{W}$
- 内部前向预测步长 $\Delta t_p = 0.5\,\text{s}$

## 输出接口
1. `v_pred_traj`：`double[15]`，单位 $\text{m/s}$，预测车速轨迹（超出 $N_p$ 的槽位保持 `0.0` 或 $v_{N_p}$）。
2. `soc_pred_traj`：`double[15]`，单位 $\%$，预测 SOC 轨迹。
3. `v_final_mps`：`double` 标量，第 $N_p$ 步结束时的预测车速。
4. `soc_min_pct`：`double` 标量，预测时域内的最低 SOC 值。

## 核心算法与状态规则
1. 每个控制周期开始时，内部预测状态必须重置为当前实测初值：$v^{(0)} = \max(v_0, 0)$，$\text{SOC}^{(0)} = \text{clip}(\text{SOC}_0, 0, 100)$，$\text{SOC}_{\min} = \text{SOC}^{(0)}$。
2. 在单周期内按预测步 $k = 1, 2, \dots, \text{clip}(N_p, 1, 15)$ 顺序前向递推：
   - 阻力计算：$F_{\text{aero}} = \frac{1}{2} \rho C_d A (v^{(k-1)})^2$，$F_{\text{roll}} = m g f_r \cos(\alpha_k)$，$F_{\text{grade}} = m g \sin(\alpha_k)$；
   - 纵向加速度与车速更新：$a_k = \frac{T_k / r_w - F_{\text{aero}} - F_{\text{roll}} - F_{\text{grade}}}{m}$，$v^{(k)} = \max(v^{(k-1)} + a_k \Delta t_p,\; 0)$；
   - 机械功率 $P_{\text{mech}} = (T_k / r_w) \cdot v^{(k-1)}$；电池电功率：当 $P_{\text{mech}} \ge 0$ 时 $P_{\text{batt}} = P_{\text{mech}} / \eta_{\text{drv}} + P_{\text{aux}}$，否则 $P_{\text{batt}} = P_{\text{mech}} \cdot \eta_{\text{reg}} + P_{\text{aux}}$；
   - SOC 更新：$\text{SOC}^{(k)} = \text{clip}\!\left(\text{SOC}^{(k-1)} - \frac{P_{\text{batt}} \Delta t_p}{E_{\text{nom}}} \times 100,\; 0,\; 100\right)$；
   - 将 $v^{(k)}$、$\text{SOC}^{(k)}$ 写入对应输出数组的第 $k$ 个元素，并更新 $\text{SOC}_{\min} \leftarrow \min(\text{SOC}_{\min}, \text{SOC}^{(k)})$。

## 验收工况
- **工况 1**：平路滑行（`planned_torque_nm` 全 0，`road_grade_rad` 全 0，$v_0 = 20\,\text{m/s}$, $\text{SOC}_0 = 50\%$, $N_p = 10$），验证车速单调递减、SOC 仅因 $1200\,\text{W}$ 附件功耗轻微下降约 $0.0028\%$。
- **工况 2**：长下坡再生制动（$\alpha = -0.05\,\text{rad}$，$T_k = -300\,\text{N}\cdot\text{m}$），验证 SOC 在预测轨迹中单调回升。
