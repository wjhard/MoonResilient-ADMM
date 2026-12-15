# 本地证据索引 · 2026-12-15

仅供维护者核对。此表不作为申报书提交。

| 核查字段 | 记录 | 证据 |
|---|---|---|
| 名称 | MoonResilient-ADMM，模块 wjhard/moonresilient-admm，开发版 0.1.0 | [清单](moon.mod) |
| 可填写的 GitHub 地址 | https://github.com/wjhard/MoonResilient-ADMM | git remote -v |
| 来源 | [弱通信自适应虚拟电厂分布式协调控制系统](https://github.com/wjhard/AdapVPP-distributed-control)，主分支 e1699b9，原 22 次提交不计入 | [移植对照](docs/MIGRATION.md) |
| 类型 | 已有自研项目移植与通用化扩展。保留边共识数学模型，重新实现异构通信、缓存、分区和重同步 | [算法](docs/ALGORITHMS.md) |
| 范围 | 单资源连续可分离凸二次分配，节点上下限、总量平衡、图上价格一致性 | [模型](model.mbt)、[边更新](consensus.mbt)、[参考求解](verification/reference.mbt) |
| 实现 | 动态有效边、双向信道、心跳、超时、节点隔离、恢复与残差 | [图](graph.mbt)、[信道](channel.mbt)、[消息](transport.mbt)、[控制](control.mbt)、[引擎](engine.mbt) |
| 工况 | 6 节点 64 kW、8 节点 59 vCPU、10 节点 50 Mbps，各运行 600 步 | [入口](examples/)、[参数](scenarios/scenes.mbt)、[截图](docs/screens/) |
| 规模 | 27 个 .mbt 文件，共 2074 物理行，含 432 行测试。排除 .mbti 和编译产物 | git ls-files '*.mbt' |
| Git | 首次本地交付至 5fa1e11 共 24 个非空提交，后续提交见仓库历史。正式有效性由主办方判断。未证明持续公开开发 | git rev-list --count HEAD，git log --reverse --stat，首提交 9e44d84 |
| 自动化 | Native、JS、Wasm、Wasm GC 各通过 28 项。前端 3 项通过，Chromium 通过，覆盖点 577/637 | [运行日志](results/logs/local-check.txt)、[覆盖报告](results/summary/coverage.txt) |
| 数值 | 理想标准基线逐点比较 1730 个数，最大偏差 7.11×10⁻¹⁴ MW | [MATLAB 对照](results/matlab/comparison.json) |
| 统计 | 1515 次，含失败。自适应轻度 30/30，恢复 27/30，重度及突发各 0/30 | [原始记录](results/raw/)、[逐组摘要](results/summary/comparison.csv)、[方法](docs/BENCHMARKS.md) |
| 查重 | 近名 MoonResilience，服务调用容错。调整名称后公开检索未见同名 | [关键词、日期、源码与交集](docs/ECOSYSTEM_RESEARCH.md) |
| 许可与发布 | 原仓库未列独立许可。作者确认原代码和实验归属，本项目 MIT。[远程 CI](https://github.com/wjhard/MoonResilient-ADMM/actions)，Mooncakes 由维护者发布 | [操作与门槛](docs/PUBLISH.md)、[工作流](.github/workflows/verify.yml) |

## 本人需独立处理的栏目

依据[十二月核查记录](docs/REQUIREMENTS_CHECKLIST.md)逐项核对项目名称、项目简介、方向与通用性、至少三个完整预期场景、拟实现核心功能、项目类型、移植来源及许可、GitHub 链接与提交证据。本人独立撰写一页以内 Markdown。另核对本人参赛资格、项目数量口径、赛道、群内时间及个人信息使用说明。
