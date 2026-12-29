# 建模需求 ITER-03：四轮独立驱动（4WD EV）多轮次饱和再分配（Water-Filling）扭矩分配器

## 应用背景
四轮轮毂电机电动汽车在单侧低附着或某电机热限功率时，若按名义比例直接分配会导致部分车轮饱和、整车实际输出总力矩不足。控制器需在单个周期内执行固定轮次的“缺口再分配”，把饱和车轮无法承担的力矩缺口重新均摊到剩余未饱和车轮。

## 采样周期
离散定步长 $T_s = 0.01\,\text{s}$。

## 输入接口
1. `total_torque_req`：`double` 标量，单位 $\text{N}\cdot\text{m}$，整车总轮端驱动/制动需求力矩。
2. `wheel_weights`：`double[4]`，四轮名义分配权重 $[w_1, w_2, w_3, w_4]$（均为正数，如前轴偏置或横摆偏置权重）。
3. `torque_min` / `torque_max`：`double[4]`，单位 $\text{N}\cdot\text{m}$，四轮当前实时最小/最大允许输出力矩。
4. `redist_rounds`：`int32` 标量，再分配执行轮次 $K \in [1, 6]$（默认 `4`）。

## 输出接口
1. `wheel_torque_cmd`：`double[4]`，单位 $\text{N}\cdot\text{m}$，最终分配给四轮的力矩指令。
2. `unallocated_residual`：`double` 标量，单位 $\text{N}\cdot\text{m}$，第 $K$ 轮结束后的剩余未满足总力矩缺口。
3. `saturated_wheel_count`：`int32` 标量，最终处于上限或下限饱和的车轮数量。

## 核心算法与状态规则
1. 周期开始初始化：四轮已分配力矩 $T^{(0)} = [0, 0, 0, 0]$，剩余待分配力矩缺口 $\Delta T^{(0)} = T_{\text{req}}$。
2. 在单周期内顺序执行 $r = 1, 2, \dots, \text{clip}(K, 1, 6)$ 轮递推再分配：
   - 判定每个车轮 $j \in \{1..4\}$ 在当前缺口方向上是否仍有裕度：若 $\Delta T^{(r-1)} > 0$，要求 $T_j^{(r-1)} < T_{\max,j} - 10^{-6}$；若 $\Delta T^{(r-1)} < 0$，要求 $T_j^{(r-1)} > T_{\min,j} + 10^{-6}$；满足者记活动标志 $a_j = 1$，否则 $a_j = 0$。
   - 计算活动权重和 $W_{\text{act}} = \sum_{j=1}^4 a_j w_j$；若 $W_{\text{act}} > 10^{-9}$，对每个车轮尝试追加力矩并执行幅值限幅：
     $$T_j^{(r)} = \text{clip}\!\left(T_j^{(r-1)} + \Delta T^{(r-1)} \cdot \frac{a_j w_j}{W_{\text{act}}},\; T_{\min,j},\; T_{\max,j}\right)$$
   - 更新本轮结束后的剩余力矩缺口：$\Delta T^{(r)} = T_{\text{req}} - \sum_{j=1}^4 T_j^{(r)}$。
3. 第 $K$ 轮结束后输出 $T^{(K)}$、$\Delta T^{(K)}$ 及到达上下边界（距边界 $\le 10^{-6}$）的车轮数。

## 验收工况
- **工况 1**：`total_torque_req = 1000`，权重 `[1, 1, 1, 1]`，`torque_min = [-500,-500,-500,-500]`，`torque_max = [100, 300, 500, 500]`，`redist_rounds = 4`。第 1 轮后 1 号轮在 100 饱和、缺口 150；第 2 轮后 2 号轮在 300 饱和、缺口 50；第 3 轮 3/4 号轮各补 25 达到 `[100, 300, 300, 300]`，最终 `unallocated_residual = 0`，`saturated_wheel_count = 2`。
- **工况 2**：`total_torque_req = 2000`（超过四轮总能力 1400），验证输出 `[100, 300, 500, 500]`、`unallocated_residual = 600`、`saturated_wheel_count = 4`。
