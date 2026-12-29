# 建模需求 ITER-01：电动汽车 BMS 多串电芯在线巡检统计与被动均衡策略模块

## 应用背景
纯电动汽车电池管理系统（BMS）需适配不同串数配置的电池模组（最多 16 串），在每个控制周期内对所有实际在线电芯进行压差统计、温度巡检与被动均衡开关决策。

## 采样周期
离散定步长 $T_s = 0.1\,\text{s}$。

## 输入接口
1. `cell_voltages`：`double[16]`，单位 $\text{V}$，16 路电芯采集电压（超出有效串数的槽位为无效占位数据）。
2. `cell_temps`：`double[16]`，单位 $^\circ\text{C}$，16 路电芯温度。
3. `active_cell_count`：`int32` 标量，当前模组实际有效电芯串数 $N_{\text{cell}} \in [0, 16]$。
4. `bal_enable`：`boolean` 标量，整包均衡总使能信号。

## 固定参数
- 均衡开启压差阈值：$\Delta V_{\text{th}} = 0.03\,\text{V}$
- 均衡最高允许温度：$T_{\text{bal,max}} = 55\,^\circ\text{C}$
- 单通道均衡泄放电阻：$R_{\text{bal}} = 33\,\Omega$
- 电芯过压阈值：$V_{\text{ov}} = 4.20\,\text{V}$

## 输出接口
1. `pack_voltage`：`double` 标量，单位 $\text{V}$，所有有效电芯串联总电压。
2. `v_max` / `v_min`：`double` 标量，单位 $\text{V}$，有效电芯最高/最低电压。
3. `v_max_idx` / `v_min_idx`：`int32` 标量，最高/最低电压对应的电芯编号（1 基索引；无有效电芯时输出 `0`）。
4. `bal_cmd`：`double[16]`，每节电芯均衡开关命令（`1.0` 开启，`0.0` 关闭；无效槽位强制为 `0.0`）。
5. `total_bal_power_w`：`double` 标量，单位 $\text{W}$，本周期整包均衡泄放总功率。
6. `ov_cell_count`：`int32` 标量，电压超过 $V_{\text{ov}}$ 的有效电芯数量。

## 核心算法与状态规则
1. 每个采样周期开始时，统计量必须重新初始化，不得累加保留上一时间步的统计结果。
2. 当 `active_cell_count <= 0` 时，直接输出全零结果（`pack_voltage = 0`, `v_max = 0`, `v_min = 0`, `v_max_idx = 0`, `v_min_idx = 0`, `bal_cmd = 全0`, `total_bal_power_w = 0`, `ov_cell_count = 0`）。
3. 当 `active_cell_count >= 1`（先限幅至 $[1, 16]$）时，在单周期内按电芯序号 $i = 1, 2, \dots, N_{\text{cell}}$ 顺序处理：
   - 累加串联总压：$V_{\text{pack}} \leftarrow V_{\text{pack}} + V_i$；
   - 递推更新最大/最小电压及对应 1 基索引 `v_max_idx`、`v_min_idx`；
   - 若 $V_i > V_{\text{ov}}$，过压计数 `ov_cell_count` 加 `1`。
4. 基于本周期得到的最低电压 $V_{\min}$，对 $i = 1, \dots, N_{\text{cell}}$ 判定均衡开关：仅当 `bal_enable` 为真、$V_i - V_{\min} > \Delta V_{\text{th}}$ 且 $T_i < T_{\text{bal,max}}$ 时，令 `bal_cmd[i] = 1.0`，并累加泄放功率 $P_{\text{bal}} \leftarrow P_{\text{bal}} + V_i^2 / R_{\text{bal}}$；否则 `bal_cmd[i] = 0.0`。超出 $N_{\text{cell}}$ 的槽位保持 `0.0`。

## 验收工况
- **工况 1**：`active_cell_count = 8`，前 8 节电压为 `[3.80, 3.85, 3.82, 3.90, 3.79, 4.21, 3.81, 3.84]`（后 8 节填入干扰值 `5.0`），温度均为 $30\,^\circ\text{C}$，`bal_enable = true`。验证 `v_min = 3.79`（索引 `5`）、`v_max = 4.21`（索引 `6`）、`ov_cell_count = 1`、`pack_voltage = 31.02 V`，且后 8 节干扰值完全不参与统计与均衡。
- **工况 2**：将电芯 6 温度升至 $60\,^\circ\text{C}$，验证其 `bal_cmd[6]` 立即关闭为 `0.0`，`total_bal_power_w` 相应下降。
- **工况 3**：将 `active_cell_count = 0`，验证无越界错误并输出全零安全值。
