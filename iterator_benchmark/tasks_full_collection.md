# 汽车领域循环迭代建模题库完整合集（ITER-01 ~ ITER-15）

本合集汇总全部 15 道盲测建模题目，与 `prompts/ITER-01.md` ~ `prompts/ITER-15.md` 内容完全一致，均不含任何建模软件或具体组件提示。


---

## 第一组（ITER-01 ~ ITER-05）


### 建模需求 ITER-01：电动汽车 BMS 多串电芯在线巡检统计与被动均衡策略模块

#### 应用背景
纯电动汽车电池管理系统（BMS）需适配不同串数配置的电池模组（最多 16 串），在每个控制周期内对所有实际在线电芯进行压差统计、温度巡检与被动均衡开关决策。

#### 采样周期
离散定步长 $T_s = 0.1\,\text{s}$。

#### 输入接口
1. `cell_voltages`：`double[16]`，单位 $\text{V}$，16 路电芯采集电压（超出有效串数的槽位为无效占位数据）。
2. `cell_temps`：`double[16]`，单位 $^\circ\text{C}$，16 路电芯温度。
3. `active_cell_count`：`int32` 标量，当前模组实际有效电芯串数 $N_{\text{cell}} \in [0, 16]$。
4. `bal_enable`：`boolean` 标量，整包均衡总使能信号。

#### 固定参数
- 均衡开启压差阈值：$\Delta V_{\text{th}} = 0.03\,\text{V}$
- 均衡最高允许温度：$T_{\text{bal,max}} = 55\,^\circ\text{C}$
- 单通道均衡泄放电阻：$R_{\text{bal}} = 33\,\Omega$
- 电芯过压阈值：$V_{\text{ov}} = 4.20\,\text{V}$

#### 输出接口
1. `pack_voltage`：`double` 标量，单位 $\text{V}$，所有有效电芯串联总电压。
2. `v_max` / `v_min`：`double` 标量，单位 $\text{V}$，有效电芯最高/最低电压。
3. `v_max_idx` / `v_min_idx`：`int32` 标量，最高/最低电压对应的电芯编号（1 基索引；无有效电芯时输出 `0`）。
4. `bal_cmd`：`double[16]`，每节电芯均衡开关命令（`1.0` 开启，`0.0` 关闭；无效槽位强制为 `0.0`）。
5. `total_bal_power_w`：`double` 标量，单位 $\text{W}$，本周期整包均衡泄放总功率。
6. `ov_cell_count`：`int32` 标量，电压超过 $V_{\text{ov}}$ 的有效电芯数量。

#### 核心算法与状态规则
1. 每个采样周期开始时，统计量必须重新初始化，不得累加保留上一时间步的统计结果。
2. 当 `active_cell_count <= 0` 时，直接输出全零结果（`pack_voltage = 0`, `v_max = 0`, `v_min = 0`, `v_max_idx = 0`, `v_min_idx = 0`, `bal_cmd = 全0`, `total_bal_power_w = 0`, `ov_cell_count = 0`）。
3. 当 `active_cell_count >= 1`（先限幅至 $[1, 16]$）时，在单周期内按电芯序号 $i = 1, 2, \dots, N_{\text{cell}}$ 顺序处理：
   - 累加串联总压：$V_{\text{pack}} \leftarrow V_{\text{pack}} + V_i$；
   - 递推更新最大/最小电压及对应 1 基索引 `v_max_idx`、`v_min_idx`；
   - 若 $V_i > V_{\text{ov}}$，过压计数 `ov_cell_count` 加 `1`。
4. 基于本周期得到的最低电压 $V_{\min}$，对 $i = 1, \dots, N_{\text{cell}}$ 判定均衡开关：仅当 `bal_enable` 为真、$V_i - V_{\min} > \Delta V_{\text{th}}$ 且 $T_i < T_{\text{bal,max}}$ 时，令 `bal_cmd[i] = 1.0`，并累加泄放功率 $P_{\text{bal}} \leftarrow P_{\text{bal}} + V_i^2 / R_{\text{bal}}$；否则 `bal_cmd[i] = 0.0`。超出 $N_{\text{cell}}$ 的槽位保持 `0.0`。

#### 验收工况
- **工况 1**：`active_cell_count = 8`，前 8 节电压为 `[3.80, 3.85, 3.82, 3.90, 3.79, 4.21, 3.81, 3.84]`（后 8 节填入干扰值 `5.0`），温度均为 $30\,^\circ\text{C}$，`bal_enable = true`。验证 `v_min = 3.79`（索引 `5`）、`v_max = 4.21`（索引 `6`）、`ov_cell_count = 1`、`pack_voltage = 31.02 V`，且后 8 节干扰值完全不参与统计与均衡。
- **工况 2**：将电芯 6 温度升至 $60\,^\circ\text{C}$，验证其 `bal_cmd[6]` 立即关闭为 `0.0`，`total_bal_power_w` 相应下降。
- **工况 3**：将 `active_cell_count = 0`，验证无越界错误并输出全零安全值。


### 建模需求 ITER-02：前向毫米波雷达动态目标筛选与本车道最危险目标（CIPV）TTC 解算器

#### 应用背景
ADAS 纵向主动安全系统（FCW/AEB）每个雷达帧收到动态数量的检测目标，需在单周期内完成本车道有效威胁目标筛选与最小碰撞时间（TTC）识别。

#### 采样周期
离散定步长 $T_s = 0.05\,\text{s}$。

#### 输入接口
1. `target_count`：`int32` 标量，当前帧雷达有效输出目标总数 $N_{\text{det}} \in [0, 20]$。
2. `range_x`：`double[20]`，单位 $\text{m}$，目标相对自车纵向距离。
3. `lat_y`：`double[20]`，单位 $\text{m}$，目标相对自车中心线横向偏移。
4. `rel_vx`：`double[20]`，单位 $\text{m/s}$，目标相对自车纵向速度（负值表示正在接近）。
5. `confidence`：`double[20]`，无量纲 $[0, 1]$，目标检测置信度。

#### 固定参数
- 车道半宽：$W_{\text{half}} = 1.85\,\text{m}$
- 最小有效置信度：$c_{\min} = 0.60$
- 最小有效接近相对速度阈值：$v_{\text{app}} = -0.10\,\text{m/s}$
- 有效纵向探测范围：$[0.5, 200.0]\,\text{m}$
- 无威胁默认 TTC：$99.9\,\text{s}$

#### 输出接口
1. `valid_threat_count`：`int32` 标量，本车道内构成接近威胁的有效目标个数。
2. `min_ttc_s`：`double` 标量，单位 $\text{s}$，所有威胁目标中的最小碰撞时间（上限钳位为 $99.9\,\text{s}$）。
3. `cipv_range_m`：`double` 标量，单位 $\text{m}$，最危险目标（最小 TTC 目标）的纵向距离（无威胁时输出 `200.0`）。
4. `cipv_index`：`int32` 标量，最危险目标在数组中的 1 基索引（无威胁时输出 `0`）。
5. `threat_mask`：`double[20]`，标记哪些槽位通过威胁筛选（`1.0` 有效威胁，`0.0` 忽略）。

#### 核心算法与状态规则
1. 每个周期独立计算，内部中间统计状态在周期开始时全部复位。
2. 按序号 $i = 1, 2, \dots, \min(\max(N_{\text{det}}, 0), 20)$ 顺序检查前 $N_{\text{det}}$ 个目标：
   - 若同时满足 $0.5 \le x_i \le 200.0$、$|y_i| \le W_{\text{half}}$、$c_i \ge c_{\min}$ 且 $v_{\text{rel},i} \le v_{\text{app}}$，则判定为有效威胁目标；
   - 置 `threat_mask[i] = 1.0`，`valid_threat_count` 加 `1`，并计算 $\text{TTC}_i = \min\!\left(\frac{x_i}{-v_{\text{rel},i}},\, 99.9\right)$；
   - 若 $\text{TTC}_i < \text{min\_ttc\_s}$，更新 `min_ttc_s`、`cipv_range_m` 与 `cipv_index`。
3. 当 $N_{\text{det}} = 0$ 或无任何目标满足威胁条件时，输出 `valid_threat_count = 0`, `min_ttc_s = 99.9`, `cipv_range_m = 200.0`, `cipv_index = 0`, `threat_mask = 全0`。

