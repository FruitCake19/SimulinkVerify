# 建模需求 ITER-08：基于 Pacejka 魔术公式的轮胎目标纵向滑移率在线反求模块

## 应用背景
汽车 ABS/ESP/TCS 上层运动控制器输出的是所需轮胎纵向力 $F_{x,\text{des}}$，而底层滑移率跟踪控制器需要的是目标滑移率 $\kappa^*$。由于轮胎纵向力与滑移率呈强非线性饱和关系，需在单调稳定区实时反解魔术公式。

## 采样周期
离散定步长 $T_s = 0.01\,\text{s}$。

## 输入接口
1. `fx_des_n`：`double` 标量，单位 $\text{N}$，期望轮胎纵向力（正为驱动，负为制动）。
2. `fz_n`：`double` 标量，单位 $\text{N}$，轮胎当前垂直载荷（内部限幅 $\ge 100\,\text{N}$）。
3. `mu`：`double` 标量，路面峰值附着系数（内部限幅 $[0.1, 1.2]$）。

## 固定 Pacejka 参数
$B = 10.0$，$C = 1.65$，$D_{\text{base}} = 1.0$，$E = 0.10$；轮胎稳定峰值滑移率边界 $\kappa_{\text{peak}} = 0.15$。正向公式：
$$F_x(\kappa) = \mu F_z D_{\text{base}} \sin\!\Big(C \arctan\!\big(B\kappa - E(B\kappa - \arctan(B\kappa))\big)\Big)$$

## 输出接口
1. `kappa_ref`：`double` 标量，无量纲 $[-0.15, 0.15]$，反求得到的目标纵向滑移率。
2. `fx_achieved_n`：`double` 标量，单位 $\text{N}$，`kappa_ref` 对应的正向轮胎力。
3. `force_err_n`：`double` 标量，单位 $\text{N}$，最终力残差 $|F_x(\kappa_{\text{ref}}) - F_{\text{target}}|$。
4. `iter_used`：`int32` 标量，本周期迭代次数。

## 核心算法与状态规则
1. 先计算当前峰值能力 $F_{\text{peak}} = F_x(\kappa_{\text{peak}})$，并将需求力钳位到可达区间：$F_{\text{target}} = \text{clip}(F_{x,\text{des}}, -F_{\text{peak}}, F_{\text{peak}})$。
2. 令符号 $s = \text{sign}(F_{\text{target}})$，转为对非负幅值 $F_{\text{abs}} = |F_{\text{target}}|$ 在单调区间 $[0, \kappa_{\text{peak}}]$ 上反求 $\kappa_{\text{abs}} \ge 0$。
3. 每周期复位并在单调区间 $[0, \kappa_{\text{peak}}]$ 内至少评估一次：采用区间保护的二分法或牛顿-二分混合迭代更新 $\kappa_{\text{abs}}$，每次迭代计算正向魔术公式 $F_x(\kappa_{\text{abs}})$ 与残差 $e = |F_x(\kappa_{\text{abs}}) - F_{\text{abs}}|$。
4. **停止条件与安全上限**：当残差 $e \le 5.0\,\text{N}$ 或区间/步长 $|\Delta \kappa| \le 10^{-4}$ 时停止迭代；单周期最多迭代 **`15` 次**。最终还原符号 $\kappa_{\text{ref}} = s \cdot \kappa_{\text{abs}}$。

## 验收工况
- **工况 1**：$F_z = 4000\,\text{N}$, $\mu = 0.85$, $F_{x,\text{des}} = 2000\,\text{N}$，验证反求出的 `kappa_ref` 回代魔术公式后误差 $< 5\,\text{N}$。
- **工况 2**：$F_{x,\text{des}} = -5000\,\text{N}$（超过峰值能力），验证自动钳位至峰值力并输出 `kappa_ref = -0.15`，不会发散或进入不稳定下滑区。
