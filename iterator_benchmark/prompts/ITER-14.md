# 建模需求 ITER-14：动力电池多并联电芯支路等端电压非线性分流求解器

## 应用背景
新能源电池模组常由多节电芯并联组成（如 4P–8P），各并联支路因位置散热不均与老化离散，开路电压 $V_{\text{ocv},j}$、内阻 $R_j$ 与非线性过电势系数不同，导致整包充放电电流在各并联支路间分配不均（甚至在静置时产生支路间环流）。在稳态约束下，所有并联支路满足“公共母线端电压相等”且“支路电流代数和等于整包总电流”的耦合非线性方程，需实时求解公共母线电压与各支路真实电流。

## 采样周期
离散定步长 $T_s = 0.1\,\text{s}$。

## 输入接口
1. `branch_count`：`int32` 标量，并联支路数量 $N_p \in [2, 8]$。
2. `i_pack_total_a`：`double` 标量，单位 $\text{A}$，整包需求总电流（放电为正，充电为负）。
3. `branch_ocv_v`：`double[8]`，单位 $\text{V}$，各并联支路开路电压。
4. `branch_r_ohm`：`double[8]`，单位 $\Omega$，各并联支路线性内阻（正值，如 $0.004\text{–}0.012\,\Omega$）。
5. `branch_knl`：`double[8]`，单位 $\text{V}/\text{A}^2$，各支路二次非线性压降系数（非负，如 $2\times 10^{-5}$）。

## 单支路压降反函数关系
对于任意试探公共端电压 $V_{\text{bus}}$，第 $j$ 条支路压差 $\Delta V_j = V_{\text{ocv},j} - V_{\text{bus}}$，稳态支路放电电流 $I_j$ 满足 $\Delta V_j = R_j I_j + k_{\text{nl},j}\, \text{sign}(I_j)\, I_j^2$，由求根公式得：
$$I_j(V_{\text{bus}}) = \text{sign}(\Delta V_j) \cdot \frac{-R_j + \sqrt{R_j^2 + 4 k_{\text{nl},j} |\Delta V_j|}}{2 k_{\text{nl},j}}$$
（当 $k_{\text{nl},j} < 10^{-12}$ 时退化为线性关系 $I_j = \Delta V_j / R_j$）。

## 输出接口
1. `v_bus_v`：`double` 标量，单位 $\text{V}$，求解得到的平衡母线端电压 $V_{\text{bus}}^*$。
2. `branch_currents_a`：`double[8]`，单位 $\text{A}$，各并联支路实际电流（无效支路为 `0.0`）。
3. `max_abs_branch_i_a`：`double` 标量，单位 $\text{A}$，各有效支路电流绝对值的最大值（监测过流支路）。
4. `kcl_residual_a`：`double` 标量，单位 $\text{A}$，基尔霍夫电流守恒残差 $\left|\sum_{j=1}^{N_p} I_j - I_{\text{pack}}\right|$。
5. `outer_iters`：`int32` 标量，外层母线电压求解迭代次数。

## 核心算法与状态规则
1. **外层母线电压条件收敛求解**：总电流函数 $S(V_{\text{bus}}) = \sum_{j=1}^{N_p} I_j(V_{\text{bus}})$ 关于 $V_{\text{bus}}$ 严格单调递减。每周期复位并在物理电压区间 $[V_{\text{lo}}, V_{\text{hi}}] = [2.0, 5.0]\,\text{V}$ 上对 $V_{\text{bus}}$ 执行二分搜索迭代，持续缩小区间直至电流守恒残差 $|S(V_{\text{bus}}) - I_{\text{pack}}| \le 0.05\,\text{A}$ 或电压区间宽度 $\le 10^{-4}\,\text{V}$ 或达到最大迭代次数 `25` 次。
2. **内层支路定次遍历与求和**：在外层的每一次试探电压 $V_{\text{bus}}^{(k)}$ 下，**必须先清零内层总电流累加器与最大电流值**，按 $j = 1, 2, \dots, \text{clip}(N_p, 2, 8)$ 顺序遍历每条有效支路，计算 $I_j(V_{\text{bus}}^{(k)})$，记录到输出电流数组、更新 `max_abs_branch_i_a`，并累加得到 $S(V_{\text{bus}}^{(k)})$ 返回外层判断是否调高或调低试探电压。

## 验收工况
- **工况 1**：`branch_count = 4`，4 条支路参数完全一致（$V_{\text{ocv}}=3.80, R=0.005, k_{\text{nl}}=2\times 10^{-5}$），总放电电流 `i_pack_total_a = 120 A`，验证每条支路严格分得 `30.0 A`，`kcl_residual_a < 0.05 A`。
- **工况 2**：静置环流测试（`i_pack_total_a = 0 A`），支路 1 的 $V_{\text{ocv}}=3.85\,\text{V}$，支路 2–4 的 $V_{\text{ocv}}=3.80\,\text{V}$；验证支路 1 输出正向放电电流、支路 2–4 吸收负向充电环流，四路电流代数和精准为 `0`（残差 $<0.05\,\text{A}$）。