#### 验收工况
- **工况 1**：`target_count = 5`，槽位 1 为邻道近车（$x=15, y=3.2, v_{\text{rel}}=-10, c=0.95$），槽位 2 为本车道慢车（$x=40, y=0.2, v_{\text{rel}}=-10, c=0.90$），槽位 3 为本车道急停前车（$x=25, y=-0.5, v_{\text{rel}}=-12.5, c=0.85$），槽位 4 为低置信鬼影（$x=10, y=0, v_{\text{rel}}=-20, c=0.30$），槽位 5 为加速远离车（$x=20, y=0, v_{\text{rel}}=+5, c=0.95$）。验证选出槽位 `3`，`min_ttc_s = 2.0 s`，`cipv_range_m = 25.0 m`，`valid_threat_count = 2`。
- **工况 2**：`target_count = 0`，验证无除零或越界异常，输出默认安全值。


### 建模需求 ITER-03：四轮独立驱动（4WD EV）多轮次饱和再分配（Water-Filling）扭矩分配器

#### 应用背景
四轮轮毂电机电动汽车在单侧低附着或某电机热限功率时，若按名义比例直接分配会导致部分车轮饱和、整车实际输出总力矩不足。控制器需在单个周期内执行固定轮次的“缺口再分配”，把饱和车轮无法承担的力矩缺口重新均摊到剩余未饱和车轮。

#### 采样周期
离散定步长 $T_s = 0.01\,\text{s}$。

#### 输入接口
1. `total_torque_req`：`double` 标量，单位 $\text{N}\cdot\text{m}$，整车总轮端驱动/制动需求力矩。
2. `wheel_weights`：`double[4]`，四轮名义分配权重 $[w_1, w_2, w_3, w_4]$（均为正数，如前轴偏置或横摆偏置权重）。
3. `torque_min` / `torque_max`：`double[4]`，单位 $\text{N}\cdot\text{m}$，四轮当前实时最小/最大允许输出力矩。
4. `redist_rounds`：`int32` 标量，再分配执行轮次 $K \in [1, 6]$（默认 `4`）。

#### 输出接口
1. `wheel_torque_cmd`：`double[4]`，单位 $\text{N}\cdot\text{m}$，最终分配给四轮的力矩指令。
2. `unallocated_residual`：`double` 标量，单位 $\text{N}\cdot\text{m}$，第 $K$ 轮结束后的剩余未满足总力矩缺口。
3. `saturated_wheel_count`：`int32` 标量，最终处于上限或下限饱和的车轮数量。

#### 核心算法与状态规则
1. 周期开始初始化：四轮已分配力矩 $T^{(0)} = [0, 0, 0, 0]$，剩余待分配力矩缺口 $\Delta T^{(0)} = T_{\text{req}}$。
2. 在单周期内顺序执行 $r = 1, 2, \dots, \text{clip}(K, 1, 6)$ 轮递推再分配：
   - 判定每个车轮 $j \in \{1..4\}$ 在当前缺口方向上是否仍有裕度：若 $\Delta T^{(r-1)} > 0$，要求 $T_j^{(r-1)} < T_{\max,j} - 10^{-6}$；若 $\Delta T^{(r-1)} < 0$，要求 $T_j^{(r-1)} > T_{\min,j} + 10^{-6}$；满足者记活动标志 $a_j = 1$，否则 $a_j = 0$。
   - 计算活动权重和 $W_{\text{act}} = \sum_{j=1}^4 a_j w_j$；若 $W_{\text{act}} > 10^{-9}$，对每个车轮尝试追加力矩并执行幅值限幅：
     $$T_j^{(r)} = \text{clip}\!\left(T_j^{(r-1)} + \Delta T^{(r-1)} \cdot \frac{a_j w_j}{W_{\text{act}}},\; T_{\min,j},\; T_{\max,j}\right)$$
   - 更新本轮结束后的剩余力矩缺口：$\Delta T^{(r)} = T_{\text{req}} - \sum_{j=1}^4 T_j^{(r)}$。
3. 第 $K$ 轮结束后输出 $T^{(K)}$、$\Delta T^{(K)}$ 及到达上下边界（距边界 $\le 10^{-6}$）的车轮数。

#### 验收工况
- **工况 1**：`total_torque_req = 1000`，权重 `[1, 1, 1, 1]`，`torque_min = [-500,-500,-500,-500]`，`torque_max = [100, 300, 500, 500]`，`redist_rounds = 4`。第 1 轮后 1 号轮在 100 饱和、缺口 150；第 2 轮后 2 号轮在 300 饱和、缺口 50；第 3 轮 3/4 号轮各补 25 达到 `[100, 300, 300, 300]`，最终 `unallocated_residual = 0`，`saturated_wheel_count = 2`。
- **工况 2**：`total_torque_req = 2000`（超过四轮总能力 1400），验证输出 `[100, 300, 500, 500]`、`unallocated_residual = 600`、`saturated_wheel_count = 4`。


### 建模需求 ITER-04：底盘纵/横向加速度变阶数自适应 FIR 低通滤波与窗内波动评估模块

#### 应用背景
汽车底盘 IMU 原始加速度传感器存在发动机与路面高频噪声：低速泊车时需高阶平滑，高速紧急避障时需降低滤波阶数以减小相位滞后。系统需维护跨时间步的滚动采样历史，并在单步内依据动态阶数完成加权卷积与窗内标准差计算。

#### 采样周期
离散定步长 $T_s = 0.005\,\text{s}$。

#### 输入接口
1. `raw_accel`：`double` 标量，单位 $\text{m/s}^2$，当前时刻加速度传感器原始值。
2. `filter_order`：`int32` 标量，当前生效的滑动窗长度 $N_{\text{tap}} \in [1, 16]$。
3. `tap_weights`：`double[16]`，当前阶数对应的前 $N_{\text{tap}}$ 个非负权重系数（不保证预先归一化）。

#### 输出接口
1. `filtered_accel`：`double` 标量，单位 $\text{m/s}^2$，加权滤波输出。
2. `window_std`：`double` 标量，单位 $\text{m/s}^2$，当前有效窗口内样本相对于滤波输出的加权均方根波动度。
3. `weight_sum`：`double` 标量，当前前 $N_{\text{tap}}$ 个权重之和。

#### 核心算法与状态规则
1. **跨时间步历史采样队列**（初始全为 `0`）：每个采样周期到来时，将长度为 16 的历史缓冲队列向后移位 1 格，令 $x[1] = \text{raw\_accel}$，$x[k] = x_{\text{prev}}[k-1]\;(k=2..16)$。该历史缓冲必须在时间步之间持续保持。
2. **单周期内定次累加计算**（每次周期开始时以下三个累加器必须复位为 `0`）：令 $N = \text{clip}(N_{\text{tap}}, 1, 16)$，对 $k = 1, 2, \dots, N$ 顺序累加：
   - $S_w = \sum_{k=1}^{N} h_k$
   - $S_{wx} = \sum_{k=1}^{N} h_k x[k]$
   - $S_{wx2} = \sum_{k=1}^{N} h_k x[k]^2$
3. 令安全分母 $D = \max(S_w, 10^{-9})$，输出：
   $$\hat{a} = \frac{S_{wx}}{D}, \quad \sigma_w = \sqrt{\max\!\left(\frac{S_{wx2}}{D} - \hat{a}^2,\; 0\right)}, \quad \text{weight\_sum} = S_w$$

#### 验收工况
- **工况 1**：恒定输入 `raw_accel = 2.0`，任意正权重且 $S_w = 5.0$，在 $t \ge 16 T_s$ 后 `filtered_accel` 必须严格等于 `2.0`、`window_std = 0.0`。
- **工况 2**：输入为阶跃信号（$0 \to 5.0$），对比 `filter_order = 4` 与 `filter_order = 16`（均匀权重），验证阶数 4 在 4 步内收敛至 `5.0`，阶数 16 在 16 步内线性爬坡至 `5.0`。


### 建模需求 ITER-05：智能网联电动车（Eco-ACC）多步前瞻纵向速度与 SOC 滚动预测器

