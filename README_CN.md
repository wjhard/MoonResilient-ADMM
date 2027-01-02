# MoonResilient-ADMM

面向弱通信环境的分布式优化与自适应协同控制引擎 · 0.7.0 · [English](README.md)

当通信网络分裂时，全局供需差可能恰好为零，但一个集群缺资源，另一个集群有剩余。MoonResilient-ADMM 按连通分量统计缺口，记录各集群在失联期间的分配结果和恢复后的求解过程。

![工业物联网自治场景](docs/screens/iiot.png)

## 0.7.0 动态调度与固定位置通信实验

查看[三批双机 Wi-Fi 实测与历史数据](results/recordings/README.md)。共 37,400 轮双机 UDP 记录通过核验。最新一批的[六组配对](results/recordings/wifi-pilot/pairs.csv)中，计时策略相同时，二进制报价比文本报价节省 70.57% 的双向应用载荷。运行 `node scripts/verify-recordings.mjs` 可离线复核。

执行 `moon run examples/dynamic_irrigation --target js`，查看三台水泵在需求增加、单泵限流、恢复原工况时的流量分配。新增的 `Engine::redispatch` 先校验整组输入，更新时清除旧报价，保留网络拓扑、时钟和累计计数。

执行 `node scripts/pilot-test.mjs`，用两个本机进程运行 32 场 UDP 实验。程序对照文本和二进制报价，测试收敛前漏答、计时策略、动态停发、逻辑节点退出与重入，最后连续运行 10,000 轮。[固定位置实验说明](docs/PILOT.md)列出了双机操作、复核命令与指标口径。本机回环与真实无线记录分别核验。

## 双机无线 UDP 对照

用 [20 场配对实验](docs/SERIES.md) 核对短确认编码能节省多少载荷。两种编码每场都交换 600 轮，核验工具逐轮与原版标准 ADMM 比较。自然网络、应用延迟和漏答分别统计。复现原来的单场实验请使用 [0.6.0 双机工具](docs/UDP.md)。

## 0.6.0 千节点末跳绕行

在 64 组未用于选择绕行阈值的千节点仿真中，突发丢包伴随 0–4 步延迟。运行 600 步后，连续通过末 30 步的样本从 35 组增至 56 组，连续通过末 100 步的从 6 组增至 41 组。两种策略都使用 3,000 条边，每步最多转发 1,000 次。绕行使平均总发送次数增加 0.33%。

“规模对照”新增第七个方案“末跳绕行”。独立丢包下，前一次丢包不能预测下一次，程序保留级联转发。查看[失败样本与适用条件](docs/RESULTS_060.md)和[全部配对结果](results/v060/trials.csv)。运行 `node scripts/stability.mjs --check` 可复算。

## 0.5.1 复核历史故障样本

用 0.4 的原始 100 组种子复测，限额转发保留 200 条边，平均比原双路少发 20.60%，末步通过数从 56 增至 89，连续通过最后 30 步的组数从 0 增至 34。增加至 300 条边后，级联转发在该批次末步通过 100 组，连续通过最后 30 步的有 91 组。新增低预算级联每步总发送上限为 450 次，末步通过 57 组，连续通过最后 30 步的仅 1 组。[逐对比较与预算选择](docs/RESULTS_051.md)

## 0.5.0 通信预算与持续收敛

百节点虚拟电厂在突发丢包叠加 0–4 步延迟下运行 600 步。保留 200 条边时，限额转发将平均发送次数从 410,489 降至 325,902，末步通过数从 59/100 提高到 81/100。若能增加到 300 条边，级联转发有 99/100 组末步通过，95/100 组连续通过最后 30 步，平均发送 410,665 次。这批种子与 0.4 实验不同。

0.5.0 在 100、500 和 1,000 节点上比较了六个方案。千节点级联转发在同一故障设置下末步通过 13/16，连续通过最后 30 步为 6/16。查看[实验条件与失败原因](docs/RESULTS_050.md)、[逐组结果](results/v050/trials.csv)和[无线测量与双机工具](docs/UDP.md)。

![工作台的千节点规模对照](docs/screens/scale.png)

## 0.4.0 的实验变化

在 8 个内置场景、4–100 节点的无损网络上，推荐配置在第 600 步通过 776/776 个组合，原参数通过 694 个。平均发送次数增加 26.48%。工作台分别显示引擎停止状态和独立 KKT 检查，并记录连续达标时间。

百节点虚拟电厂可显式选择单环加速或增加短链路。突发丢包叠加延迟时，同一加边图的 100 组新种子中，双路方案末步通过 56 组，单路通过 12 组。双路平均多发 51.91%，两种方案都没有样本连续通过最后 30 步。[完整条件与失败样本](docs/RESULTS_040.md) · [工作台操作](docs/DEMO_GUIDE.md)

## 本地运行

