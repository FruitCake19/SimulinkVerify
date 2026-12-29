# 建模需求 ITER-06：车用内置式永磁同步电机（IPMSM）MTPA 最优电流在线牛顿求解器

## 应用背景
新能源汽车驱动电机普遍采用内置式永磁同步电机（$L_d < L_q$），在给定目标电磁转矩 $T_e^*$ 时，为使铜损最小（最大转矩每安培 MTPA），最优 $d/q$ 轴电流满足隐式非线性代数方程，需在每个电流环控制周期在线迭代求解。

## 采样周期
离散定步长 $T_s = 0.001\,\text{s}$。

## 输入接口
1. `torque_ref_nm`：`double` 标量，单位 $\text{N}\cdot\text{m}$，目标电磁转矩 $T_e^* \in [-300, 300]$。

## 固定电机参数
- 极对数 $p = 4$；永磁磁链 $\psi_f = 0.12\,\text{Wb}$
- $d$ 轴电感 $L_d = 0.00035\,\text{H}$；$q$ 轴电感 $L_q = 0.00085\,\text{H}$（记 $\Delta L = L_d - L_q = -0.0005\,\text{H}$）
- 最大相电流幅值 $I_{\max} = 400\,\text{A}$

## 输出接口
1. `id_ref_a` / `iq_ref_a`：`double` 标量，单位 $\text{A}$，MTPA 最优电流指令。
2. `torque_residual_nm`：`double` 标量，单位 $\text{N}\cdot\text{m}$，求解结束时的转矩方程残差 $|T_e(i_d^*, i_q^*) - T_e^*|$。
3. `iter_used`：`int32` 标量，本周期实际执行的迭代次数。
4. `converged`：`boolean` 标量，是否满足收敛判据。

## 核心算法与状态规则
1. **零转矩死区跳过机制**：进入求解前先判断 $|T_e^*| \ge 0.01\,\text{N}\cdot\text{m}$；若 $|T_e^*| < 0.01\,\text{N}\cdot\text{m}$，**不执行任何迭代**，直接输出 `id_ref_a = 0`, `iq_ref_a = 0`, `torque_residual_nm = 0`, `iter_used = 0`, `converged = true`。
2. 当 $|T_e^*| \ge 0.01\,\text{N}\cdot\text{m}$ 时，每周期复位并以线性近似初值 $i_q^{(0)} = \frac{T_e^*}{1.5 p \psi_f}$ 启动迭代，每次迭代执行：
   - 由 MTPA 显式关系计算对应 $i_d$（$\Delta L < 0$，保证 $i_d \le 0$）：
     $$S = \sqrt{\psi_f^2 + 4 \Delta L^2 i_q^2}, \quad i_d(i_q) = \frac{-\psi_f + S}{2 \Delta L}$$
   - 计算当前转矩及残差：
     $$T_e(i_q) = \frac{3}{2} p \left[\psi_f i_q + \Delta L\, i_d(i_q)\, i_q\right], \quad r = T_e(i_q) - T_e^*$$
   - 计算解析导数 $\frac{\mathrm{d}T_e}{\mathrm{d}i_q} = \frac{3}{2} p \left[\frac{\psi_f}{2} + \frac{\psi_f^2 + 8 \Delta L^2 i_q^2}{2 S}\right]$，并做牛顿更新（单步步长限幅 $|\Delta i_q| \le 100\,\text{A}$，且限幅 $|i_q| \le I_{\max}$）：
     $$i_q^{\text{new}} = \text{clip}\!\left(i_q - \text{clip}\!\left(\frac{r}{\mathrm{d}T_e / \mathrm{d}i_q},\; -100,\; 100\right),\; -I_{\max},\; I_{\max}\right)$$
3. **停止条件与安全上限**：只要残差 $|r| > 0.05\,\text{N}\cdot\text{m}$ 且步长 $|i_q^{\text{new}} - i_q| > 10^{-3}\,\text{A}$ 就继续迭代；单周期最多允许迭代 **`20` 次**（防死循环）。收敛后对 $(i_d, i_q)$ 做圆限幅 $\sqrt{i_d^2 + i_q^2} \le I_{\max}$。

## 验收工况
- **工况 1**：`torque_ref_nm = 0.0`，验证 `iter_used = 0`，输出 `(0, 0)`，`converged = true`。
- **工况 2**：`torque_ref_nm = 150.0`，验证在 3–6 次迭代内收敛，`id_ref_a < 0`（充分利用磁阻转矩），`torque_residual_nm < 0.05 N·m`，且总电流幅值小于纯 $i_d=0$ 控制时的 $208.3\,\text{A}$。
- **工况 3**：`torque_ref_nm = -120.0`（再生制动），验证 `iq_ref_a < 0`、`id_ref_a < 0`、`torque_residual_nm < 0.05 N·m`。