#### 应用背景
经济型自适应巡航（Eco-ACC）与预测性能量管理控制器需要在每个决策周期内，依据未来若干步的规划扭矩与前方高精度地图坡度序列，对车辆速度和电池荷电状态（SOC）执行多步前向滚动推演，提前预判超速或低电量风险。

#### 采样周期
离散定步长 $T_s = 0.1\,\text{s}$。

#### 输入接口
1. `v_init_mps`：`double` 标量，单位 $\text{m/s}$，当前时刻实测车速 $v_0 \ge 0$。
2. `soc_init_pct`：`double` 标量，单位 $\%$，当前时刻实测电池 $\text{SOC}_0 \in [0, 100]$。
3. `horizon_steps`：`int32` 标量，前向预测步数 $N_p \in [1, 15]$。
4. `planned_torque_nm`：`double[15]`，单位 $\text{N}\cdot\text{m}$，未来最多 15 步的轮端驱动/再生制动规划力矩序列。
5. `road_grade_rad`：`double[15]`，单位 $\text{rad}$，未来最多 15 步的道路坡度角序列（上坡为正，下坡为负）。

#### 固定车辆参数
- 整备质量 $m = 1850\,\text{kg}$；车轮半径 $r_w = 0.34\,\text{m}$
- 风阻面积乘积 $C_d A = 0.68\,\text{m}^2$；空气密度 $\rho = 1.225\,\text{kg/m}^3$
- 滚阻系数 $f_r = 0.011$；重力加速度 $g = 9.81\,\text{m/s}^2$
- 驱动效率 $\eta_{\text{drv}} = 0.88$；再生制动回收效率 $\eta_{\text{reg}} = 0.78$
- 电池标称可用能量 $E_{\text{nom}} = 60\,\text{kWh} = 2.16 \times 10^8\,\text{J}$；辅助附件功耗 $P_{\text{aux}} = 1200\,\text{W}$
- 内部前向预测步长 $\Delta t_p = 0.5\,\text{s}$

#### 输出接口
1. `v_pred_traj`：`double[15]`，单位 $\text{m/s}$，预测车速轨迹（超出 $N_p$ 的槽位保持 `0.0` 或 $v_{N_p}$）。
2. `soc_pred_traj`：`double[15]`，单位 $\%$，预测 SOC 轨迹。
3. `v_final_mps`：`double` 标量，第 $N_p$ 步结束时的预测车速。
4. `soc_min_pct`：`double` 标量，预测时域内的最低 SOC 值。

#### 核心算法与状态规则
1. 每个控制周期开始时，内部预测状态必须重置为当前实测初值：$v^{(0)} = \max(v_0, 0)$，$\text{SOC}^{(0)} = \text{clip}(\text{SOC}_0, 0, 100)$，$\text{SOC}_{\min} = \text{SOC}^{(0)}$。
2. 在单周期内按预测步 $k = 1, 2, \dots, \text{clip}(N_p, 1, 15)$ 顺序前向递推：
   - 阻力计算：$F_{\text{aero}} = \frac{1}{2} \rho C_d A (v^{(k-1)})^2$，$F_{\text{roll}} = m g f_r \cos(\alpha_k)$，$F_{\text{grade}} = m g \sin(\alpha_k)$；
   - 纵向加速度与车速更新：$a_k = \frac{T_k / r_w - F_{\text{aero}} - F_{\text{roll}} - F_{\text{grade}}}{m}$，$v^{(k)} = \max(v^{(k-1)} + a_k \Delta t_p,\; 0)$；
   - 机械功率 $P_{\text{mech}} = (T_k / r_w) \cdot v^{(k-1)}$；电池电功率：当 $P_{\text{mech}} \ge 0$ 时 $P_{\text{batt}} = P_{\text{mech}} / \eta_{\text{drv}} + P_{\text{aux}}$，否则 $P_{\text{batt}} = P_{\text{mech}} \cdot \eta_{\text{reg}} + P_{\text{aux}}$；
   - SOC 更新：$\text{SOC}^{(k)} = \text{clip}\!\left(\text{SOC}^{(k-1)} - \frac{P_{\text{batt}} \Delta t_p}{E_{\text{nom}}} \times 100,\; 0,\; 100\right)$；
   - 将 $v^{(k)}$、$\text{SOC}^{(k)}$ 写入对应输出数组的第 $k$ 个元素，并更新 $\text{SOC}_{\min} \leftarrow \min(\text{SOC}_{\min}, \text{SOC}^{(k)})$。

#### 验收工况
- **工况 1**：平路滑行（`planned_torque_nm` 全 0，`road_grade_rad` 全 0，$v_0 = 20\,\text{m/s}$, $\text{SOC}_0 = 50\%$, $N_p = 10$），验证车速单调递减、SOC 仅因 $1200\,\text{W}$ 附件功耗轻微下降约 $0.0028\%$。
- **工况 2**：长下坡再生制动（$\alpha = -0.05\,\text{rad}$，$T_k = -300\,\text{N}\cdot\text{m}$），验证 SOC 在预测轨迹中单调回升。


---

## 第二组（ITER-06 ~ ITER-10）


### 建模需求 ITER-06：车用内置式永磁同步电机（IPMSM）MTPA 最优电流在线牛顿求解器

#### 应用背景
新能源汽车驱动电机普遍采用内置式永磁同步电机（$L_d < L_q$），在给定目标电磁转矩 $T_e^*$ 时，为使铜损最小（最大转矩每安培 MTPA），最优 $d/q$ 轴电流满足隐式非线性代数方程，需在每个电流环控制周期在线迭代求解。

#### 采样周期
离散定步长 $T_s = 0.001\,\text{s}$。

#### 输入接口
1. `torque_ref_nm`：`double` 标量，单位 $\text{N}\cdot\text{m}$，目标电磁转矩 $T_e^* \in [-300, 300]$。

#### 固定电机参数
- 极对数 $p = 4$；永磁磁链 $\psi_f = 0.12\,\text{Wb}$
- $d$ 轴电感 $L_d = 0.00035\,\text{H}$；$q$ 轴电感 $L_q = 0.00085\,\text{H}$（记 $\Delta L = L_d - L_q = -0.0005\,\text{H}$）
- 最大相电流幅值 $I_{\max} = 400\,\text{A}$

#### 输出接口
1. `id_ref_a` / `iq_ref_a`：`double` 标量，单位 $\text{A}$，MTPA 最优电流指令。
2. `torque_residual_nm`：`double` 标量，单位 $\text{N}\cdot\text{m}$，求解结束时的转矩方程残差 $|T_e(i_d^*, i_q^*) - T_e^*|$。
3. `iter_used`：`int32` 标量，本周期实际执行的迭代次数。
4. `converged`：`boolean` 标量，是否满足收敛判据。

#### 核心算法与状态规则
1. **零转矩死区跳过机制**：进入求解前先判断 $|T_e^*| \ge 0.01\,\text{N}\cdot\text{m}$；若 $|T_e^*| < 0.01\,\text{N}\cdot\text{m}$，**不执行任何迭代**，直接输出 `id_ref_a = 0`, `iq_ref_a = 0`, `torque_residual_nm = 0`, `iter_used = 0`, `converged = true`。
2. 当 $|T_e^*| \ge 0.01\,\text{N}\cdot\text{m}$ 时，每周期复位并以线性近似初值 $i_q^{(0)} = \frac{T_e^*}{1.5 p \psi_f}$ 启动迭代，每次迭代执行：
   - 由 MTPA 显式关系计算对应 $i_d$（$\Delta L < 0$，保证 $i_d \le 0$）：
     $$S = \sqrt{\psi_f^2 + 4 \Delta L^2 i_q^2}, \quad i_d(i_q) = \frac{-\psi_f + S}{2 \Delta L}$$
   - 计算当前转矩及残差：
     $$T_e(i_q) = \frac{3}{2} p \left[\psi_f i_q + \Delta L\, i_d(i_q)\, i_q\right], \quad r = T_e(i_q) - T_e^*$$
   - 计算解析导数 $\frac{\mathrm{d}T_e}{\mathrm{d}i_q} = \frac{3}{2} p \left[\frac{\psi_f}{2} + \frac{\psi_f^2 + 8 \Delta L^2 i_q^2}{2 S}\right]$，并做牛顿更新（单步步长限幅 $|\Delta i_q| \le 100\,\text{A}$，且限幅 $|i_q| \le I_{\max}$）：
     $$i_q^{\text{new}} = \text{clip}\!\left(i_q - \text{clip}\!\left(\frac{r}{\mathrm{d}T_e / \mathrm{d}i_q},\; -100,\; 100\right),\; -I_{\max},\; I_{\max}\right)$$
