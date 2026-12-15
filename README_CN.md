# MoonResilient-ADMM

面向弱通信环境的分布式优化与自适应协同控制引擎 · 0.1.0 · [English](README.md)

当通信网络分裂时，全局供需差可能恰好为零，但一个集群缺资源，另一个集群有剩余。MoonResilient-ADMM 按连通分量统计缺口，记录各集群在失联期间的分配结果和恢复后的求解过程。

![工业物联网自治场景](docs/screens/iiot.png)

## 本地运行

安装 [MoonBit 工具链](https://www.moonbitlang.com/download/) 和 Git。在含 `moon.mod` 的目录执行以下命令。当前仅提供本地工程，尚无 Mooncakes 发布版本。

```sh
moon test
moon run examples/virtual_power_plant
moon run examples/edge_resource_allocation
moon run examples/industrial_iot
```

三个入口各输出 600 行 JSON，使用种子 42。参数和故障时序见 [scenarios/scenes.mbt](scenarios/scenes.mbt)。下表为恢复后第 600 步的实测仿真结果。

| 场景 | 输入与故障 | 成本函数值 | 绝对平衡误差 |
|---|---|---:|---:|
| [虚拟电厂](results/figures/virtual_power_plant.svg) | 6 节点，64 kW，光伏、风电、储能，轻度及重度损伤、分裂、全断、恢复 | 104.5842 | 6.78 × 10⁻⁷ kW |
| [边缘计算](results/figures/edge_resource_allocation.svg) | 8 节点，59 vCPU，链路延迟、调度节点失联、重连 | 135.4943 | 1.68 × 10⁻¹⁰ vCPU |
| [工业物联网](results/figures/industrial_iot.svg) | 10 节点，50 Mbps，保留带宽下限，突发丢包、分裂、异常上报、自治、恢复 | 83.5140 | 1.92 × 10⁻⁴ Mbps |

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

运行 `pwsh -File scripts/test.ps1` 检查四个后端、三个示例、外部引用、MATLAB 基准、前端测试和生产构建。安装 [绘图依赖](scripts/requirements.txt) 后用 `pwsh -File scripts/reproduce.ps1` 刷新实验数据与图表。其他平台的命令见[验证记录](docs/VERIFICATION.md)。

![30 个种子下的末步成功率和 Wilson 区间](results/figures/monte-carlo.png)

600 步预算内，轻度损伤下标准和自适应方法均成功 30/30。自适应平均发送 1775.3 条，较标准的 7200 条少 75.34%。重度损伤下，标准成功 30/30，自适应为 0/30。全部 1515 次测量记录均保留。[实验方法、逐组统计与原始数据](docs/BENCHMARKS.md)。实验只覆盖进程内通信模型，未接入工业现场网络。

## 来源与许可

本项目从已有自研项目 [AdapVPP](https://github.com/wjhard/AdapVPP-distributed-control) 移植并扩展。[移植清单](docs/MIGRATION.md)区分原有技术、新代码和独立实验。原项目缺少明确的独立许可证，团队、单位和原赛事的授权范围尚待确认。当前未授予再分发许可，未创建公开仓库，未发布到 Mooncakes。[发布步骤](docs/PUBLISH.md) · [赛事核查](docs/REQUIREMENTS_CHECKLIST.md) · [选题查重](docs/ECOSYSTEM_RESEARCH.md)。打包文件不含工作台、实验数据和报名材料，查看这些相对链接请使用完整工程。
