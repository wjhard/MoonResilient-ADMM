import { session, tick, fault } from './engine.js'
import { defaults, scenes, algorithms, units } from './metrics.js'

const check = (value, msg) => {
  if (!value) throw Error(msg)
}
const int = (v, lo, hi) => Number.isInteger(v) && v >= lo && v <= hi
const decimal = (v, hi) => Number.isFinite(v) && v >= 0 && v <= hi

function validate(c) {
  check(
    int(c.scene, 0, 8) &&
      int(c.n, 4, 100) &&
      int(c.seed, 0, 2147483647) &&
      int(c.steps, 1, 2000) &&
      int(c.algorithm, 0, 2) &&
      decimal(c.loss, 1) &&
      int(c.delay, 0, 10) &&
      decimal(c.threshold, 100) &&
      int(c.heartbeat, 1, 100) &&
      typeof (c.burst ?? false) === 'boolean' &&
      (c.relay === undefined || typeof c.relay === 'boolean'),
    '实验参数超出允许范围',
  )
  if (c.scene !== 8) return
  const { nodes, edges } = c.model ?? {}
  check(
    Array.isArray(nodes) &&
      nodes.length === c.n &&
      nodes.every((n) => ['a', 'b', 'lo', 'hi', 'demand'].every((k) => Number.isFinite(n?.[k]))),
    '自定义模型需要 4–100 个节点和数值参数',
  )
  check(
    Array.isArray(edges) &&
      edges.length > 0 &&
      edges.length <= 3 * c.n &&
      edges.every((e) => int(e?.a, 0, c.n - 1) && int(e?.b, 0, c.n - 1)),
    '请检查边编号和边数',
  )
}

// One paired MoonBit session per JS instance. Only replay commands, never recorded answers.
export function createRun(config) {
  validate(config)
  const { scene, n, seed, loss, delay, threshold, heartbeat, algorithm, steps, burst = false, model } = config
  const initial = session(
    scene,
    n,
    seed,
    loss,
    delay,
    threshold,
    heartbeat,
    algorithm,
    burst,
    scene === 8 ? JSON.stringify(model) : '',
    config.relay ?? true,
  )
  check(initial !== 'invalid', '模型不可行或包含重复边，请核对成本、容量与拓扑')
  const frames = [JSON.parse(initial)]
  const injections = []
  function advance() {
    if (frames.at(-1).step < steps) frames.push(JSON.parse(tick()))
    return frames.at(-1)
  }
  function inject(kind, a = 0, b = 0, value = 0) {
    const afterStep = frames.at(-1).step
    check(afterStep < steps, '已到达迭代上限，请重置实验')
    check(int(kind, 0, 7) && int(a, 0, n - 1) && int(b, 0, n - 1) && decimal(value, 10), '故障参数无效')
    if (kind > 0 && kind <= 3)
      check(
        frames[0].edges.some((e) => (e.a === a && e.b === b) || (e.a === b && e.b === a)),
        '目标链路不存在',
      )
    if (kind === 1) check(int(value, 0, 10), '延迟应为 0–10 步')
    if (kind === 2) check(decimal(value, 1), '丢包率应在 0–1 之间')
    fault(kind, a, b, value)
    injections.push({ afterStep, kind, a, b, value })
    return advance()
  }
  return { version: '0.3.0', config: { relay: true, ...config }, frames, injections, advance, inject }
}

export function replay(data) {
  if (data.nodes && data.edges) return createRun({ ...defaults, scene: 8, n: data.nodes.length, model: data })
  const { injections = [], frames } = data
  // Old recipes predate relay recovery and must retain their original behavior.
  const config = { relay: false, ...data.config }
  validate(config)
  const target = data.untilStep ?? frames?.at(-1)?.step ?? config.steps
  check(
    int(target, 0, config.steps) && Array.isArray(injections) && injections.length <= target,
    '无效回放长度',
  )
  const r = createRun(config)
  for (const { afterStep, kind, a, b, value } of injections) {
    check(int(afterStep, r.frames.at(-1).step, target - 1), '故障时序不合法')
    while (r.frames.at(-1).step < afterStep) r.advance()
    r.inject(kind, a, b, value)
  }
  while (r.frames.at(-1).step < target) r.advance()
  return r
}

export function recovery(run) {
  const last = run.injections.at(-1)
  if (last?.kind !== 0) return null
  const since = last.afterStep
  const frames = run.frames.slice(since + 1)
  const global = frames.findIndex((f) => f.mode === 'Global')
  const first = frames.findIndex((f) => f.converged)
  const streak = frames.findLastIndex((f) => !f.converged) + 1
  return {
    global: global < 0 ? null : global + 1,
    first: first < 0 ? null : first + 1,
    sustained: streak === frames.length ? null : streak + 1,
  }
}

export function report(run) {
  const { config: c, frames } = run,
    f = frames.at(-1),
    r = recovery(run)
  const saving = f.standard.sent ? (100 * (1 - f.sent / f.standard.sent)).toFixed(2) + '%' : '无基准'
  return [
    'MoonResilient-ADMM · 0.3.0　仿真实验报告',
    scenes[c.scene] + '　' + algorithms[c.algorithm] + '　节点 ' + c.n + '　种子 ' + c.seed,
    '第 ' + f.step + ' 步 / ' + c.steps + ' 步　ρ = ' + f.rho + '　最大静默 ' + f.heartbeat + ' 步',
    '信道 ' +
      (c.burst ? '突发丢包' : '独立丢包') +
      '　基础丢包率 ' +
      c.loss +
      '　最大延迟 ' +
      c.delay +
      ' 步',
    '模式 ' + f.mode + '　引擎收敛 ' + (f.converged ? '是' : '否') + '　独立 KKT 误差 ' + f.kkt,
    '平衡误差 ' +
      f.balance +
      ' ' +
      units[c.scene] +
      '　未满足量 ' +
      f.unmet +
      '　容量缺口 ' +
      f.shortage +
      '　下限超额 ' +
      f.excess,
    '当前算法发送 ' + f.sent + ' 条　标准 ADMM 发送 ' + f.standard.sent + ' 条　相对减少 ' + saving,
    '突发恢复 ' +
      (c.relay && c.burst && c.algorithm === 2 ? '启用' : '未启用') +
      '　中继逐跳发送 ' +
      f.relay_hops +
      '　中继丢失 ' +
      f.relay_lost +
      '　接纳副本 ' +
      f.relayed,
    '重同步 ' + f.resyncs + ' 次　未通过时效检查的方向 ' + f.blocked + ' 个',
    r
      ? '最近一次恢复后所需步数　全局协同 ' +
        (r.global ?? '未达到') +
        '　首次收敛 ' +
        (r.first ?? '未达到') +
        '　持续收敛至末步 ' +
        (r.sustained ?? '未达到')
      : '',
    '发送量含直发、中继逐跳尝试及重试。发送量减少应结合收敛状态解读。仿真步无物理时间标定。',
    '以下为回放输入，可将 JSON 单独保存后导入工作台。',
    JSON.stringify({ config: c, untilStep: f.step, injections: run.injections }),
  ]
    .filter(Boolean)
    .join('\n')
}