安装 [MoonBit 工具链](https://www.moonbitlang.com/download/) 和 Git。在含 `moon.mod` 的目录执行以下命令。以下命令使用本地检出的源码。

```sh
moon test
moon run examples/virtual_power_plant
moon run examples/edge_resource_allocation
moon run examples/industrial_iot
moon run examples/ev_charging
moon run examples/battery_storage
moon run examples/campus_power
moon run examples/cloud_quota
moon run examples/aerial_bandwidth
```

八个入口各输出 600 行 JSON，使用种子 42。参数和故障时序见 [scenarios/scenes.mbt](scenarios/scenes.mbt)。下表列出三个基础场景在第 600 步的仿真结果。

| 场景 | 输入与故障 | 成本函数值 | 绝对平衡误差 |
|---|---|---:|---:|
| [虚拟电厂](examples/virtual_power_plant) | 6 节点，64 kW，光伏、风电、储能，轻度及重度损伤、分裂、全断、恢复 | 104.5842 | 3.36 × 10⁻⁷ kW |
| [边缘计算](examples/edge_resource_allocation) | 8 节点，59 vCPU，链路延迟、调度节点失联、重连 | 135.4943 | 2.12 × 10⁻¹² vCPU |
| [工业物联网](examples/industrial_iot) | 10 节点，50 Mbps，保留带宽下限，突发丢包、分裂、异常上报、自治、恢复 | 83.5135 | 8.78 × 10⁻¹² Mbps |

成本使用各场景的模型系数，不能跨行业比较。电池容量 40 kWh，初始 SOC 为 55%，允许范围 20% 至 90%。按一小时、效率为 1 的单时段模型得到 ±14 kW 边界。迭代步不推进物理时间。计算场景允许连续拆分容量，不进行离散任务排程。

## 调用公共库

按 [API 文档](docs/API.md) 在上一级 `moon.work` 注册两个本地模块，在调用方 `moon.pkg` 中导入 `"wjhard/moonresilient-admm" @mr`。下例的分配量应接近 5 和 3。

```moonbit
fn main {
  let a : @mr.Node = {a:0.5,b:0.0,lo:0.0,hi:10.0,demand:4.0}
  let edges = try! @mr.ring(2)
  let engine = try! @mr.create([a,{..a,b:2.0}],edges)
  let f = try! engine.run(300)
  println(f.nodes[0].x)
  println(f.nodes[1].x)
}
```

各节点最小化可分离严格凸二次成本，受上下限和单一资源平衡约束。每个节点使用本地成本、需求份额和邻边状态求解。标准 ADMM、事件触发和自适应方法可通过 `Config.algorithm` 切换。`configure` 设置异构链路，`step` 推进一步，`frame` 读取快照，`audit` 获取全部事件。输入不合法、总需求不可行或数值异常会抛出 `Invalid`。请同时查看 `converged`、`unmet` 和 `shortage`。其中后两项分别表示当前未满足量和容量不足造成的缺口。

[公共接口](pkg.generated.mbti) · [算法推导](docs/ALGORITHMS.md) · [模块与数据流](docs/ARCHITECTURE.md) · [限制](docs/LIMITATIONS.md)

## 工作台与复核

Windows 在项目根目录执行 `pwsh -File scripts/start.ps1`。也可以安装 Node 24 后进入 `dashboard`，依次运行 `npm ci` 和 `npm run dev`。浏览器直接执行 MoonBit 编译的 JS。暂停后选中链路，注入损伤，观察局部资源缺口，随后恢复并导出 JSON。[演示操作](docs/DEMO_GUIDE.md)包含三个场景的实测截图。

在 dashboard 目录运行 `npm run offline`，双击 `dist/MoonResilient-ADMM.html` 即可离线使用。选择“复现实验”查看重度丢包或消息过期样本。支持[导入自定义模型与故障记录](dashboard/example-replay.json)、重新计算和下载报告。

## 新旧版本对照

在 1,000 组六节点突发丢包实验中，0.3.0 通过 992 组，0.2.0 通过 966 组，标准 ADMM 通过 981 组。0.3.0 固定运行 600 步的平均发送量比 0.2.0 增加 27.28%，比标准 ADMM 减少 37.49%，已计入中继逐跳开销。工作台选择“原策略 · 消息过期”和“同种子 · 中继恢复”可复核相同信道下的差异。

省略配置调用 `create` 时，库会为长链和环网自动选择初始参数。使用虚拟电厂节点参数，10、20、50、100 节点无损环网和链式网络均通过 600 步检查。100 节点链式网络每步都要发送。显式配置保持原值。

运行 `node scripts/resilience.mjs --check` 复核 0.3.0 的 5,427 条记录。[结果和 8 组失败诊断](docs/RESULTS_030.md) · [两台设备的 UDP 实验](docs/UDP.md)。后续的[双机 Wi-Fi 记录](results/recordings/)和[历史仿真实验图](results/recordings/README.md#历史仿真实验图)单独归档。

### 0.1 和 0.2 的历史对照

![各组成功率和平均发送量](results/v020/paired.png)

运行 `node scripts/check.mjs` 检查四个后端、九个示例、六进程 TCP 回环、外部引用与 MATLAB 基准。使用完整 Git 历史运行 `node scripts/paired.mjs --check` 复查全部 4,860 条记录。[复现说明与失败样本](docs/RESULTS_020.md) · [旧版实验存档](docs/BENCHMARKS.md) · [工作台验证](docs/VERIFICATION.md)

## 来源与许可

本项目从已有自研项目 [AdapVPP](https://github.com/wjhard/AdapVPP-distributed-control) 移植并扩展。[移植清单](docs/MIGRATION.md)区分原有技术、新代码和独立实验。原仓库没有独立许可证。作者已确认原代码及实验成果归本人所有。本项目采用 [MIT 许可](LICENSE)，第三方组件保留各自许可。[发布步骤](docs/PUBLISH.md) · [赛事核查](docs/REQUIREMENTS_CHECKLIST.md) · [选题查重](docs/ECOSYSTEM_RESEARCH.md)。打包文件不含工作台、实验数据和报名材料，查看这些相对链接请使用完整工程。