3. **停止条件与安全上限**：只要残差 $|r| > 0.05\,\text{N}\cdot\text{m}$ 且步长 $|i_q^{\text{new}} - i_q| > 10^{-3}\,\text{A}$ 就继续迭代；单周期最多允许迭代 **`20` 次**（防死循环）。收敛后对 $(i_d, i_q)$ 做圆限幅 $\sqrt{i_d^2 + i_q^2} \le I_{\max}$。

#### 验收工况
- **工况 1**：`torque_ref_nm = 0.0`，验证 `iter_used = 0`，输出 `(0, 0)`，`converged = true`。
- **工况 2**：`torque_ref_nm = 150.0`，验证在 3–6 次迭代内收敛，`id_ref_a < 0`（充分利用磁阻转矩），`torque_residual_nm < 0.05 N·m`，且总电流幅值小于纯 $i_d=0$ 控制时的 $208.3\,\text{A}$。
- **工况 3**：`torque_ref_nm = -120.0`（再生制动），验证 `iq_ref_a < 0`、`id_ref_a < 0`、`torque_residual_nm < 0.05 N·m`。


### 建模需求 ITER-07：动力电池快充非线性端电压约束下的最大安全充电电流二分搜索器

#### 应用背景
新能源汽车直流快充过程中，电芯端电压不仅包含开路电压和欧姆压降，还随大倍率电流呈现非线性浓差极化压升。为避免析锂过压，BMS 需在单周期内求解不触发过压保护的最大允许充电电流。

#### 采样周期
离散定步长 $T_s = 0.05\,\text{s}$。

#### 输入接口
1. `v_ocv_v`：`double` 标量，单位 $\text{V}$，当前电芯开路电压（如 $3.6\text{–}4.18\,\text{V}$）。
2. `r0_ohm`：`double` 标量，单位 $\Omega$，当前温度/SOH 对应的欧姆内阻（如 $0.002\text{–}0.015\,\Omega$）。
3. `v_pol_v`：`double` 标量，单位 $\text{V}$，当前历史极化电压状态（$\ge 0$）。
4. `v_max_limit_v`：`double` 标量，单位 $\text{V}$，充电截止最高端电压（默认 `4.20`）。
5. `i_phys_max_a`：`double` 标量，单位 $\text{A}$，硬件/热管理允许的最大充电电流上限（如 `250.0`）。

#### 固定模型参数
非线性浓差极化系数 $k_{\text{nl}} = 8.0 \times 10^{-5}\,\text{V}/\text{A}^{1.5}$；端电压预测模型：
$$V_{\text{term}}(I) = V_{\text{ocv}} + I \cdot R_0 + V_{\text{pol}} + k_{\text{nl}} \cdot I^{1.5} \quad (I \ge 0)$$

#### 输出接口
1. `i_chg_limit_a`：`double` 标量，单位 $\text{A}$，允许下发的最大安全充电电流。
2. `pred_v_term_v`：`double` 标量，单位 $\text{V}$，在 `i_chg_limit_a` 下的预测端电压。
3. `iter_count`：`int32` 标量，本周期执行的二分迭代次数。
4. `converged`：`boolean` 标量，是否达到精度要求。

#### 核心算法与状态规则
1. **快速边界判定（不必要时不进入搜索）**：
   - 若 $V_{\text{term}}(0) = V_{\text{ocv}} + V_{\text{pol}} \ge V_{\max}$，静置已超压，不执行迭代，直接输出 `i_chg_limit_a = 0`, `pred_v_term_v = V_ocv + V_pol`, `iter_count = 0`, `converged = true`；
   - 若 $V_{\text{term}}(I_{\text{phys\_max}}) \le V_{\max}$，满流充电仍安全，不执行迭代，直接输出 `i_chg_limit_a = i_phys_max_a`, `pred_v_term_v = V_term(i_phys_max_a)`, `iter_count = 0`, `converged = true`。
2. 否则，每周期重置搜索区间 $[I_{\text{lo}}, I_{\text{hi}}] = [0, I_{\text{phys\_max}}]$，持续执行二分缩界：
   - 取中点 $I_{\text{mid}} = 0.5 (I_{\text{lo}} + I_{\text{hi}})$，计算 $V_{\text{mid}} = V_{\text{term}}(I_{\text{mid}})$；
   - 若 $V_{\text{mid}} \le V_{\max}$，则令 $I_{\text{lo}} \leftarrow I_{\text{mid}}$；否则令 $I_{\text{hi}} \leftarrow I_{\text{mid}}$。
3. **停止条件与安全上限**：只要区间宽度 $I_{\text{hi}} - I_{\text{lo}} > 0.1\,\text{A}$ 且 $|V_{\text{mid}} - V_{\max}| > 0.001\,\text{V}$ 就继续迭代；单周期最多迭代 **`25` 次**。最终输出保守下界 $I_{\text{lo}}$（确保绝不过压）。

#### 验收工况
- **工况 1**：$V_{\text{ocv}}=3.70, R_0=0.002, V_{\text{pol}}=0.02, V_{\max}=4.20, I_{\text{phys\_max}}=100$，验证满流端压 $<4.20$，`iter_count = 0`，直接输出 `100 A`。
- **工况 2**：$V_{\text{ocv}}=4.05, R_0=0.003, V_{\text{pol}}=0.01, V_{\max}=4.20, I_{\text{phys\_max}}=250$，验证在约 10–12 次二分内收敛至 $I_{\text{chg\_limit}} \approx 39.9\,\text{A}$，且 $V_{\text{term}}(I_{\text{chg\_limit}}) \le 4.20\,\text{V}$。


### 建模需求 ITER-08：基于 Pacejka 魔术公式的轮胎目标纵向滑移率在线反求模块

#### 应用背景
汽车 ABS/ESP/TCS 上层运动控制器输出的是所需轮胎纵向力 $F_{x,\text{des}}$，而底层滑移率跟踪控制器需要的是目标滑移率 $\kappa^*$。由于轮胎纵向力与滑移率呈强非线性饱和关系，需在单调稳定区实时反解魔术公式。

#### 采样周期
离散定步长 $T_s = 0.01\,\text{s}$。

#### 输入接口
1. `fx_des_n`：`double` 标量，单位 $\text{N}$，期望轮胎纵向力（正为驱动，负为制动）。
2. `fz_n`：`double` 标量，单位 $\text{N}$，轮胎当前垂直载荷（内部限幅 $\ge 100\,\text{N}$）。
3. `mu`：`double` 标量，路面峰值附着系数（内部限幅 $[0.1, 1.2]$）。

#### 固定 Pacejka 参数
$B = 10.0$，$C = 1.65$，$D_{\text{base}} = 1.0$，$E = 0.10$；轮胎稳定峰值滑移率边界 $\kappa_{\text{peak}} = 0.15$。正向公式：
$$F_x(\kappa) = \mu F_z D_{\text{base}} \sin\!\Big(C \arctan\!\big(B\kappa - E(B\kappa - \arctan(B\kappa))\big)\Big)$$

#### 输出接口
1. `kappa_ref`：`double` 标量，无量纲 $[-0.15, 0.15]$，反求得到的目标纵向滑移率。
2. `fx_achieved_n`：`double` 标量，单位 $\text{N}$，`kappa_ref` 对应的正向轮胎力。
3. `force_err_n`：`double` 标量，单位 $\text{N}$，最终力残差 $|F_x(\kappa_{\text{ref}}) - F_{\text{target}}|$。
4. `iter_used`：`int32` 标量，本周期迭代次数。

