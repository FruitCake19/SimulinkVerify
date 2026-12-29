# 建模需求 ITER-15：四轮独立电驱汽车（4WD）全局能耗最优（KKT 拉格朗日乘子）有约束扭矩分配求解器

## 应用背景
四轮轮毂电机各电机的铜损（与力矩平方成正比）及铁损/机械摩擦损耗（与力矩线性相关）系数随实时温度与转速各异，且受热限与附着上下界约束。需在单控制周期内求解带盒式约束的二次规划问题：
$$\min_{T_1,\dots,T_4} \sum_{i=1}^{4} \left(\frac{1}{2}\alpha_i T_i^2 + \beta_i T_i\right) \quad \text{满足} \quad \sum_{i=1}^{4} T_i = T_{\text{tot}}, \quad T_{\min,i} \le T_i \le T_{\max,i}$$
根据 KKT 最优性条件，存在唯一最优标量拉格朗日乘子 $\lambda^*$ 使得各轮最优扭矩满足投影表达式 $T_i(\lambda) = \text{clip}\!\left(\frac{\lambda - \beta_i}{\alpha_i},\; T_{\min,i},\; T_{\max,i}\right)$，且总输出力矩 $S(\lambda) = \sum_{i=1}^4 T_i(\lambda)$ 关于 $\lambda$ 单调非减。

## 采样周期
离散定步长 $T_s = 0.01\,\text{s}$。

## 输入接口
1. `total_torque_req`：`double` 标量，单位 $\text{N}\cdot\text{m}$，整车总需求轮端力矩 $T_{\text{tot}}$。
2. `alpha_quad`：`double[4]`，各轮二次损耗系数 $\alpha_i > 0$（如 `[0.012, 0.012, 0.008, 0.008]`）。
3. `beta_lin`：`double[4]`，各轮线性损耗系数 $\beta_i$（如 `[0.5, 0.5, 0.3, 0.3]`）。
4. `t_min` / `t_max`：`double[4]`，单位 $\text{N}\cdot\text{m}$，四轮各自力矩下限与上限。

## 输出接口
1. `opt_torques`：`double[4]`，单位 $\text{N}\cdot\text{m}$，全局能耗最优的四轮扭矩指令。
2. `total_loss`：`double` 标量，最优分配方案对应的目标损耗函数值 $\sum_{i=1}^4 (\frac{1}{2}\alpha_i T_i^2 + \beta_i T_i)$。
3. `lambda_star`：`double` 标量，收敛得到的最优拉格朗日乘子 $\lambda^*$。
4. `torque_err`：`double` 标量，单位 $\text{N}\cdot\text{m}$，实际总分配力矩与可行目标力矩的偏差 $|S(\lambda^*) - T_{\text{feas}}|$。
5. `outer_iters`：`int32` 标量，外层乘子搜索迭代次数。

## 核心算法与状态规则
1. **可行性预钳位与上下界构造**：计算四轮最小/最大总能力 $T_{\text{sum,min}} = \sum_{i=1}^4 T_{\min,i}$、$T_{\text{sum,max}} = \sum_{i=1}^4 T_{\max,i}$，将目标力矩钳位至可达范围 $T_{\text{feas}} = \text{clip}(T_{\text{tot}}, T_{\text{sum,min}}, T_{\text{sum,max}})$；构造外层乘子初始搜索包络 $\lambda_{\text{lo}} = \min_i (\alpha_i T_{\min,i} + \beta_i) - 1.0$、$\lambda_{\text{hi}} = \max_i (\alpha_i T_{\max,i} + \beta_i) + 1.0$。
2. **外层拉格朗日乘子条件收敛搜索**：每周期复位并在 $[\lambda_{\text{lo}}, \lambda_{\text{hi}}]$ 上对 $\lambda$ 执行二分迭代，比较当前总力矩 $S(\lambda_{\text{mid}})$ 与 $T_{\text{feas}}$ 来收缩区间，直至 $|S(\lambda_{\text{mid}}) - T_{\text{feas}}| \le 0.1\,\text{N}\cdot\text{m}$ 或区间宽度 $\lambda_{\text{hi}} - \lambda_{\text{lo}} \le 10^{-4}$ 或达到最大迭代次数 `25` 次。
3. **内层四轮定次投影与损耗汇总**：在外层每次试探 $\lambda_{\text{mid}}$ 时，**必须先将内层总力矩累加器与总损耗累加器清零**，按车轮序号 $i = 1, 2, 3, 4$ 顺序计算每轮投影扭矩 $T_i(\lambda_{\text{mid}}) = \text{clip}\!\left(\frac{\lambda_{\text{mid}} - \beta_i}{\alpha_i},\; T_{\min,i},\; T_{\max,i}\right)$，写入 `opt_torques[i]`，并累加 $S(\lambda_{\text{mid}})$ 与 `total_loss`。

## 验收工况
- **工况 1（无饱和解析校验）**：`total_torque_req = 400`，`alpha = [0.02, 0.02, 0.01, 0.01]`，`beta = [0, 0, 0, 0]`，`t_max = [300,300,300,300]`，`t_min = [-300,-300,-300,-300]`。理论最优解应按 $1/\alpha_i$ 比例分配：`[66.67, 66.67, 133.33, 133.33]`，`lambda_star ≈ 1.3333`，`torque_err < 0.1 N·m`。
- **工况 2（含后轴限幅饱和）**：保持参数不变，将后轮上限压低至 `t_max = [300, 300, 100, 100]`。验证后轮自动钳位在 `100`，剩余 200 由前两轮各承担 `100`（`[100, 100, 100, 100]`），且 `total_loss` 低于任意其他可行分配方案。
