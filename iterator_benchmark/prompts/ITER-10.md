# 建模需求 ITER-10：电动汽车液冷热管理回路（水泵-冷板管网）非线性流量平衡求解器

## 应用背景
电池液冷系统中，电子水泵扬程随流量下降，而冷板与比例阀的流阻随温度（冷却液运动黏度 $\nu(T)$）与流量非线性上升。控制器需根据实时水泵转速、冷却液温度与比例阀开度，在线求取稳态平衡冷却液流量。

## 采样周期
离散定步长 $T_s = 0.1\,\text{s}$。

## 输入接口
1. `pump_speed_rpm`：`double` 标量，单位 $\text{rpm}$，水泵转速 $\omega_p \in [0, 6000]$。
2. `coolant_temp_c`：`double` 标量，单位 $^\circ\text{C}$，冷却液温度 $T_c \in [-20, 80]$。
3. `valve_opening`：`double` 标量，无量纲 $[0.1, 1.0]$，节流阀开度 $\phi$（内部下限钳位 $0.1$）。

## 物理方程
- 冷却液相对黏度因子：$\nu_{\text{rel}}(T_c) = \exp(-0.025 (T_c - 20))$
- 水泵压升（$\text{Pa}$，记 $\tilde{\omega} = \omega_p / 3000$）：
  $$\Delta P_{\text{pump}}(Q) = 80000\,\tilde{\omega}^2 - 4000\,\tilde{\omega}\,Q - 3500\,Q^2$$
- 管网阻降（$\text{Pa}$，$Q$ 单位 $\text{L/s}$）：
  $$\Delta P_{\text{sys}}(Q) = 12000\,\nu_{\text{rel}}\,Q + 9000\,Q^2 + \frac{2500}{\phi^2}\,Q^{1.8}$$

## 输出接口
1. `flow_rate_lps`：`double` 标量，单位 $\text{L/s}$，平衡体积流量 $Q^*$。
2. `pressure_drop_pa`：`double` 标量，单位 $\text{Pa}$，平衡工作点压降 $\Delta P_{\text{sys}}(Q^*)$。
3. `residual_pa`：`double` 标量，单位 $\text{Pa}$，最终压力残差 $|\Delta P_{\text{pump}}(Q^*) - \Delta P_{\text{sys}}(Q^*)|$。
4. `iter_used`：`int32` 标量，迭代次数。
5. `converged`：`boolean` 标量，收敛标志。

## 核心算法与状态规则
1. 若 `pump_speed_rpm <= 10.0`，跳过迭代，直接输出 `flow_rate_lps = 0`, `pressure_drop_pa = 0`, `residual_pa = 0`, `iter_used = 0`, `converged = true`。
2. 否则，令不平衡函数 $g(Q) = \Delta P_{\text{pump}}(Q) - \Delta P_{\text{sys}}(Q)$（在 $Q \ge 0$ 上严格单调递减，且 $g(0) > 0$）。每周期复位并在物理区间 $[0, Q_{\max}]$（如 $Q_{\max} = 5.0\,\tilde{\omega}$）上使用二分法或阻尼牛顿法迭代更新 $Q$。
3. **停止条件与安全上限**：只要 $|g(Q)| > 50.0\,\text{Pa}$ 且 $|\Delta Q| > 10^{-4}\,\text{L/s}$ 就继续求解，单周期最多允许 **`30` 次**迭代。

## 验收工况
- **工况 1**：$\omega_p = 3000\,\text{rpm}$, $T_c = 20\,^\circ\text{C}$, $\phi = 1.0$，验证 `residual_pa < 50 Pa`，`converged = true`，平衡流量约 $1.6\text{–}1.9\,\text{L/s}$。
- **工况 2**：保持转速不变将温度降至 $-10\,^\circ\text{C}$（低温黏度激增）或将阀开度关小至 `0.3`，验证平衡流量明显下降且工作点压降升高，`residual_pa < 50 Pa`。