#### 核心算法与状态规则
1. 先计算当前峰值能力 $F_{\text{peak}} = F_x(\kappa_{\text{peak}})$，并将需求力钳位到可达区间：$F_{\text{target}} = \text{clip}(F_{x,\text{des}}, -F_{\text{peak}}, F_{\text{peak}})$。
2. 令符号 $s = \text{sign}(F_{\text{target}})$，转为对非负幅值 $F_{\text{abs}} = |F_{\text{target}}|$ 在单调区间 $[0, \kappa_{\text{peak}}]$ 上反求 $\kappa_{\text{abs}} \ge 0$。
3. 每周期复位并在单调区间 $[0, \kappa_{\text{peak}}]$ 内至少评估一次：采用区间保护的二分法或牛顿-二分混合迭代更新 $\kappa_{\text{abs}}$，每次迭代计算正向魔术公式 $F_x(\kappa_{\text{abs}})$ 与残差 $e = |F_x(\kappa_{\text{abs}}) - F_{\text{abs}}|$。
4. **停止条件与安全上限**：当残差 $e \le 5.0\,\text{N}$ 或区间/步长 $|\Delta \kappa| \le 10^{-4}$ 时停止迭代；单周期最多迭代 **`15` 次**。最终还原符号 $\kappa_{\text{ref}} = s \cdot \kappa_{\text{abs}}$。

#### 验收工况
- **工况 1**：$F_z = 4000\,\text{N}$, $\mu = 0.85$, $F_{x,\text{des}} = 2000\,\text{N}$，验证反求出的 `kappa_ref` 回代魔术公式后误差 $< 5\,\text{N}$。
- **工况 2**：$F_{x,\text{des}} = -5000\,\text{N}$（超过峰值能力），验证自动钳位至峰值力并输出 `kappa_ref = -0.15`，不会发散或进入不稳定下滑区。


### 建模需求 ITER-09：AEB 考虑制动建压延迟与风阻的动态步进精准停车距离预测器

#### 应用背景
AEB 触发时机若按理想恒定减速度估算，在高速下因忽略空气阻力会偏保守，在低速下因忽略液压建压延迟会偏冒进。需在当前时刻内部以小步长持续推演车辆直至完全停稳，精确输出停车距离与停车时间。

#### 采样周期
离散定步长 $T_s = 0.02\,\text{s}$。

#### 输入接口
1. `v0_mps`：`double` 标量，单位 $\text{m/s}$，当前车速。
2. `a_brake_cmd`：`double` 标量，单位 $\text{m/s}^2$，目标制动减速度幅值（正值，如 $8.0\,\text{m/s}^2$）。
3. `brake_delay_s`：`double` 标量，单位 $\text{s}$，执行器纯延迟时间（如 $0.15\,\text{s}$）。
4. `brake_jerk_mps3`：`double` 标量，单位 $\text{m/s}^3$，制动减速度建立斜率（正值，如 $25.0\,\text{m/s}^3$）。
5. `road_grade_rad`：`double` 标量，单位 $\text{rad}$，道路坡度（上坡为正，下坡为负）。

#### 固定参数
- 质量 $m = 1800\,\text{kg}$；风阻系数项 $\rho C_d A / 2 = 0.42\,\text{kg/m}$；滚阻系数 $f_r = 0.012$；重力加速度 $g = 9.81\,\text{m/s}^2$
- 内部积分步长 $\Delta t = 0.05\,\text{s}$
- 停稳速度阈值 $v_{\text{stop}} = 0.05\,\text{m/s}$；最大预测步数 `300` 步（对应 $15\,\text{s}$）

#### 输出接口
1. `stop_distance_m`：`double` 标量，单位 $\text{m}$，精确预测停车距离。
2. `stop_time_s`：`double` 标量，单位 $\text{s}$，精确预测停稳耗时。
3. `steps_taken`：`int32` 标量，实际积分步数。
4. `fully_stopped`：`boolean` 标量，在最大步数上限内是否已停稳。

#### 核心算法与状态规则
1. 若初始车速 $v_0 \le v_{\text{stop}}$，**不执行积分步骤**，直接输出 `stop_distance_m = 0`, `stop_time_s = 0`, `steps_taken = 0`, `fully_stopped = true`。
2. 否则，每周期重置内部状态 $(v = v_0,\; s = 0,\; t = 0)$，只要当前预测速度 $v > v_{\text{stop}}$ 且步数未达 `300` 就持续步进：
   - 时间中点 $t_{\text{mid}} = t + 0.5 \Delta t$；
   - 实际制动减速度：若 $t_{\text{mid}} \le t_{\text{delay}}$ 则 $a_{\text{act}} = 0$；否则按斜率爬升并上限钳位 $a_{\text{act}} = \min\!\big(j_{\text{brake}} (t_{\text{mid}} - t_{\text{delay}}),\; a_{\text{cmd}}\big)$；
   - 总减速度：$a_{\text{tot}} = a_{\text{act}} + \frac{0.42 v^2}{m} + g (f_r \cos\theta + \sin\theta)$；
   - 若 $v - a_{\text{tot}} \Delta t \le 0$（本步内停稳）：按末段精确停稳时间 $\Delta t_{\text{eff}} = v / \max(a_{\text{tot}}, 10^{-3})$ 更新 $s \leftarrow s + 0.5 v \Delta t_{\text{eff}}$，$t \leftarrow t + \Delta t_{\text{eff}}$，$v \leftarrow 0$；
   - 否则：$v_{\text{next}} = v - a_{\text{tot}} \Delta t$，$s \leftarrow s + 0.5 (v + v_{\text{next}}) \Delta t$，$t \leftarrow t + \Delta t$，$v \leftarrow v_{\text{next}}$。
3. 结束时若 $v \le v_{\text{stop}}$ 则 `fully_stopped = true`，否则为 `false`。

#### 验收工况
- **工况 1**：$v_0 = 0\,\text{m/s}$，验证 `steps_taken = 0`，`stop_distance_m = 0`，`fully_stopped = true`。
- **工况 2**：平路 $v_0 = 20\,\text{m/s}$, $a_{\text{cmd}}=8.0$, $t_{\text{delay}}=0.2$, $j_{\text{brake}}=20.0$，验证纯延迟阶段滑行约 $4\,\text{m}$、建压阶段约 $0.4\,\text{s}$，总 `stop_distance_m` 显著大于理想值 $20^2/(2\times 8)=25\,\text{m}$（约 $31\text{–}33\,\text{m}$），`fully_stopped = true`。


### 建模需求 ITER-10：电动汽车液冷热管理回路（水泵-冷板管网）非线性流量平衡求解器

#### 应用背景
电池液冷系统中，电子水泵扬程随流量下降，而冷板与比例阀的流阻随温度（冷却液运动黏度 $\nu(T)$）与流量非线性上升。控制器需根据实时水泵转速、冷却液温度与比例阀开度，在线求取稳态平衡冷却液流量。

#### 采样周期
离散定步长 $T_s = 0.1\,\text{s}$。

#### 输入接口
1. `pump_speed_rpm`：`double` 标量，单位 $\text{rpm}$，水泵转速 $\omega_p \in [0, 6000]$。
2. `coolant_temp_c`：`double` 标量，单位 $^\circ\text{C}$，冷却液温度 $T_c \in [-20, 80]$。
3. `valve_opening`：`double` 标量，无量纲 $[0.1, 1.0]$，节流阀开度 $\phi$（内部下限钳位 $0.1$）。

#### 物理方程
- 冷却液相对黏度因子：$\nu_{\text{rel}}(T_c) = \exp(-0.025 (T_c - 20))$
- 水泵压升（$\text{Pa}$，记 $\tilde{\omega} = \omega_p / 3000$）：
  $$\Delta P_{\text{pump}}(Q) = 80000\,\tilde{\omega}^2 - 4000\,\tilde{\omega}\,Q - 3500\,Q^2$$
- 管网阻降（$\text{Pa}$，$Q$ 单位 $\text{L/s}$）：
  $$\Delta P_{\text{sys}}(Q) = 12000\,\nu_{\text{rel}}\,Q + 9000\,Q^2 + \frac{2500}{\phi^2}\,Q^{1.8}$$

