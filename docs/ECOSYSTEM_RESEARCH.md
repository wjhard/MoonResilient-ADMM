# MoonBit 生态查重记录

2026-12-15（UTC+8）。决定将暂名 MoonResilient 调整为 **MoonResilient-ADMM**，模块名为 `wjhard/moonresilient-admm`。[原名检索](https://mooncakes.io/search?q=MoonResilient)唯一命中 [MoonResilience](https://github.com/liying-han/MoonResilience)，容易让开发者误以为是同一套服务容错工具。[新名检索](https://mooncakes.io/search?q=MoonResilient-ADMM)在网页及 CLI 均返回零项。GitHub 仓库搜索两个名称均为零条，两个 wjhard 候选 URL 均返回 HTTP 404。查重不保留名称，也不能判断私有仓库、未索引代码或商标权利。

## 如何比较

比较对象是节点独立持有成本和容量、仅通过相邻边交换价格的资源分配问题。每条边持有一致性量和对偶量。失联会改变可参与协调的边，节点要在新连通分量内求解，并报告本地不足。关注现有项目中哪些模块已经做过，能否直接提供同样的求解接口。

下表左列链接指向本次读取的 Mooncakes 实际版本源码包（ZIP），另附仓库。对照 README、公开声明和所列实现文件，未执行第三方代码。只抽查涉及相关机制的路径，不对其它功能作完整性判断。

| 模块与来源 | 接口和实现证据 | 重复风险及边界 |
|---|---|---|
| [liying-han/moonresilience 0.2.0](https://download.mooncakes.io/user/liying-han/moonresilience/0.2.0.zip) · [仓库](https://github.com/liying-han/MoonResilience) | `circuit_breaker.mbt` 中 `breaker_before_call` 在 HalfOpen 预留探测，失败后打开熔断器 | 名称风险高，功能风险低。服务调用恢复不涉及边价格或资源平衡 |
| [Quietcatalpa/osqp 0.1.1](https://download.mooncakes.io/user/Quietcatalpa/osqp/0.1.1.zip) · [仓库](https://github.com/Quietcatalpa/osqp.mbt) | `solver.mbt` 的 `Solver::solve` 处理缩放后的全局稀疏 QP，检查 Ax−z 与 KKT 残差 | 数学交集大，可表达本项目理想条件下的集中模型。缺少本地消息触发、失联分区语义 |
| [niceworkkiimm-ai/moon_osqp 0.1.0](https://download.mooncakes.io/user/niceworkkiimm-ai/moon_osqp/0.1.0.zip) · [仓库](https://github.com/niceworkkiimm-ai/moon_osqp) | `solver.mbt` 中 `Workspace::setup` 按缩放矩阵构建 QDLDL 系统，`Workspace::solve` 使用预分配变量 | 同为 ADMM，矩阵建模与可复用工作空间适合集中求解。无须把整套 QP 矩阵送给本项目节点 |
| [oyjh0381/moonlab 0.1.0](https://download.mooncakes.io/user/oyjh0381/moonlab/0.1.0.zip) · [仓库](https://github.com/oyjh0381/MoonLab) | `sim/kernel.mbt` 的 `DecisionStream::replay` 及双向分区判定，支持调度决策回放 | 故障仿真有交集，可用作独立协议测试框架，用户仍须提供资源优化规则 |
| [PingGuoMiaoMiao/chaossim 0.3.0](https://download.mooncakes.io/user/PingGuoMiaoMiao/chaossim/0.3.0.zip) · [仓库](https://github.com/PingGuoMiaoMiao/chaossim) | `sim/faults.mbt` 的 `loss` 和 `partition` 描述按步骤生效的发送、接收和分区条件 | 可复用故障计划思想，未见价格残差或容量约束 |
| [wcx789ll/moonsim 0.1.2](https://download.mooncakes.io/user/wcx789ll/moonsim/0.1.2.zip) · [仓库](https://github.com/wcx789ll/moonsim) | `Simulation::step` 和 `network/link.mbt` 的 `NetworkLink::new` 管理延迟、丢包与分区，另有排队资源 | 网络模型和资源概念均相近，队列抢占与连续二次分配的约束不同 |
| [Ljh684/moonnet-lab 0.1.0](https://download.mooncakes.io/user/Ljh684/moonnet-lab/0.1.0.zip) · [仓库](https://github.com/Ljh684/moonnet-lab) | `src/net/link.mbt` 的 `LinkSpec::with_loss`，序列化后丢包仍占用链路。另有 TCP Reno 和 CUBIC | 网络指标相近，该包适合数据包实验。这里仿真单位为价格消息，不模拟 TCP 拥塞窗口 |
| [lxyhgvb/moonbit-radioframe 0.2.0](https://download.mooncakes.io/user/lxyhgvb/moonbit-radioframe/0.2.0.zip) · [仓库](https://github.com/lxyhgvb/moonbit-radioframe) | `src/channel/simulator.mbt` 的 `ChannelSimulator::transmit_bytes` 使用 ppm 阈值并判断碰撞 | 链路损伤相近，包侧重点为无线帧与协议。这里用两状态链路驱动求解 |
| [zyyaa125/edgeweaver 0.1.0](https://download.mooncakes.io/user/zyyaa125/edgeweaver/0.1.0.zip) · [仓库](https://github.com/zyyaa125/EdgeWeaver) | `policy.mbt` 的 `AutonomyRule::new` 验证离线时长，`AutonomyContext::new` 接收生命周期及健康状态 | 弱网自治场景相近。其策略预算、设备命令和离线回放无法直接求解跨节点连续资源分配 |
| [Duckweed/moon-power-flow 0.5.0](https://download.mooncakes.io/user/Duckweed/moon-power-flow/0.5.0.zip) · [仓库](https://github.com/Duckweed-yhb/moon-power-flow) | `dist/sweep.mbt` 的 `sweep` 和 `sweep_zip` 前推回代，返回相电压及支路电流 | 电网应用相近，物理潮流约束未纳入本项目。分配平衡不能证明电网可行 |
| [404-32/griddiagnose 0.15.0](https://download.mooncakes.io/user/404-32/griddiagnose/0.15.0.zip) · [仓库](https://github.com/404-32/byc002) | `analysis/diagnostic.mbt` 的 `run_diagnostic` 及诊断控制接口处理配电网证据 | 故障主题相近，诊断对象是配电网，区别于优化器的通信边故障 |

GitHub 还返回两个未在上述 ADMM 或 power flow 前列看到的结果。按检索日 HEAD 读取，后续默认分支可能变化。

- [NingMeiWang/moonqp](https://github.com/NingMeiWang/moonqp) 的 `pkg.generated.mbti` 提供 `solve_lti_mpc` 等，`admm.mbt` 基于规范化 QP 对象求解，属于集中二次规划的相邻工作。
- [Zcxssxx/gridflow](https://github.com/Zcxssxx/gridflow) 的 `solve_power_flow` 接受 Network，`solver.mbt` 处理稠密线性求解及功率失配，README 描述平衡交流牛顿潮流。它可用于物理校核，与资源协调器分工不同。

现有求解器可以用于对照，网络框架可承载故障实验。仅给集中求解器加网络延时，无法检验每个节点只使用本地参数和许可邻居消息的约束。独立建库的理由是需要共同管理边变量、过期帧、触发策略、分区缺口与恢复。所查版本中未发现整组机制相同的实现。该判断限于公开样本，不声称算法首创或保证选题通过。

## 可复查查询

- [Mooncakes 网页](https://mooncakes.io/)检索 ADMM、MoonResilient、MoonResilient-ADMM、distributed simulation、power flow、weak communication，首页分别返回 2、1、0、18、20、1 项（网页上限 20）。官网的 [MoonBit 组织](https://github.com/moonbitlang)另行访问。
- [GitHub 仓库搜索](https://github.com/search?q=ADMM+language%3AMoonBit&type=repositories)使用公共 API。加 `language:MoonBit` 后，ADMM 命中 3，`"power flow"` 和 `"network simulator"` 各 1，`"distributed optimization"`、`"distributed simulation"`、`microgrid`、`"Gilbert-Elliott"` 各 0。仓库搜索不覆盖全部文件内容。
- [MoonBit 官方论坛](https://discuss.moonbitlang.com/search?q=ADMM) 的公开 `search.json?q=` 接口依次查询 MoonResilient-ADMM、MoonResilient、ADMM、distributed optimization、分布式优化、Gilbert-Elliott、moonlab、moonsim、power flow、虚拟电厂，均返回 HTTP 200 且 topics 为空。无法据此排除未索引帖子。
- CLI 为 `moon 0.1.20261207 (454d7df)`，逐项执行 `moon search "<关键词>" --limit 50 --json`。下列 46 个查询均返回 success，数量为结果数组长度，达到 50 时可能截断。仅列排序前三供复核，近似和分词匹配会产生无关项。新名称另用默认上限查询。

| 关键词 | 返回条数 | 前三项 |
|---|---:|---|
| ET-ADMM | 0 | — |
| decentralized optimization | 0 | — |
| ADMM | 2 | Quietcatalpa/osqp、niceworkkiimm-ai/moon_osqp |
| distributed optimization | 6 | zc222er/thinfilm_tmm、wyhjjkk/photonics、bobzhang/loop_invariants_graph |
| consensus optimization | 3 | ziju-max/genetic_code、Juwan-Hwang/moon-certified、JIA2JIA2/moonbitRealTimeDB |
| distributed solver | 9 | bobzhang/loop_invariants_graph、Juwan-Hwang/moon-certified、Mitsuha11zz/chronolens |
| event-triggered control | 14 | Milky2018/selene、bobzhang/games、KKKIIO/selene |
| convex optimization | 11 | Quietcatalpa/osqp、walkzzz/moon-geometry、bobzhang/loop_invariants_dp |
| fault-tolerant control | 1 | conglinyizhi/better-edit-tools-mcp |
| adaptive coordination | 2 | ks250206/moonMatlib、Juwan-Hwang/moon-certified |
| weak communication | 1 | zyyaa125/edgeweaver |
| resilient control | 16 | Bobojy00/moonbit_factory_graph、PingGuoMiaoMiao/MoonRoute、oyjh0381/http-cache |
| network impairment | 1 | lxyhgvb/moonbit-radioframe |
| networked control | 50 | Ljh684/moonnet-lab、yiii0012/mooniperf、eisem/moonnetlink |
| resource allocation | 26 | cauchyQ/moonbit-slotplan、Lyl66655/tidemark、mjfmjf879/moonbit_constraint |
| dynamic topology | 15 | mizchi/mars、bobzhang/games、walkzzz/moon-geometry |
| Gilbert-Elliott | 0 | — |
| microgrid | 1 | 404-32/griddiagnose |
| economic dispatch | 3 | bobzhang/games、vectie/mooncast、xunyoyo/moonquant |
| MoonResilient | 1 | liying-han/moonresilience |
| virtual power plant | 6 | xunyoyo/moonquant、bobzhang/games、Juwan-Hwang/moon-certified |
| distributed simulation | 18 | oyjh0381/moonlab、cauchyQ/moonbit-causalkit、PingGuoMiaoMiao/chaossim |
| power flow | 27 | Duckweed/moon-power-flow、moonbitstack/moonpool、Luna-Flow/floating-tools |
| power system | 36 | 404-32/griddiagnose、SupremeHuaji/MoonElec、dgmlbtttt/iec104 |
| fault injection | 26 | PingGuoMiaoMiao/chaossim、oyjh0381/moonlab、zkc-long/faultcanvas |
| consensus | 17 | moonbitstack/moonraft、SongYZZZ/moon-ssz、Lfan-ke/raft-moonbit |
| packet loss | 26 | moonbitstack/moonquic、Ljh684/moonnet-lab、cauchyQ/moon-raptorq |
| QP solver | 5 | Quietcatalpa/osqp、niceworkkiimm-ai/moon_osqp、walkzzz/moon-geometry |
| distributed systems | 23 | cauchyQ/moonbit-causalkit、oyjh0381/moonlab、moonbitstack/moonraft |
| decentralised optimisation | 0 | — |
| network simulator | 43 | Ljh684/moonnet-lab、riantr/snn_mbt、lxran0813/epanet |
| link failure | 50 | Juwan-Hwang/moon-certified、mokomoking2501/isoproject、bobzhang/loop_invariants_string |
| VPP | 1 | xunyoyo/moonquant |
| micro grid | 8 | gmlewis/step、moonbit-community/uml、Milky2018/moon_elk |
| load balancing | 11 | moonbitstack/moonzero、moonbitstack/moonpool、moonbitstack/moonrpc |
| network simulation | 34 | Ljh684/moonnet-lab、riantr/snn_mbt、lxran0813/epanet |
| event triggered | 33 | chensuiyi/logfly、moonbit-community/proton_ext、vicTop-cw/mcp-watcher |
| bandwidth allocation | 5 | Juwan-Hwang/moon-certified、mizchi/simd、niceworkkiimm-ai/moon_osqp |
| multi-agent | 50 | bobzhang/codex_workflow、Yu-zh/codex_worfkow、moonbitstack/moona2a |
| channel model | 50 | kent131452777/stationresp、moonbitstack/moonmcp、marianoguerra/mcp-slack |
| 分布式仿真 | 4 | wcx789ll/moonsim、mokomoking2501/MoonECAT、zhzh12345678/moon_tracekit |
| OPF | 4 | 668xin/moon_epub、ZSeanYves/doc_parser、hnlyxiaobing/moonbitmark |
| 分布式优化 | 3 | moonbitstack/moonggml、walkzzz/moon-geometry、xunyoyo/moonquant |
| resilience | 27 | moonbitstack/moonward、liying-han/moonresilience、unmbt/ciallo-resilience |
| 虚拟电厂 | 0 | — |
| 电力系统 | 2 | dgmlbtttt/iec104、hwlxmm/dsp |
