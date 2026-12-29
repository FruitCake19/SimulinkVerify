# 建模需求 ITER-07：动力电池快充非线性端电压约束下的最大安全充电电流二分搜索器

## 应用背景
新能源汽车直流快充过程中，电芯端电压不仅包含开路电压和欧姆压降，还随大倍率电流呈现非线性浓差极化压升。为避免析锂过压，BMS 需在单周期内求解不触发过压保护的最大允许充电电流。

## 采样周期
离散定步长 $T_s = 0.05\,\text{s}$。

## 输入接口
1. `v_ocv_v`：`double` 标量，单位 $\text{V}$，当前电芯开路电压（如 $3.6\text{–}4.18\,\text{V}$）。
2. `r0_ohm`：`double` 标量，单位 $\Omega$，当前温度/SOH 对应的欧姆内阻（如 $0.002\text{–}0.015\,\Omega$）。
3. `v_pol_v`：`double` 标量，单位 $\text{V}$，当前历史极化电压状态（$\ge 0$）。
4. `v_max_limit_v`：`double` 标量，单位 $\text{V}$，充电截止最高端电压（默认 `4.20`）。
5. `i_phys_max_a`：`double` 标量，单位 $\text{A}$，硬件/热管理允许的最大充电电流上限（如 `250.0`）。

## 固定模型参数
非线性浓差极化系数 $k_{\text{nl}} = 8.0 \times 10^{-5}\,\text{V}/\text{A}^{1.5}$；端电压预测模型：
$$V_{\text{term}}(I) = V_{\text{ocv}} + I \cdot R_0 + V_{\text{pol}} + k_{\text{nl}} \cdot I^{1.5} \quad (I \ge 0)$$

## 输出接口
1. `i_chg_limit_a`：`double` 标量，单位 $\text{A}$，允许下发的最大安全充电电流。
2. `pred_v_term_v`：`double` 标量，单位 $\text{V}$，在 `i_chg_limit_a` 下的预测端电压。
3. `iter_count`：`int32` 标量，本周期执行的二分迭代次数。
4. `converged`：`boolean` 标量，是否达到精度要求。

## 核心算法与状态规则
1. **快速边界判定（不必要时不进入搜索）**：
   - 若 $V_{\text{term}}(0) = V_{\text{ocv}} + V_{\text{pol}} \ge V_{\max}$，静置已超压，不执行迭代，直接输出 `i_chg_limit_a = 0`, `pred_v_term_v = V_ocv + V_pol`, `iter_count = 0`, `converged = true`；
   - 若 $V_{\text{term}}(I_{\text{phys\_max}}) \le V_{\max}$，满流充电仍安全，不执行迭代，直接输出 `i_chg_limit_a = i_phys_max_a`, `pred_v_term_v = V_term(i_phys_max_a)`, `iter_count = 0`, `converged = true`。
2. 否则，每周期重置搜索区间 $[I_{\text{lo}}, I_{\text{hi}}] = [0, I_{\text{phys\_max}}]$，持续执行二分缩界：
   - 取中点 $I_{\text{mid}} = 0.5 (I_{\text{lo}} + I_{\text{hi}})$，计算 $V_{\text{mid}} = V_{\text{term}}(I_{\text{mid}})$；
   - 若 $V_{\text{mid}} \le V_{\max}$，则令 $I_{\text{lo}} \leftarrow I_{\text{mid}}$；否则令 $I_{\text{hi}} \leftarrow I_{\text{mid}}$。
3. **停止条件与安全上限**：只要区间宽度 $I_{\text{hi}} - I_{\text{lo}} > 0.1\,\text{A}$ 且 $|V_{\text{mid}} - V_{\max}| > 0.001\,\text{V}$ 就继续迭代；单周期最多迭代 **`25` 次**。最终输出保守下界 $I_{\text{lo}}$（确保绝不过压）。

## 验收工况
- **工况 1**：$V_{\text{ocv}}=3.70, R_0=0.002, V_{\text{pol}}=0.02, V_{\max}=4.20, I_{\text{phys\_max}}=100$，验证满流端压 $<4.20$，`iter_count = 0`，直接输出 `100 A`。
- **工况 2**：$V_{\text{ocv}}=4.05, R_0=0.003, V_{\text{pol}}=0.01, V_{\max}=4.20, I_{\text{phys\_max}}=250$，验证在约 10–12 次二分内收敛至 $I_{\text{chg\_limit}} \approx 40.3\,\text{A}$，且 $V_{\text{term}}(I_{\text{chg\_limit}}) \le 4.20\,\text{V}$。