#### 输出接口
1. `flow_rate_lps`：`double` 标量，单位 $\text{L/s}$，平衡体积流量 $Q^*$。
2. `pressure_drop_pa`：`double` 标量，单位 $\text{Pa}$，平衡工作点压降 $\Delta P_{\text{sys}}(Q^*)$。
3. `residual_pa`：`double` 标量，单位 $\text{Pa}$，最终压力残差 $|\Delta P_{\text{pump}}(Q^*) - \Delta P_{\text{sys}}(Q^*)|$。
4. `iter_used`：`int32` 标量，迭代次数。
5. `converged`：`boolean` 标量，收敛标志。

#### 核心算法与状态规则
1. 若 `pump_speed_rpm <= 10.0`，跳过迭代，直接输出 `flow_rate_lps = 0`, `pressure_drop_pa = 0`, `residual_pa = 0`, `iter_used = 0`, `converged = true`。
2. 否则，令不平衡函数 $g(Q) = \Delta P_{\text{pump}}(Q) - \Delta P_{\text{sys}}(Q)$（在 $Q \ge 0$ 上严格单调递减，且 $g(0) > 0$）。每周期复位并在物理区间 $[0, Q_{\max}]$（如 $Q_{\max} = 5.0\,\tilde{\omega}$）上使用二分法或阻尼牛顿法迭代更新 $Q$。
3. **停止条件与安全上限**：只要 $|g(Q)| > 50.0\,\text{Pa}$ 且 $|\Delta Q| > 10^{-4}\,\text{L/s}$ 就继续求解，单周期最多允许 **`30` 次**迭代。

#### 验收工况
- **工况 1**：$\omega_p = 3000\,\text{rpm}$, $T_c = 20\,^\circ\text{C}$, $\phi = 1.0$，验证 `residual_pa < 50 Pa`，`converged = true`，平衡流量约 $1.6\text{–}1.9\,\text{L/s}$。
- **工况 2**：保持转速不变将温度降至 $-10\,^\circ\text{C}$（低温黏度激增）或将阀开度关小至 `0.3`，验证平衡流量明显下降且工作点压降升高，`residual_pa < 50 Pa`。


---

## 第三组（ITER-11 ~ ITER-15）


### 建模需求 ITER-11：四轮独立电驱车辆（4WD）全轮非线性轮胎滑移率实时联合反求模块

#### 应用背景
四轮独立扭矩矢量与防滑控制系统中，底盘运动层输出四轮各自期望纵向力，执行层需在同一控制周期内逐轮完成考虑载荷转移与局部路面附着差异的非线性滑移率反求，并统计全局求解负荷与一致性标志。

#### 采样周期
离散定步长 $T_s = 0.01\,\text{s}$。

#### 输入接口
1. `fx_des_4w`：`double[4]`，单位 $\text{N}$，四轮期望纵向力 `[FL, FR, RL, RR]`。
2. `fz_4w`：`double[4]`，单位 $\text{N}$，四轮实时垂向载荷（每轮内部下限钳位 $100\,\text{N}$）。
3. `mu_4w`：`double[4]`，四轮各自路面峰值附着系数（对开路面左右两侧可不同，限幅 $[0.1, 1.2]$）。

#### 固定参数
- Pacejka 纵向轮胎参数：$B = 10.0, C = 1.65, D_{\text{base}} = 1.0, E = 0.10$
- 正向公式：$F_x(\kappa) = \mu F_z D_{\text{base}} \sin\!\Big(C \arctan\!\big(B\kappa - E(B\kappa - \arctan(B\kappa))\big)\Big)$
- 稳定峰值滑移率边界：$\kappa_{\text{peak}} = 0.15$
- 单轮容许残差：$5.0\,\text{N}$；单轮步长容差：$10^{-4}$；单轮最大迭代次数：`15` 次

#### 输出接口
1. `kappa_ref_4w`：`double[4]`，四轮目标滑移率指令。
2. `fx_achieved_4w`：`double[4]`，单位 $\text{N}$，四轮实际可达纵向力。
3. `total_iters`：`int32` 标量，本周期四个车轮累计执行的内层迭代总次数。
4. `all_converged`：`boolean` 标量，仅当全部 4 个车轮均满足收敛容差时为真。

#### 核心算法与状态规则
1. **外层轮询**：每个周期内按车轮编号 $w = 1, 2, 3, 4$ 顺序遍历四个车轮；周期开始时清零总迭代计数 `total_iters = 0` 并置 `all_converged = true`。
2. **内层非线性反求**：对当前遍历到的第 $w$ 个车轮，先以本轮 $(F_{z,w}, \mu_w)$ 计算峰值能力 $F_{\text{peak},w} = F_x(\kappa_{\text{peak}})$ 并钳位目标力 $F_{\text{target},w} = \text{clip}(F_{x,\text{des},w}, -F_{\text{peak},w}, F_{\text{peak},w})$；随后**必须重置内层求解状态**（不得残留上一车轮的搜索区间或初值），在单调区间 $[0, \kappa_{\text{peak}}]$ 内迭代反求滑移率幅值，直至误差 $\le 5.0\,\text{N}$ 或区间/步长 $\le 10^{-4}$ 或达到 `15` 次上限。
3. 还原符号并写入 `kappa_ref_4w[w]`、`fx_achieved_4w[w]`，将本轮实际迭代次数累加到 `total_iters`，并与 `all_converged` 做逻辑与聚合。

#### 验收工况
- **工况 1**：对开路面制动（左轮 $\mu=0.30$、右轮 $\mu=0.85$，载荷前重后轻 `[5000, 5000, 3000, 3000]`，四轮均请求 `-2500 N`），验证左前/左后轮自动钳位到各自低附着峰值力且滑移率达 `-0.15`，右前/右后轮精准反求到对应中间滑移率，所有车轮误差均 $<5\,\text{N}$，`all_converged = true`。


### 建模需求 ITER-12：多串动力电池考虑单体差异的整包木桶短板快充电流在线定界模块

#### 应用背景
动力电池在长期服役后，各串联电芯的 SOC、温度和内阻出现明显不一致性。快充时必须以“最先触及过压上限的那一节短板电芯”作为整包安全上限。控制器需在单周期内扫描全部有效电芯，对每节电芯分别反解其非线性端电压方程，找出全局最小安全充电电流及瓶颈电芯编号。

#### 采样周期
离散定步长 $T_s = 0.1\,\text{s}$。

#### 输入接口
1. `active_cells`：`int32` 标量，有效串联电芯数量 $N_{\text{cell}} \in [1, 12]$。
2. `cell_ocv`：`double[12]`，单位 $\text{V}$，各电芯开路电压。
3. `cell_r0`：`double[12]`，单位 $\Omega$，各电芯实时欧姆内阻。
4. `cell_vpol`：`double[12]`，单位 $\text{V}$，各电芯实时极化电压。
5. `i_phys_max`：`double` 标量，单位 $\text{A}$，充电桩及线束最大物理电流上限。

#### 固定参数
- 单体截止电压：$V_{\max} = 4.20\,\text{V}$
- 非线性极化系数：$k_{\text{nl}} = 8.0 \times 10^{-5}\,\text{V}/\text{A}^{1.5}$
- 单体电压模型：$V_i(I) = V_{\text{ocv},i} + I R_{0,i} + V_{\text{pol},i} + k_{\text{nl}} I^{1.5}$
- 单电芯二分容差：$0.1\,\text{A}$ 或 $0.001\,\text{V}$；单电芯最大迭代次数：`20` 次

#### 输出接口
1. `pack_i_chg_limit`：`double` 标量，单位 $\text{A}$，整包允许的最大安全充电电流（所有有效电芯限值的最小值）。
2. `bottleneck_cell_idx`：`int32` 标量，决定整包限流的短板电芯 1 基编号。
3. `cell_i_limits`：`double[12]`，单位 $\text{A}$，各电芯单独计算出的安全充电电流数组（无效槽位填 `0.0`）。
4. `total_search_iters`：`int32` 标量，本周期所有电芯累计的二分搜索总步数。

