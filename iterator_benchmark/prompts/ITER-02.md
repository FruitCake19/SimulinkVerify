# 建模需求 ITER-02：前向毫米波雷达动态目标筛选与本车道最危险目标（CIPV）TTC 解算器

## 应用背景
ADAS 纵向主动安全系统（FCW/AEB）每个雷达帧收到动态数量的检测目标，需在单周期内完成本车道有效威胁目标筛选与最小碰撞时间（TTC）识别。

## 采样周期
离散定步长 $T_s = 0.05\,\text{s}$。

## 输入接口
1. `target_count`：`int32` 标量，当前帧雷达有效输出目标总数 $N_{\text{det}} \in [0, 20]$。
2. `range_x`：`double[20]`，单位 $\text{m}$，目标相对自车纵向距离。
3. `lat_y`：`double[20]`，单位 $\text{m}$，目标相对自车中心线横向偏移。
4. `rel_vx`：`double[20]`，单位 $\text{m/s}$，目标相对自车纵向速度（负值表示正在接近）。
5. `confidence`：`double[20]`，无量纲 $[0, 1]$，目标检测置信度。

## 固定参数
- 车道半宽：$W_{\text{half}} = 1.85\,\text{m}$
- 最小有效置信度：$c_{\min} = 0.60$
- 最小有效接近相对速度阈值：$v_{\text{app}} = -0.10\,\text{m/s}$
- 有效纵向探测范围：$[0.5, 200.0]\,\text{m}$
- 无威胁默认 TTC：$99.9\,\text{s}$

## 输出接口
1. `valid_threat_count`：`int32` 标量，本车道内构成接近威胁的有效目标个数。
2. `min_ttc_s`：`double` 标量，单位 $\text{s}$，所有威胁目标中的最小碰撞时间（上限钳位为 $99.9\,\text{s}$）。
3. `cipv_range_m`：`double` 标量，单位 $\text{m}$，最危险目标（最小 TTC 目标）的纵向距离（无威胁时输出 `200.0`）。
4. `cipv_index`：`int32` 标量，最危险目标在数组中的 1 基索引（无威胁时输出 `0`）。
5. `threat_mask`：`double[20]`，标记哪些槽位通过威胁筛选（`1.0` 有效威胁，`0.0` 忽略）。

## 核心算法与状态规则
1. 每个周期独立计算，内部中间统计状态在周期开始时全部复位。
2. 按序号 $i = 1, 2, \dots, \min(\max(N_{\text{det}}, 0), 20)$ 顺序检查前 $N_{\text{det}}$ 个目标：
   - 若同时满足 $0.5 \le x_i \le 200.0$、$|y_i| \le W_{\text{half}}$、$c_i \ge c_{\min}$ 且 $v_{\text{rel},i} \le v_{\text{app}}$，则判定为有效威胁目标；
   - 置 `threat_mask[i] = 1.0`，`valid_threat_count` 加 `1`，并计算 $\text{TTC}_i = \min\!\left(\frac{x_i}{-v_{\text{rel},i}},\, 99.9\right)$；
   - 若 $\text{TTC}_i < \text{min\_ttc\_s}$，更新 `min_ttc_s`、`cipv_range_m` 与 `cipv_index`。
3. 当 $N_{\text{det}} = 0$ 或无任何目标满足威胁条件时，输出 `valid_threat_count = 0`, `min_ttc_s = 99.9`, `cipv_range_m = 200.0`, `cipv_index = 0`, `threat_mask = 全0`。

## 验收工况
- **工况 1**：`target_count = 5`，槽位 1 为邻道近车（$x=15, y=3.2, v_{\text{rel}}=-10, c=0.95$），槽位 2 为本车道慢车（$x=40, y=0.2, v_{\text{rel}}=-10, c=0.90$），槽位 3 为本车道急停前车（$x=25, y=-0.5, v_{\text{rel}}=-12.5, c=0.85$），槽位 4 为低置信鬼影（$x=10, y=0, v_{\text{rel}}=-20, c=0.30$），槽位 5 为加速远离车（$x=20, y=0, v_{\text{rel}}=+5, c=0.95$）。验证选出槽位 `3`，`min_ttc_s = 2.0 s`，`cipv_range_m = 25.0 m`，`valid_threat_count = 2`。
- **工况 2**：`target_count = 0`，验证无除零或越界异常，输出默认安全值。
