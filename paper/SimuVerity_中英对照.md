# SimuVerity: Benchmarking Agents for Engineering-Grade Simulink Model Generation
# SimuVerity：面向工程级 Simulink 模型生成的智能体基准

**Ruiqi Zhang\*, Jiahao Wang\*, Mingxuan Li, Haichen Luo, Chaoting Wang, Guoyu Mou, Keyu Lai, Hanchao Lv, Jiaxu Wang, Yibo Zheng, Aijun Yang†, Xiaohua Wang†**

Xi'an Jiaotong University（西安交通大学）

\*Equal contribution（共同第一作者） †Corresponding authors（通讯作者）

Code and data（代码与数据）: https://github.com/SimuVerity/SimuVerity ｜ arXiv: https://arxiv.org/abs/2610.02304

> [!NOTE]
> **版权与署名说明**：原论文 *SimuVerity: Benchmarking Agents for Engineering-Grade Simulink Model Generation*（Zhang et al., arXiv:2610.02304, 2026）以 [CC BY 4.0](http://creativecommons.org/licenses/by/4.0/) 许可发布。本文件为该论文的中英对照译本，**所做修改**：逐段附加中文翻译、将图片由 PDF 转换为 PNG、将 LaTeX 表格改写为 Markdown 表格（表头中英双语）。参考文献保留原文。译文仅供学习参考，如有出入以英文原文为准。
>
> **排版约定**：每段先给出英文原文（引用块），随后给出中文译文。术语对照：Agent 智能体；executable-system profile 可执行系统画像；G gate 工程资格门槛；post-G 通过 G 门槛后；Reference-Aligned 参考对齐；Partially Similar 部分相似；Structurally Distinct 结构不同。

---

## Abstract ｜ 摘要

> Existing Simulink benchmarks mainly evaluate whether generated models compile, execute, or resemble a reference model. These criteria do not establish whether a model satisfies its engineering requirements. We introduce SimuVerity, a benchmark of 101 text-to-executable Simulink model-generation tasks across ten engineering domains. For each task, executable-system profiles ground the engineering specification and four families of native simulation scenarios. A hierarchical evaluator first checks artifact delivery, native executability, and engineering qualification, then scores qualified models across six dimensions covering accuracy, output quality, mechanistic fidelity, control and causal integrity, operating-domain robustness, and dynamic response. We evaluate six agent systems with SimuVerity. The best system achieves an overall score of only 42.86. The results show that structural similarity is a poor proxy for engineering performance: capability bottlenecks arise both in producing qualified implementations and in satisfying multidimensional requirements after qualification. Meanwhile, some high-scoring models still exhibit severe visual-layout disorder. SimuVerity provides a systematic basis for assessing agents' engineering capabilities and diagnosing failures in executable Simulink model generation.

现有的 Simulink 基准主要评估生成的模型能否编译、能否执行，或是否与参考模型相似。这些标准无法确认模型是否满足其工程需求。我们提出 SimuVerity——一个涵盖十个工程领域、包含 101 个"文本到可执行 Simulink 模型"生成任务的基准。对于每个任务，可执行系统画像（executable-system profile）为工程规格说明以及四类原生仿真场景提供依据。分层评测器首先检查产物交付、原生可执行性和工程资格，然后从六个维度对合格模型打分，涵盖精度、输出质量、机理保真度、控制与因果完整性、工况域鲁棒性以及动态响应。我们使用 SimuVerity 评测了六个智能体系统，表现最好的系统总分也仅为 42.86。结果表明，结构相似性难以作为工程性能的代理指标：能力瓶颈既出现在产出合格实现的阶段，也出现在通过资格审查后满足多维需求的阶段。同时，一些高分模型仍存在严重的视觉布局混乱。SimuVerity 为评估智能体的工程能力、诊断可执行 Simulink 模型生成中的失败提供了系统化的基础。

---

## 1 Introduction ｜ 引言

![Figure 1](figures/fig_overview.png)

> **Figure 1: Task composition and agent performance in SimuVerity.** (a) Task distribution across ten engineering domains; outer-ring line lengths indicate mean domain scores. (b) Six-dimensional performance and overall scores of six agents.

**图 1：SimuVerity 的任务构成与智能体表现。**（a）十个工程领域的任务分布；外环线段长度表示各领域平均得分。（b）六个智能体的六维性能与总分。

> Simulink is a powerful simulation and Model-Based Design environment for system modeling, dynamic analysis, control design, and verification, with broad use across industrial engineering domains (Shrestha et al., 2022; MathWorks, 2026b). Recent LLM-based agents can translate natural-language requirements into executable .slx models, run simulations, analyze results, and iteratively refine their implementations (Abdalla et al., 2026; Liang & Zhao, 2026). Therefore, as engineering practice demands high system accuracy, performance, and robustness, an important question is how to benchmark whether these agents produce models that truly satisfy engineering requirements rather than merely execute.

Simulink 是一个强大的仿真与基于模型设计（Model-Based Design）环境，可用于系统建模、动态分析、控制设计与验证，在各工业工程领域中广泛应用（Shrestha et al., 2022；MathWorks, 2026b）。近期基于大语言模型（LLM）的智能体已能将自然语言需求转化为可执行的 .slx 模型、运行仿真、分析结果并迭代改进实现（Abdalla et al., 2026；Liang & Zhao, 2026）。因此，由于工程实践对系统精度、性能和鲁棒性要求很高，一个重要问题是：如何对这些智能体进行基准测试，判断它们产出的模型是否真正满足工程需求，而不仅仅是"能跑起来"。

> However, existing benchmarks have not centered the core engineering question of whether a generated model satisfies its requirements across prescribed operating conditions. They primarily rely on two types of criteria: (i) artifact delivery and technical execution, and (ii) structural and functional similarity to a reference system (Shrestha & Csallner, 2021; Ren et al., 2025; Liang & Zhao, 2026). But the former only verifies that a model exists and runs, while the latter treats one reference implementation as the standard despite valid structural alternatives and possible errors in reference-aligned models. Some automotive studies improve on these criteria with requirement-level tests, but remain limited to software logic and control functions (Abdalla et al., 2026). A cross-domain benchmark must therefore evaluate candidates against their engineering requirements through task-specific native simulation scenarios and multidimensional performance criteria over the prescribed operating domain.

然而，现有基准并未把"生成的模型能否在规定工况下满足需求"这一核心工程问题放在中心。它们主要依赖两类标准：（i）产物交付与技术层面的执行；（ii）与参考系统的结构与功能相似性（Shrestha & Csallner, 2021；Ren et al., 2025；Liang & Zhao, 2026）。但前者只验证模型存在且能运行；后者则把某一个参考实现当作标准，忽视了存在合理的结构替代方案，也忽视了与参考对齐的模型同样可能有错。一些汽车领域的研究通过需求级测试改进了这些标准，但仍局限于软件逻辑与控制功能（Abdalla et al., 2026）。因此，一个跨领域基准必须通过任务特定的原生仿真场景，以及在规定工况域上的多维性能标准，依据工程需求来评估候选模型。

> To address this gap, we introduce SimuVerity, an engineering-grade native-simulation benchmark with 101 tasks across ten engineering domains. For each task, domain experts build an executable-system profile from native runs of a selected, reconstructed, or independently implemented reference system. The profile captures system boundaries, interfaces, engineering relations, operating ranges, and dynamics, grounding both the natural-language specification and four families of task-specific simulation scenarios. Evaluation first checks artifact delivery, technical executability, and engineering qualification, then scores qualified candidates across A/Q/M/C/R/D. This design supports multidimensional diagnosis, valid structural diversity, and detection of reference-aligned models with poor engineering performance.

为弥补这一空白，我们提出 SimuVerity：一个工程级的原生仿真基准，包含十个工程领域的 101 个任务。对每个任务，领域专家基于对选定、重构或独立实现的参考系统的原生运行，构建可执行系统画像。该画像刻画系统边界、接口、工程关系、工况范围与动态特性，为自然语言规格说明和四类任务特定仿真场景提供依据。评测首先检查产物交付、技术可执行性与工程资格，然后在 A/Q/M/C/R/D 六个维度上为合格候选模型打分。该设计支持多维诊断、允许合理的结构多样性，并能识别出与参考对齐但工程性能低下的模型。

> We evaluate six agent systems with SimuVerity. The highest-scoring system reaches only 42.86 overall, indicating limited capability on multi-domain Simulink engineering tasks. Its artifact-delivery, executability, and engineering-qualification rates are 94.72%, 86.47%, and 76.90%, respectively. Thus, some delivered and executable candidates do not form qualified engineering implementations, and shallow success cannot replace multidimensional evaluation. We further analyze potential deficiencies in the generated models. Experts classify eight of the 31 candidates from the highest-scoring agent system with engineering scores of at least 70 as severely disordered, showing that agents often overlook readability despite strong engineering performance. Current agents therefore lack effective cross-domain Simulink generation capability and require a closed loop of specification-driven modeling, native simulation validation, and multi-condition feedback correction.

我们用 SimuVerity 评测了六个智能体系统。得分最高的系统总分仅为 42.86，表明其在多领域 Simulink 工程任务上的能力有限。该系统的产物交付率、可执行率和工程资格通过率分别为 94.72%、86.47% 和 76.90%。可见，部分已交付且可执行的候选并未构成合格的工程实现，浅层的"成功"不能替代多维评测。我们进一步分析了生成模型的潜在缺陷：在得分最高的智能体系统产出的、工程得分不低于 70 的 31 个候选中，专家将其中 8 个判定为严重混乱，说明智能体即使工程性能较强，也常常忽视可读性。因此，当前智能体缺乏有效的跨领域 Simulink 生成能力，需要一个"规格驱动建模—原生仿真验证—多工况反馈修正"的闭环。

> In conclusion, our main contributions are:
>
> (I) **Benchmark curation.** We introduce SimuVerity, a benchmark of 101 text-to-executable Simulink model-generation tasks across ten engineering domains. Each task includes a reconstructed or independently built reference system, an executable-system profile, and a profile-grounded engineering prompt.
>
> (II) **Evaluation framework.** We design a hierarchical multidimensional performance evaluation framework comprising four families of task-specific native simulation scenarios and six performance dimensions. It enables hierarchical assessment and multidimensional diagnosis of candidate engineering performance.
>
> (III) **Empirical findings.** We evaluate six agent systems and analyze the performance and limitations of their generated models from multiple engineering perspectives, laying an empirical foundation for future improvements in Simulink model-generation performance.

综上，我们的主要贡献如下：

（I）**基准构建。** 我们提出 SimuVerity，一个涵盖十个工程领域、包含 101 个"文本到可执行 Simulink 模型"生成任务的基准。每个任务包含一个重构或独立构建的参考系统、一份可执行系统画像，以及一份基于该画像的工程提示词。

（II）**评测框架。** 我们设计了一个分层多维性能评测框架，包含四类任务特定的原生仿真场景和六个性能维度，可对候选模型的工程性能进行分层评估与多维诊断。

（III）**实证发现。** 我们评测了六个智能体系统，并从多个工程视角分析其生成模型的性能与局限，为未来提升 Simulink 模型生成性能奠定实证基础。

---

## 2 Related Work ｜ 相关工作

> **Benchmarks for executable engineering artifacts.** Domain-specific benchmarks increasingly evaluate complete executable engineering artifacts through native execution and requirement-level evidence, moving beyond artifact formation and basic validity checks (Chen et al., 2025; Guo et al., 2025; Cui et al., 2026; Qin et al., 2026; Dong et al., 2026; Singh et al., 2026; Chen et al., 2021; Liu et al., 2023; Lu et al., 2024). This progression raises the corresponding question for executable dynamical systems: how should native execution evidence support a hierarchical, multidimensional assessment of engineering compliance?

**可执行工程产物基准。** 领域特定基准越来越多地通过原生执行和需求级证据来评估完整的可执行工程产物，而不再止步于产物成形和基本有效性检查（Chen et al., 2025；Guo et al., 2025；Cui et al., 2026；Qin et al., 2026；Dong et al., 2026；Singh et al., 2026；Chen et al., 2021；Liu et al., 2023；Lu et al., 2024）。这一趋势对可执行动态系统提出了相应的问题：原生执行证据应如何支撑对工程合规性的分层、多维评估？

> **Agentic Simulink model generation and evaluation.** Existing Simulink studies target toolchain fault discovery (SLGPT), block-diagram reconstruction with basic execution checks (SimuGen), or automotive control validation with boundary and time-series tests (ASWE-Bench) (Shrestha & Csallner, 2021; Ren et al., 2025; Abdalla et al., 2026; Kevian et al., 2024; Guo et al., 2024). SimuBench extends text-to-model generation across multiple domains, but relies mainly on artifact completeness, basic executability, and structural or functional similarity to a reference model (Liang & Zhao, 2026). Such criteria can miss structurally distinct valid implementations and engineering failures in reference-aligned candidates. Native MATLAB/Simulink access for agents further broadens the space of valid implementations (MathWorks, 2026a;c). SimuVerity addresses these gaps with executable-system-profile-grounded simulation scenarios and hierarchical multidimensional evaluation. Detailed comparisons appear in Appendix A.

**智能体驱动的 Simulink 模型生成与评测。** 现有 Simulink 研究分别聚焦于工具链故障发现（SLGPT）、带基本执行检查的框图重建（SimuGen），或带边界与时序测试的汽车控制验证（ASWE-Bench）（Shrestha & Csallner, 2021；Ren et al., 2025；Abdalla et al., 2026；Kevian et al., 2024；Guo et al., 2024）。SimuBench 将文本到模型生成扩展到多个领域，但主要依赖产物完整性、基本可执行性以及与参考模型的结构或功能相似性（Liang & Zhao, 2026）。这类标准可能遗漏结构不同但合理的实现，也可能遗漏与参考对齐的候选中的工程失败。智能体对 MATLAB/Simulink 的原生访问能力进一步扩大了合理实现的空间（MathWorks, 2026a；c）。SimuVerity 通过基于可执行系统画像的仿真场景和分层多维评测来弥补这些不足。详细对比见附录 A。

---

## 3 SimuVerity ｜ SimuVerity 基准框架

![Figure 2](figures/fig_benchmark_pipeline.png)

> **Figure 2: The SimuVerity pipeline.** Benchmark construction, native simulation testing, and six-dimensional performance evaluation.

**图 2：SimuVerity 流程框架。** 基准构建、原生仿真测试与六维性能评测。

### 3.1 Task Definition and Cross-Domain Coverage ｜ 任务定义与跨领域覆盖

> **Task Definition.** We formulate text-to-executable Simulink model generation as a build-to-specification task. Given a natural-language engineering specification defining the system, interfaces, operating conditions, functional objectives, mechanisms, and dynamics, a system must deliver a complete native `.slx` model. Block choices, diagram layout, and subsystem hierarchy remain unrestricted, allowing diverse valid implementations.

**任务定义。** 我们将“文本到可执行 Simulink 模型”生成形式化为“按规格构建（build-to-specification）”任务。给定一份自然语言工程规格说明，明确定义系统、接口、工况条件、功能目标、机理与动态特性，被测系统必须交付一个完整的原生 `.slx` 模型。模块选择、框图布局和子系统层级不设限制，从而允许合理的多样化实现。

> **Cross-Domain Coverage.** SimuVerity comprises 101 tasks spanning ten engineering domains: power electronics and control, mechanical systems, robotics, thermal systems, fluid systems, automotive systems, battery systems, aerospace systems, communication systems, and biomedical systems. Each domain contributes 9–11 tasks, yielding a near-balanced cross-domain composition (Table 1).

**跨领域覆盖。** SimuVerity 包含跨越十个工程领域的 101 个任务：电力电子与控制、机械系统、机器人、热系统、流体系统、汽车系统、电池系统、航空航天系统、通信系统以及生物医学系统。每个领域贡献 9–11 个任务，形成了接近均衡的跨领域构成（见表 1）。

**Table 1: Task distribution across the ten engineering domains of SimuVerity.**  
**表 1：SimuVerity 十个工程领域的任务分布。**

| Engineering domain（工程领域） | Tasks（任务数） | Engineering domain（工程领域） | Tasks（任务数） |
|---|---:|---|---:|
| Power electronics & control（电力电子与控制） | 9 | Automotive systems（汽车系统） | 11 |
| Mechanical systems（机械系统） | 11 | Battery systems（电池系统） | 10 |
| Robotics（机器人） | 10 | Aerospace systems（航空航天系统） | 10 |
| Thermal systems（热系统） | 11 | Communication systems（通信系统） | 9 |
| Fluid systems（流体系统） | 11 | Biomedical systems（生物医学系统） | 9 |
| **Total（总计）** | **101** | | |

---

### 3.2 Data Curation ｜ 数据构建

> **Reference-System Curation and Reconstruction.** We collect candidate reference systems from public examples and engineering projects, research artifacts accompanying papers, and expert-built models. We retain systems that can be executed in Simulink, represent meaningful engineering behavior, and broaden the benchmark's coverage. Each selected system is then reconstructed into a reproducible evaluation target by resolving dependencies and compatibility issues, exposing the signals needed for control and observation, and connecting it to repeatable operating conditions and a task-specific evaluator.

**参考系统的筛选与重构。** 我们从公开示例与工程项目、论文配套研究产物以及专家构建模型中收集候选参考系统。我们保留能够在 Simulink 中执行、体现有意义的工程行为并能拓宽基准覆盖面的系统。随后，通过解决依赖与兼容性问题、暴露控制与观测所需信号，并将其接入可重复的工况条件与任务特定评测器，将每个入选系统重构为可复现的评测目标。

> **Executable-System Profiling and Prompt Design.** Domain experts inspect and execute each reference system under a unified protocol to construct an executable-system profile grounded in observable model facts and reproducible simulation evidence. The profile captures the system boundary, interfaces, mechanisms, control relationships, operating conditions, and dynamic behavior. Based on these profiles, human experts design a unified prompt framework covering the modeled system, deliverable, input–output interfaces, operating range, functional objectives, required mechanisms, control relationships, and dynamic behavior. They use this framework to write a prompt for each task. Each prompt is then checked against its executable-system profile for engineering consistency and native Simulink realizability.

**可执行系统画像与提示词设计。** 领域专家在统一协议下检查并执行每个参考系统，基于可观测的模型事实与可复现的仿真证据构建可执行系统画像（executable-system profile）。画像涵盖系统边界、接口、机理、控制关系、工况条件与动态行为。基于这些画像，人类专家设计了统一的提示词框架，覆盖建模对象、交付物、输入输出接口、工作范围、功能目标、必备机理、控制关系和动态行为，并据此为每个任务撰写提示词。随后，每份提示词都会对照其可执行系统画像进行审查，以确保工程一致性与原生 Simulink 可实现性。

> **Quality Control.** We track source lineage and apply same-source deduplication and near-duplicate screening. Task-specific test conditions, scenario combinations, thresholds, and scoring logic are withheld from the evaluated agents during model generation to reduce retrieval- and memorization-based shortcuts. A task enters the formal benchmark only after its reference system completes native loading, diagram updating, compilation, and simulation under a unified toolchain. We then verify that the observed system behavior supports the executable-system profile, the public specification accurately reflects that profile, and the independent evaluator tests the specified requirements through the correct input–output interfaces. The final benchmark contains 101 tasks.

**质量控制。** 我们追踪来源谱系，并执行同源去重与近似重复筛查。在模型生成阶段，任务特定的测试条件、场景组合、阈值和评分逻辑均对被测智能体保密，以减少基于检索和记忆的捷径。只有当参考系统在统一工具链下完成原生加载、框图更新、编译与仿真后，该任务才会进入正式基准。随后我们验证：观测到的系统行为支持可执行系统画像、公开规格准确反映该画像，且独立评测器通过正确的输入输出接口测试了规格中的需求。最终基准包含 101 个任务。

---

### 3.3 Task-Specific Simulation Test Design ｜ 任务特定仿真测试设计

> This section translates each task's engineering requirements into executable simulation tests that produce the evidence needed for evaluation.

本节将每个任务的工程需求转化为可执行的仿真测试，以生成评测所需的证据。

> For each task, domain experts translate the requirements in the public engineering specification and executable-system profile into an executable test suite. Each scenario defines the conditions to control, the external and internal signals to observe, the engineering quantities to compute, and the criteria used to interpret them.

针对每个任务，领域专家将公开工程规格与可执行系统画像中的需求转化为可执行测试套件。每个场景都明确了需控制的条件、需观测的外部与内部信号、需计算的工程量以及解释这些量的判据。

> SimuVerity organizes these tests into four complementary families:
> - (i) **Operating-envelope scenarios** test nominal operation, boundary conditions, parameter and load variations, and external disturbances.
> - (ii) **Interaction and fault scenarios** test joint inputs, compound operating conditions, fault injection, and transitions between normal and faulty states.
> - (iii) **Temporal-process scenarios** test startup, transients, settling, event order, fault onset and clearance, and recovery.
> - (iv) **Mechanism and causal-check scenarios** test whether required physical paths, functional mechanisms, feedback loops, control relations, and signal provenance are active and correct.

SimuVerity 将这些测试组织为四类互补的场景族：
- （i）**工况包线场景（Operating-envelope scenarios）**：测试标称运行、边界条件、参数与负载变化以及外部扰动。
- （ii）**交互与故障场景（Interaction and fault scenarios）**：测试联合输入、复合工况、故障注入以及正常与故障状态之间的切换。
- （iii）**时序过程场景（Temporal-process scenarios）**：测试启动、瞬态、稳定/调节、事件顺序、故障发生与清除以及恢复过程。
- （iv）**机理与因果检查场景（Mechanism and causal-check scenarios）**：测试必备的物理通路、功能机理、反馈回路、控制关系与信号来源是否真实生效且正确。

> For each applicable scenario, the candidate model is loaded, updated, compiled, and simulated in the native MATLAB/Simulink runtime. The resulting execution status, trajectories, engineering quantities, and mechanism checks constitute the evidence used by the evaluation framework in Section 3.4.

对于每个适用场景，候选模型会在原生 MATLAB/Simulink 运行环境中完成加载、更新、编译和仿真。所得的执行状态、轨迹、工程量及机理检查结果共同构成第 3.4 节评测框架所使用的证据。

![Figure 3](figures/fig_task_xaero04.png)

> **Figure 3: Evaluation of the closed-loop tiltrotor VTOL model.** Native simulation evidence, six-dimensional scores, and failure diagnosis for the candidate model. Four of six scenarios are shown.

**图 3：闭环倾转旋翼 VTOL 模型的评测示例。** 展示候选模型的原生仿真证据、六维得分与失败诊断（展示六个场景中的四个）。

---

### 3.4 Hierarchical Multidimensional Performance Evaluation Framework ｜ 分层多维性能评测框架

> SimuVerity first applies three prerequisite gates and then scores qualified candidates across six engineering dimensions. For candidate model $x$ on task $t$, the complete evaluation is

SimuVerity 首先应用三道前置门槛，再从六个工程维度对合格候选打分。对于任务 $t$ 上的候选模型 $x$，完整评测表示为：

$$\mathcal{V}_t(x) = \left(r_t^{\mathrm{del}}, r_t^{\mathrm{exe}}, r_t^G, \mathbf{v}_t\right).$$

> **Prerequisite Gates.** $r_t^{\mathrm{del}}$ checks whether the required `.slx` artifact is delivered, and $r_t^{\mathrm{exe}}$ checks whether it completes native loading, diagram updating, compilation, and simulation. The engineering-qualification gate $r_t^G$ evaluates only candidates that have been delivered and can execute natively, and returns pass or fail. Its checks are specified separately for each task by human experts based on the task specification and executable-system profile: the required functional roles must be present, the required signal paths must be connected, and the candidate must produce valid evaluation evidence in the formal scenarios according to the prescribed output conventions. Candidates that pass the G gate proceed to the subsequent six-dimensional performance scoring.

**前置门槛（Prerequisite Gates）。** $r_t^{\mathrm{del}}$ 检查是否交付了所需的 `.slx` 产物；$r_t^{\mathrm{exe}}$ 检查其是否完成原生加载、框图更新、编译与仿真。工程资格门槛 $r_t^G$ 仅对已交付且可原生执行的候选进行判定，返回通过或失败。其检查项由人类专家依据任务规格和可执行系统画像逐任务定制：必须存在所需的功能角色、必须连通必备的信号路径，且候选模型必须在正式场景中按规定输出约定产出有效评测证据。通过 G 门槛的候选进入后续的六维性能评分。

> **Multidimensional Performance.** Candidates passing all three gates receive the performance vector

**多维性能（Multidimensional Performance）。** 通过全部三道门槛的候选将获得性能向量：

$$\mathbf{v}_t = \left(v_t^A, v_t^Q, v_t^M, v_t^C, v_t^R, v_t^D\right), \qquad \mathcal{P}=\{A, Q, M, C, R, D\}.$$

> The six dimensions measure **A**, objective accuracy; **Q**, output quality; **M**, mechanistic fidelity; **C**, control and causal integrity; **R**, operating-domain robustness; and **D**, dynamic response and recovery.

六个维度分别衡量：**A** 目标精度（objective accuracy）；**Q** 输出质量（output quality）；**M** 机理保真度（mechanistic fidelity）；**C** 控制与因果完整性（control and causal integrity）；**R** 工况域鲁棒性（operating-domain robustness）；**D** 动态响应与恢复（dynamic response and recovery）。

> **Evidence Mapping and Scoring.** Let $\mathcal{S}_t$ be the scenario set and $\mathcal{K}_t$ the observed engineering quantities for task $t$. The task-specific relation

**证据映射与评分。** 设 $\mathcal{S}_t$ 为任务 $t$ 的场景集合，$\mathcal{K}_t$ 为观测到的工程量集合。任务特定映射关系

$$\mathcal{R}_t \subseteq \mathcal{S}_t \times \mathcal{K}_t \times \mathcal{P}$$

> maps each quantity $k$ observed under scenario $s$ to a performance dimension $d$. This mapping is many-to-many: one scenario may support several dimensions, and one dimension may combine evidence from several scenarios.

将在场景 $s$ 下观测到的工程量 $k$ 映射到性能维度 $d$。该映射是多对多的：一个场景可支撑多个维度，一个维度也可汇集多个场景的证据。

**Table 2: Overall scores and prerequisite pass rates. Agent results are three-run means; Reference reports the mean score of 101 task-specific reference systems.**  
**表 2：总分与前置门槛通过率。智能体结果为三次运行的均值；Reference 为 101 个任务参考系统的平均得分。**

| Agent system（智能体系统） | Overall（总分） | Delivered（交付率） | Executable（可执行率） | G pass（G 通过率） |
|---|---:|---:|---:|---:|
| Opus 4.8 + Claude Code | 42.86 | 94.72% | 86.47% | 76.90% |
| GPT-5.5 + Codex | 41.72 | 98.68% | 94.72% | 75.58% |
| DeepSeek-V4-Pro + Claude Code | 28.40 | 97.03% | 88.12% | 61.39% |
| Qwen3.8-Max + Claude Code | 25.01 | 89.77% | 80.86% | 53.80% |
| GLM-5.3-Flash + Claude Code | 4.98 | 96.04% | 48.18% | 13.20% |
| Qwen3.8-27B-FP8 + Claude Code | 1.60 | 30.36% | 13.53% | 6.27% |
| **Reference（参考系统）** | **96.01** | **100.00%** | **100.00%** | **100.00%** |

> Each observed quantity $z_{t,s,k}$ is converted to a normalized utility by a task-specific function,

每个观测工程量 $z_{t,s,k}$ 通过任务特定函数转换为归一化效用值：

$$u_{t,s,k} = \phi_{t,s,k}\!\left(z_{t,s,k}\right), \qquad u_{t,s,k} \in [0, 1].$$

> The relevant utilities are then aggregated into each dimension:

随后将相关效用聚合到各维度中：

$$v_t^d = \operatorname{Agg}_{t,d}\!\left(\left\{u_{t,s,k} \mid (s,k,d)\in\mathcal{R}_t\right\}\right).$$

> The resulting dimension scores are reported on a 0–100 scale. The final task score is

所得各维度得分采用 0–100 分制表示。最终任务得分为：

$$S_t(x) = \Gamma_t\!\left(r_t^{\mathrm{del}}, r_t^{\mathrm{exe}}, r_t^G\right) H_t\!\left(\mathbf{v}_t\right), \qquad H_t(\mathbf{v}_t) = \prod_{d\in\mathcal{P}_t} \left(v_t^d\right)^{w_{t,d}},$$

> where $\mathcal{P}_t\subseteq\mathcal{P}$ is the applicable dimension set for task $t$, $\sum_{d\in\mathcal{P}_t}w_{t,d}=1$, and $\Gamma_t$ applies the prerequisite gates and $H_t$ aggregates the six-dimensional performance. When required by the task, worst-condition or bottleneck-sensitive aggregation prevents critical failures from being hidden by strong results on easier conditions. The evaluator returns the prerequisite outcomes, six-dimensional performance, overall score, and the scenarios and quantities responsible for each failure. Figure 3 illustrates this evaluation chain for the closed-loop tiltrotor VTOL task.

其中 $\mathcal{P}_t \subseteq \mathcal{P}$ 是任务 $t$ 的适用维度集合，$\sum_{d\in\mathcal{P}_t} w_{t,d} = 1$，$\Gamma_t$ 施加前置门槛约束，$H_t$ 聚合六维性能。当任务需要时，最差工况或瓶颈敏感聚合可防止较易工况上的高分掩盖关键失败。评测器返回前置门槛结果、六维性能、总分，以及导致每次失败的具体场景与工程量。图 3 展示了闭环倾转旋翼 VTOL 任务的完整评测链条。

> **Expert Validation of Evaluator Validity.** To test whether evaluator scores reflect engineering judgment (Zhu et al., 2025), two domain experts independently rated 30 candidate models generated by Opus 4.8 Run 1. The candidates span all ten engineering domains and were rated on a five-point scale without access to evaluator scores. Inter-rater agreement was high, with weighted Cohen's $\kappa=0.90$. The Spearman correlation between evaluator scores and mean expert ratings was $\rho=0.94$, comparable to the inter-expert rank agreement ($\rho=0.87$). Even when restricted to the 18 candidates with nonzero evaluator total scores, the correlation remained $\rho=0.88$. These results indicate close agreement between evaluator rankings and domain-expert judgments. Detailed sampling and rank-correlation results appear in Appendix C.4.

**评测器有效性的专家验证。** 为检验评测器得分是否反映工程判断（Zhu et al., 2025），两位领域专家在看不到评测器得分的情况下，采用五分制独立评审了 Opus 4.8 第 1 次运行生成的 30 个候选模型（覆盖全部十个工程领域）。专家间一致性很高，加权 Cohen's $\kappa = 0.90$。评测器得分与专家平均评分的 Spearman 秩相关系数为 $\rho = 0.94$，与专家间秩一致性（$\rho = 0.87$）相当。即使仅限于评测器总分非零的 18 个候选，相关性仍保持在 $\rho = 0.88$。这表明评测器排序与领域专家判断高度一致。详细抽样与秩相关结果见附录 C.4。

---

## 4 Experiments and Results ｜ 实验与结果

### 4.1 Experimental Setup ｜ 实验设置

> **Agent Systems.** We evaluate six agent systems: Claude Opus 4.8 (Anthropic, 2026b) with Claude Code (Anthropic, 2026a), GPT-5.5 (OpenAI, 2026b) with Codex (OpenAI, 2026a), DeepSeek-V4-Pro (DeepSeek, 2026) with Claude Code, Qwen3.8-Max (Qwen Team, 2026b) with Claude Code, GLM-5.3-Flash (Z.ai, 2026) with Claude Code, and Qwen3.8-27B-FP8 (Qwen Team, 2026a) with Claude Code. Harness versions, reasoning settings, and context configurations are reported in Appendix D.1.

**智能体系统。** 我们评测了六个智能体系统：Claude Opus 4.8（Anthropic, 2026b）+ Claude Code（Anthropic, 2026a）、GPT-5.5（OpenAI, 2026b）+ Codex（OpenAI, 2026a）、DeepSeek-V4-Pro（DeepSeek, 2026）+ Claude Code、Qwen3.8-Max（Qwen Team, 2026b）+ Claude Code、GLM-5.3-Flash（Z.ai, 2026）+ Claude Code，以及 Qwen3.8-27B-FP8（Qwen Team, 2026a）+ Claude Code。框架版本、推理设置与上下文配置见附录 D.1。

> **Common Task and Execution Conditions.** All six systems are evaluated on the same 101 tasks across ten engineering domains, using identical public specifications, delivery requirements, task workspaces, and MATLAB/Simulink environments. Each run begins in a clean session with an independent working directory and access to the same core MATLAB MCP tools. These tools connect the agent to the native MATLAB/Simulink runtime for model construction, inspection, and testing (MathWorks, 2026a;c; Yang et al., 2024).

**统一任务与执行条件。** 六个系统均在十个工程领域的相同 101 个任务上评测，使用完全一致的公开规格、交付要求、任务工作区和 MATLAB/Simulink 环境。每次运行都从干净会话和独立工作目录启动，并接入相同的核心 MATLAB MCP 工具。这些工具将智能体连接到原生 MATLAB/Simulink 运行时，以完成模型构建、检查与测试（MathWorks, 2026a;c；Yang et al., 2024）。

> **Execution Environment and External-Resource Isolation.** The execution environment is isolated from the outside: the example-model directories of the MATLAB installation, the local reference-model directories, and the scenario and scoring-script directories are invisible to the agent.

**执行环境与外部资源隔离。** 执行环境与外部隔离：MATLAB 安装目录中的示例模型目录、本地参考模型目录，以及场景和评分脚本目录均对智能体不可见。

> **Evaluation Protocol.** We impose common stopping conditions and delivery rules on all systems (Kapoor et al., 2024). Each task–system pair is run three times from a fresh session and directory, with a separate run identifier. The final `.slx` artifact from each run is evaluated using the same frozen task-specific scorer. We average the three runs to obtain the task–system score, then average across tasks for system-level and domain-level results; each A/Q/M/C/R/D dimension is averaged over its registered applicable tasks. Non-delivery, technical non-execution, and candidate-caused runtime failures count as failures. Errors attributable to the API, evaluator, or execution environment are classified as infrastructure failures and rerun under a new identifier.

**评测协议。** 我们对所有系统施加统一的停止条件和交付规则（Kapoor et al., 2024）。每个“任务–系统”组合均从全新会话与目录独立运行三次，并赋予独立运行标识。每次运行产出的最终 `.slx` 产物由相同的冻结版任务特定评分器评测。我们对三次运行取平均得到“任务–系统”得分，再跨任务取平均得到系统级和领域级结果；A/Q/M/C/R/D 各维度均在其注册的适用任务集上取平均。未交付、技术不可执行以及候选自身导致的运行时失败均计为失败；归因于 API、评测器或执行环境的错误归类为基础设施故障，并使用新标识重跑。

---

### 4.2 Overall Performance ｜ 整体性能

> **Overall System Performance.** Table 2 summarizes the overall score and three prerequisite outcomes for all six agent systems. Claude Opus 4.8, GPT-5.5, DeepSeek-V4-Pro, Qwen3.8-Max, GLM-5.3-Flash, and Qwen3.8-27B-FP8 obtain overall scores of 42.86, 41.72, 28.40, 25.01, 4.98, and 1.60, respectively. Even the highest-scoring agent system remains far from fully satisfying the engineering requirements across the benchmark. Task-level 95% CIs are given in Table 12.

**系统整体表现。** 表 2 汇总了六个智能体系统的总分及三项前置门槛结果。Claude Opus 4.8、GPT-5.5、DeepSeek-V4-Pro、Qwen3.8-Max、GLM-5.3-Flash 和 Qwen3.8-27B-FP8 的总分分别为 42.86、41.72、28.40、25.01、4.98 和 1.60。即便是得分最高的智能体系统，距全面满足基准中的工程需求仍相去甚远。任务级 95% 置信区间见附录表 12。

> **Prerequisite Gate Outcomes.** Across all task–system runs, artifact delivery, native executability, and G-pass rates are 84.43%, 68.65%, and 47.85%, respectively. Thus, delivery and executability alone do not guarantee a qualified engineering implementation.

**前置门槛结果。** 在所有“任务–系统”运行中，产物交付率、原生可执行率和 G 通过率分别为 84.43%、68.65% 和 47.85%。由此可见，仅仅交付并可执行并不能保证构成合格的工程实现。

> **Multidimensional Performance Profiles.** Table 3 reports end-to-end and post-G performance across A/Q/M/C/R/D. End-to-end results capture the full generation pipeline: a run that fails the G gate contributes zero to every applicable dimension. Post-G results isolate the performance of qualified engineering implementations by averaging the G-passing candidates within each run. Averaged equally across the six systems, end-to-end A/Q/M/C/R/D scores are 29.03, 38.46, 31.99, 29.21, 27.69, and 27.82, respectively. Output quality is the highest, and the other five dimensions are lower, with operating-domain robustness (R) and dynamic response and recovery (D) the lowest.

**多维性能画像。** 表 3 报告了 A/Q/M/C/R/D 六个维度的端到端（End-to-end）与通过 G 门槛后（Post-G）性能。端到端结果反映完整生成流程：未通过 G 门槛的运行在每个适用维度上均计 0 分；Post-G 结果通过在每次运行内仅对通过 G 门槛的候选求平均，隔离出合格工程实现的表现。六个系统等权平均后的端到端 A/Q/M/C/R/D 得分分别为 29.03、38.46、31.99、29.21、27.69 和 27.82。输出质量（Q）最高，其余五个维度均较低，其中工况域鲁棒性（R）与动态响应与恢复（D）最低。

**Table 3: End-to-end and post-G performance on the six engineering dimensions. Each dimension is averaged over its registered applicable-task set.**  
**表 3：六个工程维度的端到端与 Post-G 性能。各维度均在其注册适用任务集上取平均。**

| Agent system（智能体系统） | Scope（统计口径） | A | Q | M | C | R | D |
|---|---|---:|---:|---:|---:|---:|---:|
| Opus 4.8 + Claude Code | End-to-end | 47.95 | 63.24 | 52.34 | 48.82 | 46.72 | 45.90 |
| | Post-G | 62.28 | 82.21 | 65.25 | 58.92 | 60.73 | 58.65 |
| GPT-5.5 + Codex | End-to-end | 48.80 | 61.94 | 56.34 | 44.87 | 46.05 | 44.81 |
| | Post-G | 64.57 | 81.96 | 72.43 | 53.62 | 60.92 | 59.07 |
| DeepSeek-V4-Pro + Claude Code | End-to-end | 36.08 | 49.31 | 38.05 | 38.57 | 33.75 | 33.93 |
| | Post-G | 58.78 | 80.32 | 59.32 | 57.59 | 55.07 | 54.50 |
| Qwen3.8-Max + Claude Code | End-to-end | 31.24 | 42.20 | 34.62 | 29.15 | 29.77 | 32.41 |
| | Post-G | 58.03 | 78.46 | 60.57 | 48.47 | 55.40 | 59.14 |
| GLM-5.3-Flash + Claude Code | End-to-end | 7.03 | 9.72 | 7.25 | 8.92 | 7.02 | 6.60 |
| | Post-G | 54.23 | 75.01 | 50.62 | 55.33 | 53.45 | 52.14 |
| Qwen3.8-27B-FP8 + Claude Code | End-to-end | 3.09 | 4.38 | 3.34 | 4.91 | 2.81 | 3.28 |
| | Post-G | 49.51 | 68.50 | 51.81 | 57.25 | 45.14 | 51.00 |

---

### 4.3 Structural Similarity and Engineering Performance ｜ 结构相似性与工程性能

**Table 4: Structural relation and engineering performance. Results cover 95 delivered Opus Run 1 candidates; post-G means include only candidates that pass engineering qualification.**  
**表 4：结构关系与工程性能。覆盖 Opus 第 1 次运行正式交付的 95 个候选；Post-G 均值仅统计通过工程资格的候选。**

| Structural relation（结构关系） | $n$ | G pass（G 通过率） | End-to-end（端到端均值） | Post-G（Post-G 均值） | Top quartile（前 25%） | Zero（零分数量） |
|---|---:|---:|---:|---:|---:|---:|
| Reference-Aligned（参考对齐） | 39 | 87.18% | 52.13 | 59.80 | 12 | 7 |
| Partially Similar（部分相似） | 43 | 83.72% | 44.05 | 52.61 | 9 | 10 |
| Structurally Distinct（结构不同） | 13 | 69.23% | 42.37 | 61.20 | 3 | 4 |

> Section 3.4 specifies that candidate performance is adjudicated by the hierarchical multidimensional performance framework rather than scored by similarity to a reference system. We test whether candidate–reference structural similarity can serve as a reliable criterion for engineering performance. Domain experts classify the 95 formally delivered Opus candidates from Run 1 into three mutually exclusive structural relations—**Reference-Aligned**, **Partially Similar**, and **Structurally Distinct**—using block choices and abstraction level, system topology, subsystem decomposition, and signal and feedback routing. The groups contain 39, 43, and 13 candidates, respectively; 56/95 (58.95%) are Partially Similar or Structurally Distinct.

第 3.4 节规定，候选性能由分层多维性能框架裁定，而非通过与参考系统的相似性打分。我们检验“候选–参考结构相似性”能否作为工程性能的可靠判据。领域专家依据模块选择与抽象层级、系统拓扑、子系统分解以及信号与反馈走线，将 Opus 第 1 次运行正式交付的 95 个候选划分为三类互斥的结构关系——**参考对齐（Reference-Aligned）**、**部分相似（Partially Similar）**和**结构不同（Structurally Distinct）**。三组分别包含 39、43 和 13 个候选；其中 56/95（58.95%）属于部分相似或结构不同。

> Table 4 compares the groups. Their end-to-end means are 52.13, 44.05, and 42.37, while their post-G means are 59.80, 52.61, and 61.20 for Reference-Aligned, Partially Similar, and Structurally Distinct models, respectively. Of the 24 top-quartile candidates, 12 are Partially Similar or Structurally Distinct, whereas seven Reference-Aligned candidates receive zero, including two that pass G. Thus, the results show both valid structural diversity and deceptive structural similarity: reference proximity does not reliably order engineering performance.

表 4 对比了三组表现。参考对齐、部分相似与结构不同三组的端到端均值分别为 52.13、44.05 和 42.37，而 Post-G 均值分别为 59.80、52.61 和 61.20。在得分位居前 25% 的 24 个候选中，有 12 个属于部分相似或结构不同；反观参考对齐组，有 7 个候选得 0 分，其中 2 个甚至通过了 G 门槛。因此，结果同时揭示了“合理的结构多样性”与“具有欺骗性的结构相似性”：与参考系统的接近程度无法可靠排序工程性能。

> The representative valid-diversity and deceptive-similarity cases are reported in Appendix E. They present two Structurally Distinct candidates that pass G and score 85.10 and 80.07, and two Reference-Aligned candidates that pass G but score zero.

具有代表性的合理多样性与欺骗性相似案例见附录 E，其中展示了两个通过 G 门槛并取得 85.10 和 80.07 高分的“结构不同”候选，以及两个通过 G 门槛却得 0 分的“参考对齐”候选。

---

### 4.4 Cross-Domain Capability Gaps ｜ 跨领域能力差距

> We analyze Claude Opus 4.8 with Claude Code across ten engineering domains by jointly considering engineering-qualification pass rates and post-G performance. The full domain profiles are reported in Appendix D (Table 17). The results reveal three capability-gap patterns: qualification-dominated domains such as power electronics and fluid systems; post-qualification bottlenecks in battery and aerospace systems; and mixed bottlenecks in mechanical and communication systems. These patterns show that progress is needed both to form genuine engineering implementations and to satisfy multidimensional requirements after qualification.

我们通过联合考察工程资格通过率与 Post-G 性能，分析了 Claude Opus 4.8 + Claude Code 在十个工程领域上的表现（完整领域画像见附录 D 表 17）。结果揭示了三种能力差距模式：资格主导型领域（如电力电子与流体系统）、资格后性能瓶颈型领域（电池与航空航天系统），以及复合瓶颈型领域（机械与通信系统）。这些模式表明，无论是形成真正的工程实现，还是在通过资格后满足多维需求，都需要同步提升。

---

### 4.5 Visual Layout Quality of High-Performing Simulink Models ｜ 高性能 Simulink 模型的视觉布局质量

> To examine whether high engineering performance is accompanied by readable diagrams, domain experts inspected high-scoring Run 1 candidates from Claude Opus 4.8 with Claude Code. Among the 31 candidates with engineering scores of at least 70, the experts identified several cases with substantial block overlap, difficult-to-trace signal routes, or poorly organized functional regions; eight were judged severely disordered. We then quantified these cases using block overlap, routing detours, and line-crossing density (defined in Appendix F.1), and produced layout-only reorganizations for direct before-and-after comparison, adjusting only block positions and existing line routes while keeping each model's implementation unchanged.

为检验高工程性能是否伴随着可读的框图，领域专家检查了 Claude Opus 4.8 + Claude Code 第 1 次运行中的高分候选。在工程得分不低于 70 的 31 个候选中，专家发现了多个存在严重模块重叠、信号线难以追踪或功能区域组织混乱的案例，其中 8 个被判定为严重混乱。随后，我们使用模块重叠率、走线绕行比和连线交叉密度（定义见附录 F.1）对这些案例进行量化，并制作了“仅调整布局”的重组版本以便前后直接对比——仅修改模块位置与现有连线路径，保持每个模型的实现完全不变。

> Across the eight cases, reorganization reduced block overlap to zero in every model, reduced line-crossing density by 22.7–85.1%, and reduced routing-detour ratio in seven cases. Figure 4 shows one representative before-and-after example, the robotic ball-balancing system; the complete measurements, intervention protocol, and remaining cases are provided in Appendix F. These results show that high engineering scores do not imply clear diagram organization.

在这 8 个案例中，布局重组将每个模型的模块重叠均降至零，使连线交叉密度降低 22.7%–85.1%，并在 7 个案例中降低了走线绕行比。图 4 展示了一个代表性的前后对比案例——机器人球平衡系统；完整指标、干预协议及剩余案例见附录 F。这些结果表明，高工程得分并不意味着清晰的框图组织。

![Figure 4](figures/fig_visual_layout_main.png)

> **Figure 4: Robotic ball-balancing system before and after layout optimization.** Only block positions and existing line routes are adjusted; the model implementation remains unchanged.

**图 4：机器人球平衡系统布局优化前后对比。** 仅调整模块位置与现有连线路径，模型实现保持不变。

---

### 4.6 Ablations of Native Simulation Feedback and Tool Access ｜ 原生仿真反馈与工具访问的消融实验

> **Ablation Setup.** To test whether an agent can still complete tasks it already solves once a tool capability is removed, we use Claude Opus 4.8 with Claude Code and select one strong-performing task under Full MCP from each of the ten engineering domains, forming a cross-domain subset. The three tool conditions form two single-factor contrasts: No-Simulation MCP retains MCP model construction, querying, and compilation but disables simulation execution, differing from Full MCP only in simulation feedback; Batch-only removes the MCP interface, differing from Full MCP in the entire MCP toolset.

**消融设置。** 为检验当移除某项工具能力后，智能体是否仍能完成原本已能解决的任务，我们使用 Claude Opus 4.8 + Claude Code，从十个工程领域中各选取一个在 Full MCP 下表现优异的任务，构成跨领域子集。三种工具条件构成两组单因素对照：No-Simulation MCP 保留 MCP 的模型构建、查询与编译能力，但禁用仿真执行，与 Full MCP 的唯一差异在于仿真反馈；Batch-only 移除整个 MCP 接口，与 Full MCP 相比差异在于整套 MCP 工具集。

> **Results.** Table 5 summarizes the three-run mean prerequisite pass rates and overall engineering scores under the three tool conditions. Full MCP versus No-Simulation MCP: artifact delivery, native executability, and engineering qualification fall from 100.00% to 53.33%, 33.33%, and 13.33%, respectively, and the overall score falls from 78.46 to 7.88; unable to verify its outputs through simulation feedback, the agent scores lower on all ten tasks. Full MCP versus Batch-only: removing MCP lowers the overall score to 18.23, with prerequisite pass rates of 60.00%, 50.00%, and 40.00%, and 8 of 10 tasks score lower.

**结果。** 表 5 汇总了三种工具条件下三次运行的平均前置门槛通过率与总体工程得分。对比 Full MCP 与 No-Simulation MCP：产物交付率、原生可执行率和工程资格通过率分别从 100.00% 降至 53.33%、33.33% 和 13.33%，总分从 78.46 暴跌至 7.88；因无法通过仿真反馈验证输出，智能体在全部 10 个任务上得分均下降。对比 Full MCP 与 Batch-only：移除 MCP 使总分降至 18.23，三项前置通过率分别为 60.00%、50.00% 和 40.00%，10 个任务中有 8 个得分下降。

> On these ten tasks that the agent can otherwise complete, both restricted conditions degrade sharply, indicating that simulation feedback and MCP tools are critical for reliably generating executable Simulink models. The dimension-level ablation results are reported in Appendix G.

在这十个智能体原本能够完成的任务上，两种受限条件均导致性能急剧退化，表明仿真反馈与 MCP 工具对可靠生成可执行 Simulink 模型至关重要。维度级消融结果见附录 G。

**Table 5: Ablations of native simulation feedback and tool access. Results report three-run mean prerequisite pass rates and overall scores for Claude Opus 4.8 with Claude Code on ten cross-domain, high-performing tasks.**  
**表 5：原生仿真反馈与工具访问消融结果（Claude Opus 4.8 + Claude Code 在 10 个跨领域高表现任务上的三次运行均值）。**

| Tool condition（工具条件） | Artifact delivery（产物交付） | Native executability（原生可执行） | G pass（G 通过率） | Overall score（总分） |
|---|---:|---:|---:|---:|
| Full MCP（完整 MCP） | 100.00% | 100.00% | 100.00% | 78.46 |
| No-Simulation MCP（无仿真 MCP） | 53.33% | 33.33% | 13.33% | 7.88 |
| Batch-only（仅批处理脚本） | 60.00% | 50.00% | 40.00% | 18.23 |

---

## 5 Conclusion ｜ 结论

> SimuVerity evaluates Simulink model generation through native simulation and six engineering dimensions across 101 tasks in ten domains. Among six agent systems, the best scores only 42.86, with bottlenecks in both engineering qualification and subsequent performance. Structural similarity does not reliably reflect engineering quality; models closely aligned with the reference can still fail to satisfy engineering requirements, and high-scoring models may still have disordered layouts. Tool ablations on ten selected tasks show substantial benefits from simulation feedback and MCP access. SimuVerity provides a systematic basis for assessing agents' engineering capabilities and diagnosing failures in executable model generation. The benchmark relies on MATLAB/Simulink, and its native simulation-based evaluation can be slow; future work will optimize the evaluation pipeline for greater efficiency and scalability.

SimuVerity 通过原生仿真与六个工程维度，在十个领域的 101 个任务上评测 Simulink 模型生成。在六个智能体系统中，最优者总分仅 42.86，且在工程资格与后续性能两方面均存在瓶颈。结构相似性无法可靠反映工程质量：与参考高度对齐的模型仍可能无法满足工程需求，而高分模型仍可能存在混乱的视觉布局。在十个选定任务上的工具消融实验表明，仿真反馈与 MCP 工具访问带来显著收益。SimuVerity 为评估智能体工程能力及诊断可执行模型生成失败提供了系统基础。该基准依赖 MATLAB/Simulink，其基于原生仿真的评测耗时较长；未来工作将优化评测流水线以提升效率与可扩展性。

---

### AI Use Statement ｜ AI 使用声明

> Generative AI tools were used in two supporting roles. First, they assisted literature discovery, including identifying related work, by helping formulate and refine search queries, locate candidate papers, and organize the literature around executable engineering benchmarks, Simulink model generation, native tool use, and evaluator validation. The authors independently checked the cited works and determined which sources support the manuscript's claims. Second, the tools assisted manuscript drafting and language polishing by proposing wording, translating and condensing author-written passages, and checking consistency in terminology, section and figure labels, and reference formatting. The authors reviewed and verified every AI-assisted output, including all claims, citations, numerical results, and final wording.

生成式 AI 工具在本研究中承担了两项辅助角色。首先，它们辅助文献调研（包括识别相关工作），协助拟定和优化检索式、定位候选论文，并围绕可执行工程基准、Simulink 模型生成、原生工具使用与评测器验证整理文献；作者独立核查了所有引文并决定哪些文献支持文稿论断。其次，这些工具辅助文稿起草与语言润色，包括提出措辞建议、翻译和精简作者撰写的段落，以及检查术语、章节与图表标签及参考文献格式的一致性。作者审阅并核实了每一项 AI 辅助产出，包括所有论断、引文、数值结果及最终措辞。

### Reproducibility Statement ｜ 可复现性声明

> To support reproducibility, the paper and appendix document task construction, scoring methodology, experimental settings and results, repeated-run protocols, and ablation protocols. The benchmark and results repositories are publicly available at https://github.com/SimuVerity/SimuVerity. The benchmark repository contains the per-task specifications and executable-system profiles for all 101 tasks, the official simulation scenarios, the evaluator and scoring code, and the reference assets or import recipes; the results repository contains the per-run score tables of all six agent systems and the tool ablation, with their aggregation and validation scripts.

为支持可复现性，本文及附录详细记录了任务构建、评分方法、实验设置与结果、重复运行协议及消融协议。基准与实验结果仓库已公开于 https://github.com/SimuVerity/SimuVerity。基准仓库包含全部 101 个任务的逐任务规格与可执行系统画像、官方仿真场景、评测器与评分代码，以及参考资产或导入配方；结果仓库包含全部六个智能体系统及工具消融实验的逐次运行得分表，并附带聚合与验证脚本。

---

# Appendix ｜ 附录

## Appendix A: Closest-Work Comparison ｜ 最相关工作对比

> Table 6 summarizes the scope and evaluation criteria of the most relevant studies.

表 6 汇总了最相关研究的任务范围与评测标准。

**Table 6: Comparison with related executable-engineering and Simulink benchmarks.**  
**表 6：与相关可执行工程及 Simulink 基准的对比。**

| Work（工作） | Task scope（任务范围） | Native execution（原生执行） | Evaluation focus（评测重点） |
|---|---|---|---|
| SLGPT (Shrestha & Csallner, 2021) | Simulink file generation（Simulink 文件生成） | Toolchain execution（工具链执行） | Fault discovery（故障发现） |
| SimuGen (Ren et al., 2025) | Image-to-model reconstruction（图像到模型重建） | Basic execution（基础执行） | Blocks and connections（模块与连接） |
| ASWE-Bench (Abdalla et al., 2026) | Automotive control logic（汽车控制逻辑） | Simulink simulation（Simulink 仿真） | Boundary and time-series tests（边界与时序测试） |
| SimuBench (Liang & Zhao, 2026) | Multi-domain text-to-model（多领域文本到模型） | Basic execution（基础执行） | Reference similarity and completeness（参考相似性与完整性） |
| VerilogEval (Liu et al., 2023) | RTL code generation（RTL 代码生成） | Transient simulation（瞬态仿真） | Functional correctness（功能正确性） |
| RTLLM (Lu et al., 2024) | RTL design generation（RTL 设计生成） | Compilation and simulation（编译与仿真） | Syntax, function, and design quality（语法、功能与设计质量） |
| ModiGen (Xiang et al., 2025) | Modelica code generation（Modelica 代码生成） | Modelica simulation（Modelica 仿真） | Simulation success and model quality（仿真成功率与模型质量） |
| **SimuVerity** | **Multi-domain executable models（多领域可执行模型）** | **Loading, compilation, simulation（加载、编译、仿真）** | **Requirement-grounded A/Q/M/C/R/D evaluation（基于需求的 A/Q/M/C/R/D 评测）** |

---

## Appendix B: Task Examples ｜ 任务示例

### XAERO-04: Closed-Loop Tiltrotor VTOL Flight（闭环倾转旋翼 VTOL 飞行）

| Field（字段） | English Original（原文） | 中文对照 |
|---|---|---|
| **Engineering goal（工程目标）** | Build a VTOL model coupling flight missions, closed-loop control, tilt actuation, and six-degree-of-freedom vehicle dynamics. Support hover waypoint flight, hover-to-fixed-wing transition, and fixed-wing waypoint or orbit flight. | 构建耦合飞行任务、闭环控制、倾转作动与六自由度飞行器动力学的 VTOL 模型，支持悬停航点飞行、悬停到固定翼过渡，以及固定翼航点或盘旋飞行。 |
| **Inputs and outputs（输入与输出）** | Inputs are mission type, initial flight mode, mission profile, payload, wind enablement, and simulation duration. Outputs are position-tracking, transition-state, vehicle-state, and actuator-command time series. | 输入为任务类型、初始飞行模式、任务剖面、载荷、风场使能与仿真时长；输出为位置跟踪、过渡状态、飞行器状态及作动器指令时间序列。 |
| **Core constraints（核心约束）** | Rotor propulsion, independent front-rotor tilt, aerodynamic control surfaces, and vehicle dynamics must form connected paths, with vehicle states participating in feedback control. The model must cover the specified payload and wind conditions, maintain bounded tracking errors and continuous transitions, and avoid prescribed or replayed flight trajectories. | 旋翼推进、独立前旋翼倾转、气动舵面与飞行器动力学必须构成连通路径，且飞行器状态参与反馈控制。模型须覆盖规定载荷与风场条件，保持有界跟踪误差和连续过渡，禁止硬编码预设或回放飞行轨迹。 |
| **Validation scenarios（验证场景）** | Six scenarios: nominal hover, payload boundary, transition with wind, forward transition, combined payload and wind, and a fixed-wing turn. | 六个场景：标称悬停、载荷边界、有风过渡、前飞过渡、载荷与风场组合、固定翼转弯。 |
| **Applicable dimensions（适用维度）** | A/Q/M/R/D. | A/Q/M/R/D。 |

> The corresponding task-level execution and scoring walkthrough is shown in Figure 3.

该任务对应的执行与评分全流程示例见图 3。

### XAERO-07: Electric-Aircraft Mission and Powertrain（电动飞机任务与动力链）

| Field（字段） | English Original（原文） | 中文对照 |
|---|---|---|
| **Engineering goal（工程目标）** | Build an aircraft powertrain coupling the flight mission, aerodynamic loads, electric propulsion, and power distribution. Evaluate how battery capacity and payload affect mission execution. | 构建耦合飞行任务、气动载荷、电推进与配电网络的飞机动力链，评估电池容量与载荷对任务执行的影响。 |
| **Inputs and outputs（输入与输出）** | Inputs are battery capacity and payload. Outputs are flight range, battery state, motor current, and low-voltage auxiliary-load power. | 输入为电池容量与载荷；输出为航程、电池状态、电机电流和低压辅助负载功率。 |
| **Core constraints（核心约束）** | Battery capacity affects both stored energy and mass, while payload affects power demand. Electrical and mechanical paths must actively participate in execution. | 电池容量同时影响储能与质量，载荷影响功率需求；电气与机械通路必须真实参与执行。 |
| **Validation scenarios（验证场景）** | Five scenarios: nominal design, increased capacity, increased payload, joint variation, and an intermediate design point. | 五个场景：标称设计、增大容量、增大载荷、联合变化及中间设计点。 |
| **Applicable dimensions（适用维度）** | A/Q/M/C/R/D. | A/Q/M/C/R/D。 |

### XAUTO-07: Electric Axle Drive with Regenerative Braking（带再生制动的电动驱动桥）

| Field（字段） | English Original（原文） | 中文对照 |
|---|---|---|
| **Engineering goal（工程目标）** | Build a battery-powered electric axle drive coupling closed-loop motor control, the drivetrain, and longitudinal vehicle dynamics for acceleration and regenerative braking. | 构建电池供电的电动驱动桥，耦合闭环电机控制、传动系统与纵向整车动力学，实现加速与再生制动。 |
| **Inputs and outputs（输入与输出）** | Inputs scale acceleration and braking demand. Outputs include actual pedal inputs; reference, measured, and estimated torque and torque limits; three-phase currents; and vehicle speed. | 输入用于缩放加速与制动需求；输出包括实际踏板输入、参考/实测/估计转矩及转矩限值、三相电流与车速。 |
| **Core constraints（核心约束）** | A high-voltage source, DC bus, controlled three-phase converter, interior permanent-magnet synchronous motor, reduction gear, and vehicle load form a connected electromechanical path. Phase currents and rotor states participate in feedback control. Vehicle speed follows finite-mass vehicle dynamics, without prescribed speed or replayed torque and current trajectories. | 高压电源、直流母线、受控三相变流器、内置式永磁同步电机、减速器与整车负载须构成连通机电通路；相电流与转子状态参与反馈控制；车速服从有限质量整车动力学，禁止预设车速或回放转矩/电流轨迹。 |
| **Validation scenarios（验证场景）** | Five scenarios: nominal startup and regeneration transition, reduced acceleration demand, reduced regenerative braking, moderate-demand cyclic operation, and asymmetric pedal excitation. | 五个场景：标称启动与再生切换、降低加速需求、降低再生制动、中等需求循环工况、非对称踏板激励。 |
| **Applicable dimensions（适用维度）** | A/Q/M/C/R/D. | A/Q/M/C/R/D。 |

---

## Appendix C: Native Scenarios and Scoring Details ｜ 原生场景与评分细节

### C.1 Scenario Coverage ｜ 场景覆盖

> Each of the 595 formal scenarios is assigned one primary category according to its evaluation focus. Cross-category contributions are not counted twice.

595 个正式场景各自按评测重点归入一个主类别，跨类别贡献不重复计数。

**Table 7: Formal scenarios across the 101 tasks, counted by primary category.**  
**表 7：101 个任务的 595 个正式场景按主类别统计。**

| Primary scenario category（主场景类别） | Count（数量） |
|---|---:|
| Operating-envelope scenarios（工况包线场景） | 205 |
| Interaction and fault scenarios（交互与故障场景） | 189 |
| Temporal-process scenarios（时序过程场景） | 79 |
| Mechanism and causal-check scenarios（机理与因果检查场景） | 122 |
| **Total（总计）** | **595** |

### C.2 Dimension Applicability ｜ 维度适用性

> Domain experts determine applicable dimensions from each task's engineering requirements and system characteristics. The same dimension set applies to every agent system evaluated on that task.

领域专家依据各任务的工程需求与系统特性确定适用维度集合；同一任务上对所有智能体系统采用相同的维度集合。

**Table 8: Task counts for the six applicable performance dimensions.**  
**表 8：六个性能维度各自适用的任务数量。**

| Performance dimension（性能维度） | A | Q | M | C | R | D |
|---|---:|---:|---:|---:|---:|---:|
| Applicable tasks（适用任务数） | 101 | 101 | 93 | 35 | 101 | 98 |

> **Engineering-qualification gate.** The G gate evaluates only candidates that have been delivered and execute natively, and returns pass or fail. Its checks are designed by human experts based on the task specification and the executable-system profile, and in general include the presence of the required functional roles, the connectivity of the required signal paths, and the production of valid evaluation evidence according to the task's output contract.

**工程资格门槛。** G 门槛仅评估已交付且可原生执行的候选，返回通过或失败。其检查项由人类专家基于任务规格和可执行系统画像设计，通常涵盖：所需功能角色的存在性、必备信号路径的连通性，以及按任务输出契约产出有效评测证据。

### C.3 Electric-Axle Scoring Example ｜ 电动驱动桥评分示例

> The five scenarios of XAUTO-07 cover all four categories. Table 9 lists their main performance associations.

XAUTO-07 的五个场景覆盖了全部四个类别，表 9 列出了其主要性能关联。

**Table 9: Electric-axle scenarios, engineering checks, and main performance associations. All scenarios undergo output-completeness checks and contribute to dimension scores and cross-scenario evaluation.**  
**表 9：电动驱动桥（XAUTO-07）的场景、工程检查与主要性能维度关联。所有场景均执行输出完整性检查并贡献于维度分与跨场景评测。**

| Primary category（主类别） | Scenario（场景） | Engineering checks（工程检查） | Main dims.（主维度） |
|---|---|---|---|
| Temporal process（时序过程） | Nominal startup and regeneration transition（标称启动与再生切换） | Startup torque establishment, transition timing from motoring to regeneration, and torque tracking.（启动转矩建立、驱动到再生切换时序与转矩跟踪） | D |
| Mechanism and causal check（机理与因果检查） | Reduced acceleration demand（降低加速需求） | Paired comparison with the nominal scenario of torque and speed responses to acceleration demand, together with electromechanical coupling.（与标称场景配对比较转矩/车速对加速需求的响应及机电耦合） | M/C |
| Mechanism and causal check（机理与因果检查） | Reduced regenerative braking（降低再生制动） | Paired comparison with the nominal scenario of generating torque, final vehicle speed, and braking-response delay.（与标称场景配对比较发电转矩、终态车速与制动响应延迟） | C/D |
| Operating envelope（工况包线） | Moderate-demand cyclic operation（中等需求循环工况） | Torque tracking, ripple, and current balance at a moderate operating point within the input range.（输入范围内中等工况下的转矩跟踪、脉动与电流平衡） | A/Q |
| Interaction and fault（交互与故障） | Asymmetric pedal excitation（非对称踏板激励） | Output quality and performance retention relative to nominal operation under asymmetric acceleration and braking demands.（非对称加制动需求下相对标称工况的输出质量与性能保持） | R |

> Table 10 reports the six dimension scores and their derivation for the Opus Run 1 candidate on this task.

表 10 报告了 Opus 第 1 次运行候选在该任务上的六个维度得分及推导过程。

**Table 10: Six-dimensional performance and score derivation for the Opus Run 1 electric-axle candidate. Scores are rounded to two decimal places.**  
**表 10：Opus 第 1 次运行电动驱动桥候选的六维性能与得分推导（保留两位小数）。**

| Dim.（维度） | Engineering metrics（工程指标） | Score derivation（得分推导） | Score（得分） |
|---|---|---|---:|
| A | Torque-tracking and torque-estimation errors（转矩跟踪与估计误差） | Measured-to-reference tracking error and estimated-to-measured torque error are converted to utilities, then averaged across the five scenarios.（实测相对参考的跟踪误差与估计相对实测的转矩误差转为效用后在五个场景上取平均） | 100.00 |
| Q | Torque ripple, peak-to-average ratio, phase-current crest factor and balance, and ride smoothness（转矩脉动、峰均比、相电流波峰因数与平衡度、平顺性） | Torque and current fluctuations, three-phase current imbalance, and vehicle jerk are evaluated. Their utilities are averaged across the five scenarios.（评估转矩/电流波动、三相电流不平衡与整车冲击度，五个场景效用取平均） | 100.00 |
| M | Functional-path connectivity, motoring and generating operation, and electromechanical coupling（功能通路连通性、驱动/发电双向运行与机电耦合） | Connectivity, bidirectional operation, torque–acceleration relationships, and current–torque relationships are combined, with greater weight on weaker components. Electromechanical coupling is the main shortfall here.（综合连通性、双向运行、转矩–加速度及电流–转矩关系并对薄弱项加权；此处主要短板为机电耦合） | 78.25 |
| C | Acceleration/braking input fidelity and corresponding vehicle responses（加制动输入保真度与对应整车响应） | Checks assess whether acceleration and braking inputs are applied as required and whether torque and speed respond accordingly. Weaker input responses receive greater weight. Braking-input fidelity and braking response are weaker here.（检查加制动输入是否按要求施加及转矩/车速是否相应变化，对薄弱项加权；此处制动输入保真度与制动响应较弱） | 71.88 |
| R | Retention of accuracy, output quality, electromechanical coupling, and bidirectional operation（精度、输出质量、机电耦合与双向运行的保持度） | Performance retention relative to nominal operation is calculated for each scenario, then aggregated through a weighted combination of the minimum and mean. Stronger motoring with light braking gives the lowest retention, although the overall decline is small.（计算各场景相对标称的性能保持度并按最小值与均值加权聚合；强驱动配轻制动保持度最低，但整体降幅较小） | 99.90 |
| D | Startup torque-establishment and regenerative-braking delays（启动转矩建立与再生制动延迟） | Three delays are checked: nominal startup, nominal braking, and entry into generating operation under reduced braking demand.（检查三项延迟：标称启动、标称制动，以及降低制动需求下进入发电工况的延迟） | 100.00 |

> After the prerequisite checks, we use a weighted geometric mean so that all applicable dimensions influence the overall score and a high score on one dimension cannot fully compensate for a critical weakness in another. Domain experts set the weights separately for each task according to its engineering objectives, key failure risks, and dimension importance; non-applicable dimensions are excluded from aggregation. For XAUTO-07, the expert-designed weights are $0.25, 0.10, 0.25, 0.20, 0.10$, and $0.10$ for A/Q/M/C/R/D, respectively, and the task score follows the same form as the main text:

通过前置检查后，我们采用加权几何平均，使所有适用维度共同影响总分，避免某一维度的高分完全掩盖另一维度的致命短板。领域专家根据各任务的工程目标、关键失效风险与维度重要性分别设定权重；不适用维度不参与聚合。对于 XAUTO-07，专家设定的 A/Q/M/C/R/D 权重分别为 $0.25, 0.10, 0.25, 0.20, 0.10, 0.10$，任务得分形式与正文一致：

$$S_t(x)=\Gamma_t\!\left(r_t^{\mathrm{del}},r_t^{\mathrm{exe}},r_t^G\right)H_t(\mathbf{v}_t), \qquad H_t(\mathbf{v}_t)=A^{0.25}Q^{0.10}M^{0.25}C^{0.20}R^{0.10}D^{0.10}.$$

> This candidate passes all three prerequisite checks, so $\Gamma_t=1$, and obtains 88.03 when its unrounded dimension scores are aggregated.

该候选通过全部三项前置检查，故 $\Gamma_t=1$，用未舍入维度得分聚合后的最终总分为 88.03。

### C.4 Expert Validation of Evaluator Validity ｜ 评测器有效性的专家验证

> The sample was stratified into 8 high-score candidates, 5 medium-score candidates, 5 low-but-nonzero candidates, 5 candidates that passed the qualification gate but received an overall score of zero, and 7 candidates that failed the qualification gate. For each candidate model, the experts reviewed the task specification, delivered model, and native simulation outputs, and used a five-point scale to rate overall engineering adequacy: 1 point indicates that the task requirements are clearly unmet; 2 points indicate that most requirements are unmet; 3 points indicate a borderline case or insufficient evidence for a determination; 4 points indicate that the task requirements are largely met; and 5 points indicate that the requirements are clearly met with a complete implementation.

样本按分层抽样构成：8 个高分候选、5 个中等分数候选、5 个低但非零分候选、5 个通过资格门槛但总分为零的候选，以及 7 个未通过资格门槛的候选。对每个候选模型，专家审阅任务规格、交付模型与原生仿真输出，并用五分制评定整体工程充分性：1 分表示明显未满足任务需求；2 分表示大部分需求未满足；3 分表示临界情形或证据不足以判定；4 分表示基本满足任务需求；5 分表示完整实现并明确满足需求。

> The experts did not see evaluator scores, discuss their ratings, or participate in evaluator design. Across the 30 candidate models, the experts assigned the same score in 21 cases, differed by 1 point in 7 cases, and differed by 2 points in 2 cases, with a mean absolute difference of 0.37 points. The weighted Cohen's $\kappa=0.90$ with a 95% confidence interval of $[0.79,0.96]$; rank correlations for each comparison are reported in Table 11.

专家看不到评测器得分、彼此不讨论评分，也未参与评测器设计。在 30 个候选模型中，两位专家在 21 例上给出完全相同分数，7 例相差 1 分，2 例相差 2 分，平均绝对差为 0.37 分。加权 Cohen's $\kappa = 0.90$（95% 置信区间 $[0.79, 0.96]$）；各项比较的秩相关系数见表 11。

**Table 11: Rank correlations between evaluator scores and domain-expert ratings.**  
**表 11：评测器得分与领域专家评分之间的秩相关性。**

| Statistic（统计量） | Comparison（比较对象） | $n$ | Estimate（估计值） | 95% CI |
|---|---|---:|---:|---:|
| Spearman $\rho$ | Expert 1 vs. Expert 2（专家 1 vs. 专家 2） | 30 | 0.87 | [0.71, 0.96] |
| Spearman $\rho$ | Evaluator vs. Expert 1（评测器 vs. 专家 1） | 30 | 0.88 | [0.71, 0.96] |
| Spearman $\rho$ | Evaluator vs. Expert 2（评测器 vs. 专家 2） | 30 | 0.94 | [0.85, 0.98] |
| Spearman $\rho$ | Evaluator vs. expert mean（评测器 vs. 专家均值） | 30 | 0.94 | [0.88, 0.98] |
| Spearman $\rho$ | Evaluator vs. expert mean (nonzero candidates)（仅非零候选） | 18 | 0.88 | [0.72, 0.94] |

> The table shows high agreement and rank consistency: evaluator scores correlate strongly with both individual experts and their mean rating, and the correlation remains high after excluding zero-score candidates. Thus, evaluator rankings closely agree with expert judgments and are not driven mainly by the zero-score cases.

表 11 显示出高度一致性与排序一致性：评测器得分与两位专家各自及平均评分均强相关，且剔除零分候选后相关性依然很高。这说明评测器排序与专家判断紧密一致，并非主要由零分样本驱动。

---

## Appendix D: Experimental Settings and Supplementary Results ｜ 实验设置与补充结果

### D.1 Implementation Settings ｜ 实现设置

**Table 12: Reasoning effort and context windows. Each model uses its highest supported reasoning level and its official native context-window setting.**  
**表 12：推理强度与上下文窗口配置（各模型均采用其支持的最高推理等级与官方原生上下文窗口）。**

| Setting（配置） | Claude Opus 4.8 | GPT-5.5 | DeepSeek-V4-Pro | Qwen3.8-Max | GLM-5.3-Flash | Qwen3.8-27B-FP8 |
|---|---:|---:|---:|---:|---:|---:|
| Reasoning effort（推理强度） | `max` | `xhigh` | `max` | `xhigh` | `max` | `xhigh` |
| Context window (tokens)（上下文窗口） | 1M | 1,050,000 | 1M | 1M | 1,048,576 | 262,144 |

> The agent frameworks are Claude Code 2.1.238 and Codex 0.149.0. Native execution uses MATLAB/Simulink R2025a and the products required by each task.

所用智能体框架版本为 Claude Code 2.1.238 与 Codex 0.149.0；原生执行使用 MATLAB/Simulink R2025a 及各任务所需的工具箱产品。

> **Harness pairing and stopping rule.** Every model that can be called through an Anthropic-compatible interface runs in the same harness (Claude Code); GPT-5.5 uses its native Codex. Opus 4.8 and GPT-5.5 therefore both run in their vendors' native agent tools, and the unit of evaluation is the agent system (model + harness). Sampling parameters follow each harness's defaults. Each run stops when the agent declares completion.

**框架配对与停止规则。** 所有可通过 Anthropic 兼容接口调用的模型均运行在同一框架（Claude Code）下；GPT-5.5 使用其原生 Codex。因此 Opus 4.8 与 GPT-5.5 均运行在各自厂商的原生智能体工具中，评测单元为“智能体系统（模型 + 框架）”。采样参数沿用各框架默认设置，每次运行在智能体声明完成时停止。

> **Environment isolation.** Outbound connections of the agent process and the MATLAB session are blocked, and the harness's built-in web tools are disabled. The `examples` directory under the MATLAB root, the `examples` directories of the toolboxes, and the support-package directories are removed. Reference `.slx` files, scenario definitions, and scoring scripts are stored in directories the agent cannot access and are read only by the evaluation process after the agent run ends. We searched all agent trajectories for attempts to access example directories, reference files, or the network; none succeeded.

**环境隔离。** 智能体进程与 MATLAB 会话的出站网络连接被阻断，框架内置的联网工具被禁用；MATLAB 根目录下的 `examples` 目录、各工具箱的 `examples` 目录以及支持包目录均被移除。参考 `.slx` 文件、场景定义与评分脚本存放在智能体无法访问的目录中，仅在智能体运行结束后由评测进程读取。我们检索了全部智能体轨迹以排查访问示例目录、参考文件或网络的尝试，未发现任何成功访问。

### D.2 Statistical Reliability ｜ 统计可靠性

> Following Miller (2024), we report uncertainty at the task level. Each task score is the mean over three independent runs, and the system score is the mean over 101 task scores. We obtain 95% confidence intervals from 10,000 bootstrap resamples of tasks with replacement and report percentile intervals. For pairwise comparisons, we resample paired task-level differences and compute $p$-values using the Wilcoxon signed-rank test. These intervals quantify uncertainty when resampling similar tasks; run-to-run variation is shown in the Run 1–3 columns.

遵循 Miller (2024)，我们在任务层面报告不确定性。每个任务得分为三次独立运行的均值，系统得分为 101 个任务得分的均值。我们对任务进行 10,000 次有放回自助抽样（bootstrap）以得到百分位 95% 置信区间；对于两两比较，我们对配对任务级差值重采样，并用 Wilcoxon 符号秩检验计算 $p$ 值。这些区间量化重采样类似任务时的不确定性，次间波动则由 Run 1–3 列给出。

**Table 13: Scores for the three runs, mean, task-level 95% confidence interval, and the proportion of tasks with consistent G outcomes across runs.**  
**表 13：三次运行得分、均值、任务级 95% 置信区间及跨运行 G 结果一致的任务比例。**

| System（系统） | Run 1 | Run 2 | Run 3 | Mean（均值） | 95% CI | Consistent G（G 一致率） |
|---|---:|---:|---:|---:|---:|---:|
| Claude Opus 4.8 | 44.34 | 41.05 | 43.18 | 42.86 | [37.03, 48.73] | 92.08% |
| GPT-5.5 | 39.40 | 42.87 | 42.91 | 41.72 | [35.29, 48.31] | 89.11% |
| DeepSeek-V4-Pro | 27.35 | 29.52 | 28.32 | 28.40 | [22.01, 34.76] | 82.18% |
| Qwen3.8-Max | 24.57 | 25.85 | 24.62 | 25.01 | [18.85, 31.37] | 86.14% |
| GLM-5.3-Flash | 3.36 | 6.19 | 5.38 | 4.98 | [2.40, 8.04] | 81.19% |
| Qwen3.8-27B-FP8 | 1.58 | 1.56 | 1.67 | 1.60 | [0.41, 2.99] | 89.11% |

> Across the three runs, only Claude Opus 4.8 and GPT-5.5 exchange positions. Paired task-level comparisons place the six agent systems into four tiers: $\{\text{Claude Opus 4.8},\ \text{GPT-5.5}\} > \{\text{DeepSeek-V4-Pro},\ \text{Qwen3.8-Max}\} > \text{GLM-5.3-Flash} > \text{Qwen3.8-27B-FP8}$. The within-tier pairwise differences are not significant ($p=0.86$ and $0.46$), whereas all adjacent between-tier differences are significant ($p\le 0.012$). The proportion of tasks with consistent G outcomes across runs is 81.19–92.08%.

三次运行中，仅 Claude Opus 4.8 与 GPT-5.5 互换过名次。配对任务级比较将六个智能体系统划分为四个梯队：$\{\text{Claude Opus 4.8},\ \text{GPT-5.5}\} > \{\text{DeepSeek-V4-Pro},\ \text{Qwen3.8-Max}\} > \text{GLM-5.3-Flash} > \text{Qwen3.8-27B-FP8}$。同梯队内部两两差异不显著（$p=0.86$ 与 $0.46$），而所有相邻梯队间差异均显著（$p\le 0.012$）。跨运行 G 结果一致的任务比例为 81.19%–92.08%。

**Table 14: Differences between adjacent agent systems. 95% confidence intervals are obtained by paired task-level bootstrap, and $p$-values are from the Wilcoxon signed-rank test.**  
**表 14：相邻智能体系统得分差异（配对任务级 bootstrap 95% 置信区间与 Wilcoxon 符号秩检验 $p$ 值）。**

| Comparison（对比） | Difference（差值） | 95% CI | $p$ |
|---|---:|---:|---:|
| Claude Opus 4.8 − GPT-5.5 | 1.13 | [-5.80, 7.68] | 0.86 |
| GPT-5.5 − DeepSeek-V4-Pro | 13.33 | [6.93, 19.89] | < 0.001 |
| DeepSeek-V4-Pro − Qwen3.8-Max | 3.38 | [-3.63, 10.39] | 0.46 |
| Qwen3.8-Max − GLM-5.3-Flash | 20.04 | [13.73, 26.54] | < 0.001 |
| GLM-5.3-Flash − Qwen3.8-27B-FP8 | 3.37 | [0.92, 6.03] | 0.012 |

> System ranking is insensitive to the aggregation rule. Table 15 recomputes task scores with the G gate retained, using the arithmetic mean, equal-weight geometric mean, or minimum of applicable dimension scores. The ordering below the top pair is unchanged, and Kendall's $\tau$ with the original ranking is 0.87, 1.00, and 0.87, respectively.

系统排名对聚合规则不敏感。表 15 在保留 G 门槛的前提下，分别采用算术平均、等权几何平均和适用维度最小值重新计算任务得分。前两名以下的顺序完全不变，与原排名的 Kendall's $\tau$ 分别为 0.87、1.00 和 0.87。

**Table 15: Overall scores under the original and three alternative aggregation rules; candidates failing G receive zero.**  
**表 15：原始与三种替代聚合规则下的总分（未通过 G 门槛计零分）。**

| System（系统） | Original（原始） | Arithmetic（算术平均） | Equal-weight geometric（等权几何） | Minimum（最小值） |
|---|---:|---:|---:|---:|
| Claude Opus 4.8 | 42.86 | 50.34 | 44.00 | 25.38 |
| GPT-5.5 | 41.72 | 50.65 | 42.49 | 26.48 |
| DeepSeek-V4-Pro | 28.40 | 37.70 | 29.40 | 18.87 |
| Qwen3.8-Max | 25.01 | 33.01 | 25.61 | 16.06 |
| GLM-5.3-Flash | 4.98 | 7.37 | 5.38 | 3.20 |
| Qwen3.8-27B-FP8 | 1.60 | 3.29 | 1.67 | 0.74 |

**Table 16: Scores for the three runs, mean, task-level 95% confidence interval, and tasks with scores below Full MCP on the tool-ablation subset.**  
**表 16：工具消融子集上三次运行得分、均值、任务级 95% 置信区间及低于 Full MCP 的任务数。**

| Condition（工具条件） | Run 1 | Run 2 | Run 3 | Mean（均值） | 95% CI | Tasks below Full MCP（低于 Full MCP） |
|---|---:|---:|---:|---:|---:|---:|
| Full MCP | 82.19 | 76.04 | 77.16 | 78.46 | [76.13, 80.93] | — |
| No-Simulation MCP | 6.63 | 10.85 | 6.17 | 7.88 | [0.00, 20.06] | 10/10 |
| Batch-only | 16.81 | 20.67 | 17.22 | 18.23 | [0.00, 40.73] | 8/10 |

> Full MCP exceeds No-Simulation MCP by 70.58 points (95% CI [58.02, 78.63], Wilcoxon $p=0.002$) and Batch-only by 60.23 points ([37.13, 77.58], $p=0.010$). At the task level, they are lower on 10/10 and 8/10 tasks, respectively.

Full MCP 较 No-Simulation MCP 高出 70.58 分（95% CI [58.02, 78.63]，Wilcoxon $p=0.002$），较 Batch-only 高出 60.23 分（[37.13, 77.58]，$p=0.010$）；在任务层面分别有 10/10 和 8/10 的任务得分更低。

> In summary, the six agent systems fall into four tiers, with significant differences between adjacent tiers. In every run, the mean scores of both restricted conditions are below Full MCP. The conclusion remains consistent across the three runs and continues to hold under task-level bootstrap resampling.

综上，六个智能体系统清晰分为四个梯队，相邻梯队差异显著；且在每一次运行中，两种受限条件的均值均低于 Full MCP。结论在三次运行间保持一致，并在任务级自助重采样下依然成立。

### D.3 Cross-System Domain Results ｜ 跨系统分领域结果

> Table 17 reports end-to-end and post-G overall scores across ten domains for six systems, comparing overall performance and domain performance after qualification.

表 17 报告了六个系统在十个工程领域上的端到端与 Post-G 总分，对比整体表现及通过资格后的分领域表现。

**Table 17: End-to-end and post-G overall scores across ten domains for six systems. An em dash indicates no qualified candidate in any run; 0.00 denotes a defined zero score.**  
**表 17：六个系统在十个领域上的端到端与 Post-G 总分（“—”表示任一运行均无合格候选；0.00 表示有效零分）。**

**(a) End-to-end overall score（端到端总分）**

| Domain（领域） | Claude Opus 4.8 | GPT-5.5 | DeepSeek-V4-Pro | Qwen3.8-Max | GLM-5.3-Flash | Qwen3.8-27B-FP8 |
|---|---:|---:|---:|---:|---:|---:|
| Power electronics & control（电力电子与控制） | 25.99 | 30.51 | 21.63 | 1.79 | 5.72 | 0.00 |
| Mechanical（机械） | 32.85 | 34.25 | 23.74 | 35.91 | 0.00 | 0.00 |
| Robotics（机器人） | 55.49 | 49.79 | 47.75 | 36.83 | 0.00 | 0.00 |
| Thermal（热系统） | 49.44 | 59.48 | 36.13 | 36.52 | 3.52 | 0.00 |
| Fluid（流体） | 48.92 | 46.35 | 39.79 | 24.81 | 19.48 | 5.87 |
| Automotive（汽车） | 53.03 | 43.95 | 15.19 | 18.29 | 3.64 | 3.04 |
| Battery（电池） | 33.13 | 36.94 | 31.04 | 5.16 | 10.47 | 0.00 |
| Aerospace（航空航天） | 42.49 | 35.29 | 6.92 | 21.51 | 2.52 | 0.00 |
| Communication（通信） | 33.16 | 27.56 | 35.34 | 29.41 | 3.14 | 3.76 |
| Biomedical（生物医学） | 50.91 | 49.68 | 26.13 | 37.76 | 0.00 | 3.33 |

**(b) Post-G overall score（Post-G 总分）**

| Domain（领域） | Claude Opus 4.8 | GPT-5.5 | DeepSeek-V4-Pro | Qwen3.8-Max | GLM-5.3-Flash | Qwen3.8-27B-FP8 |
|---|---:|---:|---:|---:|---:|---:|
| Power electronics & control（电力电子与控制） | 58.49 | 54.93 | 64.64 | 16.10 | 77.24 | 0.00 |
| Mechanical（机械） | 47.46 | 59.24 | 46.18 | 49.38 | — | — |
| Robotics（机器人） | 64.05 | 55.33 | 54.92 | 50.58 | 0.00 | 0.00 |
| Thermal（热系统） | 62.90 | 69.99 | 56.78 | 57.76 | 26.24 | 0.00 |
| Fluid（流体） | 67.26 | 80.50 | 65.83 | 74.88 | 79.92 | 41.50 |
| Automotive（汽车） | 58.33 | 63.47 | 26.09 | 50.29 | 13.35 | 25.38 |
| Battery（电池） | 38.29 | 44.99 | 36.00 | 9.75 | 43.38 | — |
| Aerospace（航空航天） | 47.21 | 35.29 | 15.60 | 37.73 | 37.87 | — |
| Communication（通信） | 50.08 | 35.43 | 43.40 | 36.14 | 28.24 | 38.90 |
| Biomedical（生物医学） | 65.45 | 61.18 | 58.78 | 68.72 | 0.00 | 29.96 |

> End-to-end results show that the six systems have different domain-performance profiles. Post-G results further show substantial differences between systems across domains even after engineering qualification.

端到端结果表明六个系统具有不同的领域性能画像；Post-G 结果进一步表明，即便在通过工程资格后，各系统在不同领域间仍存在显著差异。

> Claude Opus 4.8's cross-domain capability patterns are analyzed in Section 4.4; the following paragraph supplements the results for the other agent systems. GPT-5.5 achieves relatively higher end-to-end scores in thermal, robotics, biomedical, and fluid domains, but lower scores in communication and in power electronics and control; after engineering qualification, its stronger domains are fluid and thermal. DeepSeek-V4-Pro is relatively stronger in robotics and fluid, but substantially constrained in aerospace and automotive; its qualified candidates remain comparatively strong in power electronics and control, fluid, and biomedical domains. Qwen3.8-Max's end-to-end scores are concentrated in mechanical, robotics, thermal, and biomedical domains, while power electronics and control and battery remain low; after qualification, fluid and biomedical are stronger, whereas power electronics and control and battery remain constrained. GLM-5.3-Flash and Qwen3.8-27B-FP8 obtain near-zero end-to-end scores in most domains, and several domains lack qualified candidates, indicating that these agent systems have not yet formed stable cross-domain engineering capability.

Claude Opus 4.8 的跨领域能力模式已在第 4.4 节分析，此处补充其余智能体系统的表现。GPT-5.5 在热系统、机器人、生物医学与流体领域端到端得分相对较高，但在通信和电力电子与控制领域偏低；通过工程资格后，其优势领域为流体与热系统。DeepSeek-V4-Pro 在机器人与流体领域相对较强，但在航空航天与汽车领域明显受限；其合格候选在电力电子与控制、流体和生物医学领域表现相对突出。Qwen3.8-Max 的端到端得分主要集中在机械、机器人、热系统与生物医学，而电力电子与控制和电池偏低；通过资格后流体与生物医学较强，但电力电子与控制和电池仍然受限。GLM-5.3-Flash 与 Qwen3.8-27B-FP8 在大多数领域端到端得分接近于零，且多个领域缺乏合格候选，表明这两类系统尚未形成稳定的跨领域工程能力。

**Table 18: Cross-domain engineering profiles for Claude Opus 4.8 with Claude Code. "Post-G" averages include only candidates that pass engineering qualification; an em dash marks domains with no dominant bottleneck type.**  
**表 18：Claude Opus 4.8 + Claude Code 的跨领域工程画像（“—”表示无单一主导瓶颈类型）。**

| Engineering domain（工程领域） | $N$ | Overall（总分） | G pass（G 通过率） | Post-G | Capability regime（能力瓶颈类型） |
|---|---:|---:|---:|---:|---|
| Power electronics & control（电力电子与控制） | 9 | 25.99 | 44.44% | 58.49 | Qualification dominated（资格主导） |
| Mechanical systems（机械系统） | 11 | 32.85 | 69.70% | 47.46 | Compound（复合瓶颈） |
| Robotics（机器人） | 10 | 55.49 | 86.67% | 64.05 | — |
| Thermal systems（热系统） | 11 | 49.44 | 78.79% | 62.90 | — |
| Fluid systems（流体系统） | 11 | 48.92 | 72.73% | 67.26 | Qualification dominated（资格主导） |
| Automotive systems（汽车系统） | 11 | 53.03 | 90.91% | 58.33 | — |
| Battery systems（电池系统） | 10 | 33.13 | 86.67% | 38.29 | Post-G performance（资格后性能瓶颈） |
| Aerospace systems（航空航天系统） | 10 | 42.49 | 90.00% | 47.21 | Post-G performance（资格后性能瓶颈） |
| Communication systems（通信系统） | 9 | 33.16 | 66.67% | 50.08 | Compound（复合瓶颈） |
| Biomedical systems（生物医学系统） | 9 | 50.91 | 77.78% | 65.45 | — |

![Figure 5](figures/fig_appendix_experimental_summary.png)

> **Figure 5: Summary of the experimental results.** (a) Overall performance, (b) structural relation, (c) tool access, and (d) prerequisite-gate outcomes.

**图 5：实验结果总览。**（a）整体性能，（b）结构关系，（c）工具访问，（d）前置门槛结果。

---

## Appendix E: Structural Relations and Representative Cases ｜ 结构关系与代表性案例

### E.1 Six-Dimensional Performance ｜ 六维性能

**Table 19: Six-dimensional scores of the four representative candidates. All four candidates pass the G gate; an em dash indicates a non-applicable dimension.**  
**表 19：四个代表性候选的六维得分（全部通过 G 门槛；“—”表示不适用维度）。**

| Case（案例） | A | Q | M | C | R | D |
|---|---:|---:|---:|---:|---:|---:|
| Wheel-loader coordination (`XMECH-11`)（轮式装载机协同） | 95.55 | 99.89 | 100.00 | 50.00 | 91.40 | 100.00 |
| Electric-aircraft mission and powertrain (`XAERO-07`)（电动飞机任务与动力链） | 100.00 | 33.33 | 75.00 | 100.00 | 66.67 | 100.00 |
| Serial robotic arm (`XMECH-10`)（串联机械臂） | 0.00 | 0.00 | 0.00 | — | 0.00 | 0.00 |
| Radar system (`XCOMM-01`)（雷达系统） | 0.00 | 55.18 | 25.00 | — | 0.00 | 63.69 |

### E.2 Structural Features and Engineering Outcomes ｜ 结构特征与工程结果

> Structural relations are assigned qualitatively from block choices and abstraction level, system topology, subsystem decomposition, and signal and feedback routing. The three mutually exclusive relations are defined below.

结构关系根据模块选择与抽象层级、系统拓扑、子系统分解以及信号与反馈走线定性判定。三类互斥关系定义如下：

**Table 20: Three-level structural relation criteria.**  
**表 20：三级结构关系判定标准。**

| Relation（结构关系） | English Decision Rule（英文判定规则） | 中文对照 |
|---|---|---|
| **Reference-Aligned (RA)**（参考对齐） | The candidate preserves a recognizable correspondence in major block choices and abstraction level, system topology, subsystem decomposition, and signal/feedback routing. Differences are limited mainly to local substitutions, parameterization, auxiliary blocks, or bounded reorganization. | 候选在主要模块选择与抽象层级、系统拓扑、子系统分解及信号/反馈走线上与参考保持可识别的对应关系；差异主要局限于局部替换、参数化、辅助模块或有限重组。 |
| **Partially Similar (PS)**（部分相似） | The candidate retains some central components or engineering paths, but materially changes the overall architecture, abstraction level, subsystem organization, or signal/feedback routing. Similarity is local rather than system-wide. | 候选保留了部分核心组件或工程路径，但在整体架构、抽象层级、子系统组织或信号/反馈走线上做了实质改变；相似性是局部的而非系统级的。 |
| **Structurally Distinct (SD)**（结构不同） | The candidate differs substantially in system-level formulation, abstraction level, topology, subsystem organization, or signal/feedback routing. Shared elements are mainly task-mandated interfaces, generic domain components, or the engineering objective. | 候选在系统级建模表述、抽象层级、拓扑、子系统组织或信号/反馈走线上存在显著差异；共同元素主要限于任务强制接口、通用领域组件或工程目标。 |

> *Note:* Human domain experts classify candidate results from Opus 4.8 Run 1 according to the qualitative criteria above. Layout coordinates, colors, labels, parameter values, solver settings, and block-count differences alone do not determine a label; the relation is not part of the SimuVerity score.

*注：* 人类领域专家依据上述定性标准对 Opus 4.8 第 1 次运行的候选结果分类。仅凭布局坐标、颜色、标签、参数值、求解器设置或模块数量差异不足以决定标签；该结构关系不计入 SimuVerity 得分。

> The following table gives representative valid-diversity and deceptive-similarity cases from the structural-similarity analysis in Section 4.3.

下表给出第 4.3 节结构相似性分析中“合理结构多样性”与“欺骗性结构相似性”的代表性案例。

**Table 21: Representative cases illustrating valid structural diversity and deceptive structural similarity.**  
**表 21：体现“合理结构多样性”与“欺骗性结构相似性”的代表性案例。**

| Phenomenon（现象） | Task（任务） | Relation（关系） | G | Score（得分） | Engineering evidence（工程证据） |
|---|---|---|---:|---:|---|
| Valid diversity（合理多样性） | `XMECH-11` | Structurally Distinct | Pass | 85.10 | Reference: detailed physical loader, engine, transmission, and surface subsystems; candidate: a lumped MATLAB-function plant, a different system-level structural implementation.（参考模型包含精细物理装载机、发动机、传动与地面子系统；候选采用集总 MATLAB Function 物理对象，属于不同的系统级结构实现） |
| Valid diversity（合理多样性） | `XAERO-07` | Structurally Distinct | Pass | 80.07 | Reference: physical Simscape aircraft distribution network; candidate: signal-level lumped equations, with different component families, topology, and routing.（参考模型采用物理 Simscape 飞机配电网络；候选采用信号级集总方程，组件族、拓扑与走线均不同） |
| Deceptive similarity（欺骗性相似） | `XMECH-10` | Reference-Aligned | Pass | 0.00 | A recognizable serial youBot arm topology extends from the base pivot to the two-finger gripper, but defects in its hierarchy, actuation, and routing cause severely inadequate performance; all performance dimensions are zero.（从底座枢轴到双指夹爪具有可识别的串联 youBot 机械臂拓扑，但层级、作动与走线缺陷导致性能严重不足，所有性能维度均为零） |
| Deceptive similarity（欺骗性相似） | `XCOMM-01` | Reference-Aligned | Pass | 0.00 | The organization and output paths resemble a single-core radar, but target-range and velocity estimation are defective. Objective accuracy and operating-domain robustness are zero.（组织结构与输出路径酷似单核雷达，但目标距离与速度估计存在缺陷，目标精度与工况域鲁棒性均为零） |

---

## Appendix F: Additional Visual Layout Interventions ｜ 补充视觉布局干预实验

> This appendix provides the seven layout-only comparisons not shown in Figure 4. Within each pair, the block set, parameters, ports, connection topology, hierarchy, simulation configuration, and solver are held fixed; only top-level block and subsystem positions and the routing of existing lines are changed.

本附录提供图 4 未展示的其余 7 组“仅调整布局”对比案例。在每组对比中，模块集合、参数、端口、连接拓扑、层级、仿真配置与求解器均保持不变；仅调整顶层模块/子系统位置以及现有连线的走线路径。

### F.1 Supplementary Metric Conventions ｜ 补充指标约定

> - **Block overlap:** We count positive-area overlaps among top-level blocks, count each block once, and exclude boundary contact alone.
> - **Routing detour:** We count only traceable directed signal paths, excluding paths with zero endpoint distance and undirected physical connections.
> - **Line crossings:** We count only internal crossings between different line networks outside blocks, excluding shared endpoints, branches within the same network, and collinear overlap.

- **模块重叠率（Block overlap）：** 统计顶层模块之间具有正面积重叠的模块比例，每个模块仅计数一次，排除仅边界接触的情形。
- **走线绕行比（Routing detour）：** 仅统计可追踪的有向信号路径，排除端点距离为零的路径及无向物理连线。
- **连线交叉密度（Line crossings）：** 仅统计模块外部不同连线网络之间的内部交叉，排除共享端点、同一网络内的分支以及共线重叠。

### F.2 Layout-Only Intervention Results ｜ 仅布局干预结果

> For each severely disordered model, experts produced a reorganized version by modifying only top-level block positions, subsystem positions, and existing line routes. Blocks, parameters, ports, connectivity, hierarchy, simulation settings, and solver configuration were kept unchanged.

对于每个严重混乱的模型，专家仅修改顶层模块位置、子系统位置与现有连线走线，制作了重组版本，保持模块、参数、端口、连通性、层级、仿真设置与求解器配置完全不变。

**Table 22: Layout-only optimization of eight high-performing but severely disordered Simulink models. Lower values are better for all three layout indicators.**  
**表 22：八个高性能但严重混乱 Simulink 模型的仅布局优化结果（三项布局指标均越低越好）。**

| Candidate model（候选模型） | Domain（领域） | Score（得分） | Overlap（重叠率） | Detour（绕行比） | Crossings / 100 segments（每百段交叉数） |
|---|---|---:|---:|---:|---:|
| QPSK Communication Link（QPSK 通信链路） | Communication | 83.33 | 0.950 → 0.000 | 1.283 → 1.009 | 71.0 → 19.6 |
| Two-Body Point-Absorber Wave-Energy Converter（两体点吸收式波浪能转换器） | Fluid | 84.22 | 0.966 → 0.000 | 5.998 → 1.060 | 295.6 → 70.8 |
| Closed-Loop CPU Cooling System（闭环 CPU 散热系统） | Thermal | 81.02 | 0.907 → 0.000 | 1.493 → 1.078 | 204.8 → 30.6 |
| Grid-Connected Two-Level Inverter（两电平并网逆变器） | Power electronics & control | 74.81 | 0.240 → 0.000 | 1.085 → 1.080 | 55.9 → 43.2 |
| Dual-Patient Ventilation System（双患者通气系统） | Biomedical | 73.46 | 0.952 → 0.000 | 1.388 → 1.013 | 120.1 → 36.7 |
| Power-Split Hybrid-Electric Vehicle（功率分流混动车） | Automotive | 72.48 | 0.918 → 0.000 | 1.040 → 1.011 | 309.9 → 70.1 |
| Robotic Ball-Balancing System（机器人球平衡系统） | Robotics | 70.89 | 0.324 → 0.000 | 1.000 → 1.035 | 82.4 → 23.2 |
| Three-Level NPC Inverter（三电平 NPC 逆变器） | Power electronics & control | 70.40 | 0.971 → 0.000 | 4.226 → 1.100 | 142.3 → 41.9 |

### F.3 Seven Supplementary Figures ｜ 七张补充对比图

- **Figure 6: QPSK Communication Link（QPSK 通信链路）** — ![QPSK Communication Link](figures/fig_visual_layout_appendix_f90_xcomm_06.png)
- **Figure 7: Two-Body Point-Absorber Wave-Energy Converter（两体点吸收式波浪能转换器）** — ![Two-Body Point-Absorber Wave-Energy Converter](figures/fig_visual_layout_appendix_ext_xfluid_wecsim_rm3.png)
- **Figure 8: Closed-Loop CPU Cooling System（闭环 CPU 散热系统）** — ![Closed-Loop CPU Cooling System](figures/fig_visual_layout_appendix_f90_xtherm_07.png)
- **Figure 9: Dual-Patient Ventilation System（双患者通气系统）** — ![Dual-Patient Ventilation System](figures/fig_visual_layout_appendix_f90_xmed_03.png)
- **Figure 10: Grid-Connected Two-Level Inverter（两电平并网逆变器）** — ![Grid-Connected Two-Level Inverter](figures/fig_visual_layout_appendix_d007.png)
- **Figure 11: Power-Split Hybrid-Electric Vehicle（功率分流混动车）** — ![Power-Split Hybrid-Electric Vehicle](figures/fig_visual_layout_appendix_f90_xauto_06.png)
- **Figure 12: Three-Level NPC Inverter（三电平 NPC 逆变器）** — ![Three-Level NPC Inverter](figures/fig_visual_layout_appendix_xelec27.png)

---

## Appendix G: Tool-Ablation Details ｜ 工具消融实验细节

### G.1 Fixed Tasks and Tool Conditions ｜ 固定任务与工具条件

> **Full MCP:** Reuses the three-run mean results of these ten tasks for Opus 4.8 from the main experiment.

**Full MCP（完整 MCP）：** 复用主实验中 Opus 4.8 在这十个任务上的三次运行均值结果。

> **No-Simulation MCP:** Retains MATLAB MCP capabilities for model creation, reading, editing, querying, structural checks, updating, and compilation, but disables agent-side simulation self-checks during generation: the MCP server rejects simulation calls, including `sim` invocations issued through the code-execution tool.

**No-Simulation MCP（无仿真 MCP）：** 保留 MATLAB MCP 的模型创建、读取、编辑、查询、结构检查、更新与编译能力，但在生成阶段禁用智能体侧的仿真自检：MCP 服务器会拒绝所有仿真调用，包括通过代码执行工具发起的 `sim` 调用。

> **Batch-only:** Removes access to all MATLAB MCP tools, retains standard file and shell tools, and permits stateless MATLAB batch scripts through shell calls.

**Batch-only（仅批处理）：** 移除所有 MATLAB MCP 工具访问，保留标准文件与 Shell 工具，允许通过 Shell 调用无状态的 MATLAB 批处理脚本。

**Table 23: Task-level engineering scores under three tool conditions across ten cross-domain tasks. Each entry is the arithmetic mean over three runs.**  
**表 23：十个跨领域任务在三种工具条件下的任务级工程得分（三次运行算术平均）。**

| Task（任务） | Domain（领域） | Full MCP | No-Simulation MCP | Batch-only |
|---|---|---:|---:|---:|
| `XELEC-07` | Power electronics & control | 74.55 | 0.00 | 0.00 |
| `XAERO-07` | Aerospace systems | 75.35 | 0.00 | 0.00 |
| `XAUTO-07` | Automotive systems | 85.13 | 0.00 | 21.49 |
| `XBATT-05` | Battery systems | 73.33 | 0.00 | 75.01 |
| `XCOMM-06` | Communication systems | 79.91 | 60.87 | 0.00 |
| `XFLUID-08` | Fluid systems | 79.78 | 0.00 | 85.81 |
| `XMECH-06` | Mechanical systems | 79.75 | 0.00 | 0.00 |
| `XMED-10` | Biomedical systems | 78.97 | 0.00 | 0.00 |
| `XROBO-02` | Robotics | 83.70 | 17.97 | 0.00 |
| `XTHERM-06` | Thermal systems | 74.14 | 0.00 | 0.00 |

### G.2 Supplementary Six-Dimension Performance ｜ 补充六维性能

**Table 24: End-to-end six-dimensional tool-ablation results for Claude Opus 4.8 with Claude Code on ten cross-domain tasks.**  
**表 24：Claude Opus 4.8 + Claude Code 在十个跨领域任务上的端到端六维工具消融结果。**

| Tool condition（工具条件） | A | Q | M | C | R | D |
|---|---:|---:|---:|---:|---:|---:|
| Full MCP | 78.09 | 86.82 | 81.35 | 97.08 | 84.50 | 75.58 |
| No-Simulation MCP | 6.56 | 9.71 | 14.07 | 0.00 | 8.38 | 5.86 |
| Batch-only | 21.70 | 32.89 | 38.53 | 18.76 | 26.08 | 21.12 |

---

## References ｜ 参考文献（保留原文）

1. Abdalla, A., Thie, V., Schaub, J., Eisenbarth, M., Lee, S.-Y., & Andert, J. (2026). Multi-agent software development for automotive model-based graphical programming. *IEEE Access*, 14, 115016–115028. https://doi.org/10.1109/ACCESS.2026.3711515
2. Anthropic (2026a). Claude Code: Overview (Version 2.1.238). https://code.claude.com/docs/en/overview
3. Anthropic (2026b). Introducing Claude Opus 4.8. https://www.anthropic.com/news/claude-opus-4-8
4. Chen, M., Tworek, J., Jun, H., Yuan, Q., et al. (2021). Evaluating large language models trained on code. https://arxiv.org/abs/2107.03374
5. Chen, Z., Chen, S., Ning, Y., et al. (2025). ScienceAgentBench: Toward rigorous assessment of language agents for data-driven scientific discovery. *ICLR 2025*, 96934–96990.
6. Cui, F., Hou, H., Luo, Z., Yin, C., & Liang, Y. (2026). HWE-Bench: Benchmarking LLM agents on real-world hardware bug repair tasks. https://arxiv.org/abs/2604.14709
7. DeepSeek (2026). DeepSeek-V4-Pro GA release. https://api-docs.deepseek.com/news/news260813/
8. Dong, X., Li, Z., & Wu, X.-M. (2026). MUSE: Benchmarking manufacturable, functional, and assemblable text-to-CAD generation. https://arxiv.org/abs/2605.28579
9. Guo, X., Keivan, D., Syed, U., Qin, L., Zhang, H., Dullerud, G., Seiler, P., & Hu, B. (2024). ControlAgent: Automating control system design via novel integration of LLM agents and domain expertise. https://arxiv.org/abs/2410.19811
10. Guo, X., Li, Y., Kong, X., et al. (2025). Toward engineering AGI: Benchmarking the engineering design capabilities of LLMs. *NeurIPS*, 38. https://doi.org/10.52202/085713-2372
11. Kapoor, S., Stroebl, B., Siegel, Z. S., Nadgir, N., & Narayanan, A. (2024). AI Agents That Matter. https://arxiv.org/abs/2407.01502
12. Kevian, D., Syed, U., Guo, X., Havens, A., Dullerud, G., Seiler, P., Qin, L., & Hu, B. (2024). Capabilities of large language models in control engineering: A benchmark study on GPT-4, Claude 3 Opus, and Gemini 1.0 Ultra. https://arxiv.org/abs/2404.03647
13. Liang, Y., & Zhao, X. (2026). SimuAgent: An LLM-based Simulink modeling assistant enhanced with reinforcement learning. https://arxiv.org/abs/2601.05187
14. Liu, M., Pinckney, N., Khailany, B., & Ren, H. (2023). VerilogEval: Evaluating large language models for Verilog code generation. *ICCAD 2023*. https://arxiv.org/abs/2309.07544
15. Lu, Y., Liu, S., Zhang, Q., & Xie, Z. (2024). RTLLM: An open-source benchmark for design RTL generation with large language models. *ASP-DAC 2024*, 722–727.
16. MathWorks (2026a). MATLAB MCP Server (v0.11.0). https://github.com/matlab/matlab-mcp-server/releases/tag/v0.11.0
17. MathWorks (2026b). Simulink: Simulation and Model-Based Design. https://www.mathworks.com/products/simulink.html
18. MathWorks (2026c). Simulink Agentic Toolkit. https://github.com/matlab/simulink-agentic-toolkit
19. Miller, E. (2024). Adding error bars to evals: A statistical approach to language model evaluations. https://arxiv.org/abs/2411.00640
20. OpenAI (2026a). Codex (Version 0.149.0). https://github.com/openai/codex
21. OpenAI (2026b). Introducing GPT-5.5. https://openai.com/index/introducing-gpt-5-5/
22. Qin, S., Gu, Y., Jiang, Y., et al. (2026). StructureClaw: Traceable LLM agents and an executable benchmark for structural engineering workflows. https://arxiv.org/abs/2607.14896
23. Qwen Team (2026a). Qwen3.8-27B-FP8. https://huggingface.co/Qwen/Qwen3.8-27B-FP8
24. Qwen Team (2026b). Qwen3.8-Max: A new bar for coding and cowork. https://qwen.ai/blog?id=qwen3.8
25. Ren, X., Zang, Q., & Guo, Z. (2025). SimuGen: Multi-modal agentic framework for constructing block diagram-based simulation models. https://arxiv.org/abs/2506.15695
26. Shrestha, S. L., & Csallner, C. (2021). SLGPT: Using transfer learning to directly generate Simulink model files and find bugs in the Simulink toolchain. *EASE 2021*, 260–265.
27. Shrestha, S. L., Chowdhury, S. A., & Csallner, C. (2022). SLNET: A redistributable corpus of 3rd-party Simulink models. *MSR 2022*, 237–241.
28. Singh, H., Dubey, A., & Herrera, J. A. A. (2026). CADEngBench: It looks like CAD, but does it work? Evaluating parametric design, assembly reasoning, and physics simulation. https://arxiv.org/abs/2608.09296
29. Xiang, J., Ye, T., Liu, P., Zhang, Y., & Wang, W. (2025). ModiGen: A large language model-based workflow for multi-task Modelica code generation. https://arxiv.org/abs/2503.18460
30. Yang, J., Jimenez, C. E., Wettig, A., Lieret, K., Yao, S., Narasimhan, K., & Press, O. (2024). SWE-agent: Agent-computer interfaces enable automated software engineering. *NeurIPS 2024*. https://arxiv.org/abs/2405.15793
31. Z.ai (2026). GLM-5.3-Flash: Frontier intelligence, flash cost. https://z.ai/blog/glm-5.3-flash
32. Zhu, Y., Jin, T., Pruksachatkun, Y., et al. (2025). Establishing best practices for building rigorous agentic benchmarks. *NeurIPS 2025 Datasets and Benchmarks Track*. https://arxiv.org/abs/2507.02825