#### 核心算法与状态规则
1. **外层电芯遍历**：每周期开始初始化 `pack_i_chg_limit = i_phys_max`, `bottleneck_cell_idx = 1`, `total_search_iters = 0`，按序号 $i = 1, 2, \dots, \text{clip}(N_{\text{cell}}, 1, 12)$ 顺序遍历每节有效电芯。
2. **内层单电芯条件二分搜索**：对第 $i$ 节电芯，先检查 $I=0$ 和 $I=I_{\text{phys\_max}}$ 两端边界（静置超压直接得 `0`，满流未超压直接得 `i_phys_max`，均为 0 次迭代）；若需搜索，**必须重置搜索区间**为 $[0, I_{\text{phys\_max}}]$ 并持续二分缩界至精度达标或达到 `20` 次上限，取保守下界作为 $I_{\text{lim},i}$。
3. 写入 `cell_i_limits[i]`，累加 `total_search_iters`；若 $I_{\text{lim},i} < \text{pack\_i\_chg\_limit}$，更新整包限值及 `bottleneck_cell_idx = i`。

#### 验收工况
- **工况 1**：`active_cells = 6`，其中 5 节电芯 $V_{\text{ocv}}=3.95, R_0=0.0025, V_{\text{pol}}=0.01$，唯独第 4 节老化电芯 $V_{\text{ocv}}=4.06, R_0=0.005, V_{\text{pol}}=0.02$，`i_phys_max = 200`（后 6 节填入极端干扰值）。验证精准识别 `bottleneck_cell_idx = 4`，`pack_i_chg_limit` 约为 $22\text{–}24\,\text{A}$，且所有 6 节有效电芯在整包限流下的预测端压均 $\le 4.20\,\text{V}$。


### 建模需求 ITER-13：智能驾驶多候选紧急制动方案在线精确推演与安全最优决策器

#### 应用背景
面对突发前方静止障碍物，ADAS 纵向决策层生成多条候选制动策略（从舒适缓刹到极限满刹，对应不同响应延迟、建压斜率与目标减速度）。系统需在当前周期内逐条精确推演每条策略的真实停稳距离，选出既能避撞（留有足够安全余量）又尽可能减少乘员冲击的最优方案。

#### 采样周期
离散定步长 $T_s = 0.05\,\text{s}$。

#### 输入接口
1. `v0_mps`：`double` 标量，单位 $\text{m/s}$，当前自车车速。
2. `dist_to_obs_m`：`double` 标量，单位 $\text{m}$，当前距前方障碍物纵向距离。
3. `road_grade_rad`：`double` 标量，单位 $\text{rad}$，道路坡度（上坡为正，下坡为负）。
4. `cand_count`：`int32` 标量，候选制动策略数量 $M \in [1, 8]$。
5. `cand_decel`：`double[8]`，单位 $\text{m/s}^2$，各候选策略目标减速度幅值。
6. `cand_delay`：`double[8]`，单位 $\text{s}$，各候选策略延迟时间。
7. `cand_jerk`：`double[8]`，单位 $\text{m/s}^3$，各候选策略建压斜率。

#### 固定参数
- 安全最小剩余车距：$d_{\text{safe}} = 2.0\,\text{m}$
- 车辆参数：$m = 1800\,\text{kg}$，风阻系数项 $\rho C_d A/2 = 0.42\,\text{kg/m}$，滚阻 $f_r = 0.012$，$g = 9.81\,\text{m/s}^2$
- 内部积分步长：$\Delta t = 0.05\,\text{s}$；停稳速度阈值：$0.05\,\text{m/s}$；单方案最大步数：`200` 步
- 舒适性代价函数：$J_m = 1.0 \cdot a_m^2 + 0.05 \cdot j_m$

#### 输出接口
1. `best_cand_idx`：`int32` 标量，选中的最优策略 1 基索引。
2. `best_stop_dist_m`：`double` 标量，单位 $\text{m}$，最优策略对应的预测停车距离。
3. `collision_avoidable`：`boolean` 标量，是否存在至少一条策略满足 $d_{\text{obs}} - s_{\text{stop},m} \ge d_{\text{safe}}$。
4. `all_stop_dists`：`double[8]`，单位 $\text{m}$，各候选策略的预测停车距离数组（无效槽位填 `0.0`）。

#### 核心算法与状态规则
1. **外层策略遍历**：每周期开始复位选优状态，顺序评估 $m = 1, 2, \dots, \text{clip}(M, 1, 8)$ 条候选制动策略。
2. **内层停稳步进积分**：对第 $m$ 条策略，**必须重置积分初值**为 $(v=v_0, s=0, t=0)$；只要当前预测车速 $v > 0.05\,\text{m/s}$ 且步数 $< 200$，按延迟 $t_{d,m}$、斜坡建压 $j_m$、目标减速度 $a_m$、风阻与坡度持续前向积分（末步停稳精确截断），得到 $s_{\text{stop},m}$ 并写入 `all_stop_dists[m]`。
3. **分级择优准则**：
   - 优先在所有满足安全余量（$d_{\text{obs}} - s_{\text{stop},m} \ge d_{\text{safe}}$）的可行策略中，选择舒适性代价 $J_m$ 最小的一条，并置 `collision_avoidable = true`；
   - 若没有任何一条策略满足安全余量，则退化为选择停车距离 $s_{\text{stop},m}$ 最短的极限避险策略，置 `collision_avoidable = false`。

#### 验收工况
- **工况 1**：平路 $v_0 = 20\,\text{m/s}$, $d_{\text{obs}} = 45\,\text{m}$，`cand_count = 4`，`cand_decel = [3.0, 5.0, 7.0, 9.0]`，`cand_delay = [0.2, 0.2, 0.15, 0.1]`，`cand_jerk = [10, 15, 25, 40]`。策略 1（约 $69.7\,\text{m}$）与策略 2（约 $45.7\,\text{m}$）均无法满足 $2\,\text{m}$ 安全余量，策略 3（约 $33.5\,\text{m}$）与策略 4（约 $25.9\,\text{m}$）可行，验证选中舒适性代价最低的可行策略 `3`（`collision_avoidable = true`）。
- **工况 2**：将 $d_{\text{obs}}$ 缩至 `22 m`（全部策略均无法完全避撞），验证 `collision_avoidable = false` 且自动退化选中停车距离最短的策略 `4`。


### 建模需求 ITER-14：动力电池多并联电芯支路等端电压非线性分流求解器

#### 应用背景
新能源电池模组常由多节电芯并联组成（如 4P–8P），各并联支路因位置散热不均与老化离散，开路电压 $V_{\text{ocv},j}$、内阻 $R_j$ 与非线性过电势系数不同，导致整包充放电电流在各并联支路间分配不均（甚至在静置时产生支路间环流）。在稳态约束下，所有并联支路满足“公共母线端电压相等”且“支路电流代数和等于整包总电流”的耦合非线性方程，需实时求解公共母线电压与各支路真实电流。

#### 采样周期
离散定步长 $T_s = 0.1\,\text{s}$。

#### 输入接口
1. `branch_count`：`int32` 标量，并联支路数量 $N_p \in [2, 8]$。
2. `i_pack_total_a`：`double` 标量，单位 $\text{A}$，整包需求总电流（放电为正，充电为负）。
3. `branch_ocv_v`：`double[8]`，单位 $\text{V}$，各并联支路开路电压。
4. `branch_r_ohm`：`double[8]`，单位 $\Omega$，各并联支路线性内阻（正值，如 $0.004\text{–}0.012\,\Omega$）。
5. `branch_knl`：`double[8]`，单位 $\text{V}/\text{A}^2$，各支路二次非线性压降系数（非负，如 $2\times 10^{-5}$）。

#### 单支路压降反函数关系
对于任意试探公共端电压 $V_{\text{bus}}$，第 $j$ 条支路压差 $\Delta V_j = V_{\text{ocv},j} - V_{\text{bus}}$，稳态支路放电电流 $I_j$ 满足 $\Delta V_j = R_j I_j + k_{\text{nl},j}\, \text{sign}(I_j)\, I_j^2$，由求根公式得：
$$I_j(V_{\text{bus}}) = \text{sign}(\Delta V_j) \cdot \frac{-R_j + \sqrt{R_j^2 + 4 k_{\text{nl},j} |\Delta V_j|}}{2 k_{\text{nl},j}}$$
（当 $k_{\text{nl},j} < 10^{-12}$ 时退化为线性关系 $I_j = \Delta V_j / R_j$）。

