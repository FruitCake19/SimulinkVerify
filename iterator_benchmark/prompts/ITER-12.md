# 建模需求 ITER-12：多串动力电池考虑单体差异的整包木桶短板快充电流在线定界模块

## 应用背景
动力电池在长期服役后，各串联电芯的 SOC、温度和内阻出现明显不一致性。快充时必须以“最先触及过压上限的那一节短板电芯”作为整包安全上限。控制器需在单周期内扫描全部有效电芯，对每节电芯分别反解其非线性端电压方程，找出全局最小安全充电电流及瓶颈电芯编号。

## 采样周期
离散定步长 $T_s = 0.1\,\text{s}$。

## 输入接口
1. `active_cells`：`int32` 标量，有效串联电芯数量 $N_{\text{cell}} \in [1, 12]$。
2. `cell_ocv`：`double[12]`，单位 $\text{V}$，各电芯开路电压。
3. `cell_r0`：`double[12]`，单位 $\Omega$，各电芯实时欧姆内阻。
4. `cell_vpol`：`double[12]`，单位 $\text{V}$，各电芯实时极化电压。
5. `i_phys_max`：`double` 标量，单位 $\text{A}$，充电桩及线束最大物理电流上限。

## 固定参数
- 单体截止电压：$V_{\max} = 4.20\,\text{V}$
- 非线性极化系数：$k_{\text{nl}} = 8.0 \times 10^{-5}\,\text{V}/\text{A}^{1.5}$
- 单体电压模型：$V_i(I) = V_{\text{ocv},i} + I R_{0,i} + V_{\text{pol},i} + k_{\text{nl}} I^{1.5}$
- 单电芯二分容差：$0.1\,\text{A}$ 或 $0.001\,\text{V}$；单电芯最大迭代次数：`20` 次

## 输出接口
1. `pack_i_chg_limit`：`double` 标量，单位 $\text{A}$，整包允许的最大安全充电电流（所有有效电芯限值的最小值）。
2. `bottleneck_cell_idx`：`int32` 标量，决定整包限流的短板电芯 1 基编号。
3. `cell_i_limits`：`double[12]`，单位 $\text{A}$，各电芯单独计算出的安全充电电流数组（无效槽位填 `0.0`）。
4. `total_search_iters`：`int32` 标量，本周期所有电芯累计的二分搜索总步数。

## 核心算法与状态规则
1. **外层电芯遍历**：每周期开始初始化 `pack_i_chg_limit = i_phys_max`, `bottleneck_cell_idx = 1`, `total_search_iters = 0`，按序号 $i = 1, 2, \dots, \text{clip}(N_{\text{cell}}, 1, 12)$ 顺序遍历每节有效电芯。
2. **内层单电芯条件二分搜索**：对第 $i$ 节电芯，先检查 $I=0$ 和 $I=I_{\text{phys\_max}}$ 两端边界（静置超压直接得 `0`，满流未超压直接得 `i_phys_max`，均为 0 次迭代）；若需搜索，**必须重置搜索区间**为 $[0, I_{\text{phys\_max}}]$ 并持续二分缩界至精度达标或达到 `20` 次上限，取保守下界作为 $I_{\text{lim},i}$。
3. 写入 `cell_i_limits[i]`，累加 `total_search_iters`；若 $I_{\text{lim},i} < \text{pack\_i\_chg\_limit}$，更新整包限值及 `bottleneck_cell_idx = i`。

## 验收工况
- **工况 1**：`active_cells = 6`，其中 5 节电芯 $V_{\text{ocv}}=3.95, R_0=0.0025, V_{\text{pol}}=0.01$，唯独第 4 节老化电芯 $V_{\text{ocv}}=4.06, R_0=0.005, V_{\text{pol}}=0.02$，`i_phys_max = 200`（后 6 节填入极端干扰值）。验证精准识别 `bottleneck_cell_idx = 4`，`pack_i_chg_limit` 约为 $22\text{–}24\,\text{A}$，且所有 6 节有效电芯在整包限流下的预测端压均 $\le 4.20\,\text{V}$。