#### 输出接口
1. `v_bus_v`：`double` 标量，单位 $\text{V}$，求解得到的平衡母线端电压 $V_{\text{bus}}^*$。
2. `branch_currents_a`：`double[8]`，单位 $\text{A}$，各并联支路实际电流（无效支路为 `0.0`）。
3. `max_abs_branch_i_a`：`double` 标量，单位 $\text{A}$，各有效支路电流绝对值的最大值（监测过流支路）。
4. `kcl_residual_a`：`double` 标量，单位 $\text{A}$，基尔霍夫电流守恒残差 $\left|\sum_{j=1}^{N_p} I_j - I_{\text{pack}}\right|$。
5. `outer_iters`：`int32` 标量，外层母线电压求解迭代次数。

#### 核心算法与状态规则
1. **外层母线电压条件收敛求解**：总电流函数 $S(V_{\text{bus}}) = \sum_{j=1}^{N_p} I_j(V_{\text{bus}})$ 关于 $V_{\text{bus}}$ 严格单调递减。每周期复位并在物理电压区间 $[V_{\text{lo}}, V_{\text{hi}}] = [2.0, 5.0]\,\text{V}$ 上对 $V_{\text{bus}}$ 执行二分搜索迭代，持续缩小区间直至电流守恒残差 $|S(V_{\text{bus}}) - I_{\text{pack}}| \le 0.05\,\text{A}$ 或电压区间宽度 $\le 10^{-4}\,\text{V}$ 或达到最大迭代次数 `25` 次。
2. **内层支路定次遍历与求和**：在外层的每一次试探电压 $V_{\text{bus}}^{(k)}$ 下，**必须先清零内层总电流累加器与最大电流值**，按 $j = 1, 2, \dots, \text{clip}(N_p, 2, 8)$ 顺序遍历每条有效支路，计算 $I_j(V_{\text{bus}}^{(k)})$，记录到输出电流数组、更新 `max_abs_branch_i_a`，并累加得到 $S(V_{\text{bus}}^{(k)})$ 返回外层判断是否调高或调低试探电压。

#### 验收工况
- **工况 1**：`branch_count = 4`，4 条支路参数完全一致（$V_{\text{ocv}}=3.80, R=0.005, k_{\text{nl}}=2\times 10^{-5}$），总放电电流 `i_pack_total_a = 120 A`，验证每条支路严格分得 `30.0 A`，`kcl_residual_a < 0.05 A`。
- **工况 2**：静置环流测试（`i_pack_total_a = 0 A`），支路 1 的 $V_{\text{ocv}}=3.85\,\text{V}$，支路 2–4 的 $V_{\text{ocv}}=3.80\,\text{V}$；验证支路 1 输出正向放电电流、支路 2–4 吸收负向充电环流，四路电流代数和精准为 `0`（残差 $<0.05\,\text{A}$）。


### 建模需求 ITER-15：四轮独立电驱汽车（4WD）全局能耗最优（KKT 拉格朗日乘子）有约束扭矩分配求解器

#### 应用背景
四轮轮毂电机各电机的铜损（与力矩平方成正比）及铁损/机械摩擦损耗（与力矩线性相关）系数随实时温度与转速各异，且受热限与附着上下界约束。需在单控制周期内求解带盒式约束的二次规划问题：
$$\min_{T_1,\dots,T_4} \sum_{i=1}^{4} \left(\frac{1}{2}\alpha_i T_i^2 + \beta_i T_i\right) \quad \text{满足} \quad \sum_{i=1}^{4} T_i = T_{\text{tot}}, \quad T_{\min,i} \le T_i \le T_{\max,i}$$
根据 KKT 最优性条件，存在唯一最优标量拉格朗日乘子 $\lambda^*$ 使得各轮最优扭矩满足投影表达式 $T_i(\lambda) = \text{clip}\!\left(\frac{\lambda - \beta_i}{\alpha_i},\; T_{\min,i},\; T_{\max,i}\right)$，且总输出力矩 $S(\lambda) = \sum_{i=1}^4 T_i(\lambda)$ 关于 $\lambda$ 单调非减。

#### 采样周期
离散定步长 $T_s = 0.01\,\text{s}$。

#### 输入接口
1. `total_torque_req`：`double` 标量，单位 $\text{N}\cdot\text{m}$，整车总需求轮端力矩 $T_{\text{tot}}$。
2. `alpha_quad`：`double[4]`，各轮二次损耗系数 $\alpha_i > 0$（如 `[0.012, 0.012, 0.008, 0.008]`）。
3. `beta_lin`：`double[4]`，各轮线性损耗系数 $\beta_i$（如 `[0.5, 0.5, 0.3, 0.3]`）。
4. `t_min` / `t_max`：`double[4]`，单位 $\text{N}\cdot\text{m}$，四轮各自力矩下限与上限。

#### 输出接口
1. `opt_torques`：`double[4]`，单位 $\text{N}\cdot\text{m}$，全局能耗最优的四轮扭矩指令。
2. `total_loss`：`double` 标量，最优分配方案对应的目标损耗函数值 $\sum_{i=1}^4 (\frac{1}{2}\alpha_i T_i^2 + \beta_i T_i)$。
3. `lambda_star`：`double` 标量，收敛得到的最优拉格朗日乘子 $\lambda^*$。
4. `torque_err`：`double` 标量，单位 $\text{N}\cdot\text{m}$，实际总分配力矩与可行目标力矩的偏差 $|S(\lambda^*) - T_{\text{feas}}|$。
5. `outer_iters`：`int32` 标量，外层乘子搜索迭代次数。

#### 核心算法与状态规则
1. **可行性预钳位与上下界构造**：计算四轮最小/最大总能力 $T_{\text{sum,min}} = \sum_{i=1}^4 T_{\min,i}$、$T_{\text{sum,max}} = \sum_{i=1}^4 T_{\max,i}$，将目标力矩钳位至可达范围 $T_{\text{feas}} = \text{clip}(T_{\text{tot}}, T_{\text{sum,min}}, T_{\text{sum,max}})$；构造外层乘子初始搜索包络 $\lambda_{\text{lo}} = \min_i (\alpha_i T_{\min,i} + \beta_i) - 1.0$、$\lambda_{\text{hi}} = \max_i (\alpha_i T_{\max,i} + \beta_i) + 1.0$。
2. **外层拉格朗日乘子条件收敛搜索**：每周期复位并在 $[\lambda_{\text{lo}}, \lambda_{\text{hi}}]$ 上对 $\lambda$ 执行二分迭代，比较当前总力矩 $S(\lambda_{\text{mid}})$ 与 $T_{\text{feas}}$ 来收缩区间，直至 $|S(\lambda_{\text{mid}}) - T_{\text{feas}}| \le 0.1\,\text{N}\cdot\text{m}$ 或区间宽度 $\lambda_{\text{hi}} - \lambda_{\text{lo}} \le 10^{-4}$ 或达到最大迭代次数 `25` 次。
3. **内层四轮定次投影与损耗汇总**：在外层每次试探 $\lambda_{\text{mid}}$ 时，**必须先将内层总力矩累加器与总损耗累加器清零**，按车轮序号 $i = 1, 2, 3, 4$ 顺序计算每轮投影扭矩 $T_i(\lambda_{\text{mid}}) = \text{clip}\!\left(\frac{\lambda_{\text{mid}} - \beta_i}{\alpha_i},\; T_{\min,i},\; T_{\max,i}\right)$，写入 `opt_torques[i]`，并累加 $S(\lambda_{\text{mid}})$ 与 `total_loss`。

#### 验收工况
- **工况 1（无饱和解析校验）**：`total_torque_req = 400`，`alpha = [0.02, 0.02, 0.01, 0.01]`，`beta = [0, 0, 0, 0]`，`t_max = [300,300,300,300]`，`t_min = [-300,-300,-300,-300]`。理论最优解应按 $1/\alpha_i$ 比例分配：`[66.67, 66.67, 133.33, 133.33]`，`lambda_star ≈ 1.3333`，`torque_err < 0.1 N·m`。
- **工况 2（含后轴限幅饱和）**：保持参数不变，将后轮上限压低至 `t_max = [300, 300, 100, 100]`。验证后轮自动钳位在 `100`，剩余 200 由前两轮各承担 `100`（`[100, 100, 100, 100]`），且 `total_loss` 低于任意其他可行分配方案。
