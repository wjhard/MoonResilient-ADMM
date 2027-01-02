import { openRun, readRun, editRun } from './engine.js'
import { defaults, scenes, algorithms, units } from './metrics.js'

export const version = '0.7.0'
export const limitBytes = 128 * 1024 * 1024
export const profiles = [
  '0.3 兼容',
  '场景推荐',
  '单环加速',
  '增设短链路',
  '短链路双路中继',
  '限额转发',
  '三角链路',
  '三角链路加备用路径',
  '三角链路级联转发',
  '低预算级联',
  '末跳绕行',
]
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
  check(
    int(c.profile, 0, profiles.length - 1) && typeof c.stack === 'boolean' && typeof c.rejoin === 'boolean',
    '选参方案或故障设置无效',
  )
  check(c.profile < 2 || (c.scene === 0 && c.n >= 20), '加速或增设短链路仅用于至少 20 节点的虚拟电厂')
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
export function createRun(input) {
  const config = {
    profile: 1,
    stack: true,
    ...input,
    relay: input.relay ?? true,
    rejoin: input.rejoin ?? input.relay ?? true,
  }
  check(input.relay !== null && input.rejoin !== null, '中继与重连选项必须是布尔值')
  validate(config)
  const { scene, n, seed, loss, delay, threshold, heartbeat, algorithm, steps, burst = false, model } = config
  const handle = openRun(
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
    config.relay,
    config.rejoin,
    config.profile,
    config.stack,
  )
  const initial = readRun(handle, false)
  check(initial !== 'invalid', '模型不可行或包含重复边，请核对成本、容量与拓扑')
  function decode(raw) {
    const f = JSON.parse(raw)
    f.verified = f.mode === 'Global' && f.converged && Number.isFinite(f.kkt) && f.kkt <= 0.001
    f.relative_saving = f.standard.sent > 0 ? 1 - f.sent / f.standard.sent : null
    return f
  }
  const frames = [decode(initial)]
  const injections = []
  function advance() {
    if (frames.at(-1).step < steps) frames.push(decode(readRun(handle, true)))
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
    editRun(handle, kind, a, b, value)
    injections.push({ afterStep, kind, a, b, value })
    return advance()
  }
  return { schema: 1, version, config, frames, injections, advance, inject }
}

// Recipes are portable. Recorded frames are never trusted on import.
export function recipe(run) {
  const { schema, version, config, injections, frames } = run
  const f = frames.at(-1)
  return {
    schema,
    version,
    config,
    injections: injections.slice(),
    untilStep: f.step,
    effective: { rho: f.rho, heartbeat: f.heartbeat, relaxation: f.relaxation, edges: f.edges.length },
  }
}

export function exportRun(run, limit = limitBytes) {
  const compact = JSON.stringify(recipe(run))
  const encode = new TextEncoder()
  const bytes = (s) => encode.encode(s).byteLength
  check(bytes(compact) <= limit, '精简回放超过导入限制，请检查模型')
  // Track the exact UTF-8 size incrementally, including punctuation.
  const head = compact.slice(0, -1) + ',"frames":['
  let size = bytes(head) + 2
  const parts = [head]
  for (const [i, f] of run.frames.entries()) {
    const part = (i ? ',' : '') + JSON.stringify(f)
    size += bytes(part)
    if (size > limit) return { compact: true, text: compact }
    parts.push(part)
  }
  parts.push(']}')
  return { compact: false, text: parts.join('') }
}

export function replay(data) {
  check(data && typeof data === 'object', '回放文件无效')
  if ('schema' in data) {
    check(
      data.schema === 1 &&
        (data.version === version ||
          (data.version === '0.6.0' && int(data.config?.profile, 0, 10)) ||
          (data.version === '0.5.1' && int(data.config?.profile, 0, 9)) ||
          (data.version === '0.5.0' && int(data.config?.profile, 0, 8)) ||
          (data.version === '0.4.0' && int(data.config?.profile, 0, 4))),
      '回放格式或引擎版本不兼容',
    )
    check(
      ['profile', 'relay', 'stack', 'rejoin'].every((k) => data.config?.[k] !== undefined),
      '回放配置不完整',
    )
  } else if (data.version !== undefined) {
    check(['0.2.0', '0.3.0'].includes(data.version), '未知的历史版本')
  }
  if (data.nodes && data.edges) return createRun({ ...defaults, scene: 8, n: data.nodes.length, model: data })
  const { injections = [], frames } = data
  // Old recipes predate relay recovery and must retain their original behavior.
  const config = {
    relay: false,
    profile: 0,
    stack: false,
    ...data.config,
    rejoin: data.config?.rejoin ?? data.config?.relay ?? false,
  }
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
  const first = frames.findIndex((f) => f.verified)
  const streak = frames.findLastIndex((f) => !f.verified) + 1
  return {
    global: global < 0 ? null : global + 1,
    first: first < 0 ? null : first + 1,
    sustained: streak === frames.length ? null : streak + 1,
  }
}

export function historyStats(frames) {
  let first = null,
    streak = 0,
    stable = null,
    drops = 0
  for (const f of frames) {
    if (f.verified) {
      first ??= f
      streak++
      if (streak === 30) stable ??= f
    } else {
      if (streak) drops++
      streak = 0
    }
  }
  return { first, streak, stable, drops }
}

export function report(run) {
  const { config: c, frames } = run,
    f = frames.at(-1),
    r = recovery(run)
  const saving = f.relative_saving == null ? '无基准' : (100 * f.relative_saving).toFixed(2) + '%'
  const { first, streak, stable, drops } = historyStats(frames)
  const when = (x) => (x ? '第 ' + x.step + ' 步，累计发送 ' + x.sent + ' 次' : '未达到')
  return [
    'MoonResilient-ADMM · ' + version + '　仿真实验报告',
    '选参 ' + profiles[c.profile] + '　边数 ' + f.edges.length + '　松弛系数 ' + f.relaxation,
    ...(f.relay_budget >= 0
      ? [
          '每步转发上限 ' +
            f.relay_budget +
            '　复用报价 ' +
            f.relay_reused +
            '　延后尝试 ' +
            f.relay_postponed,
        ]
      : []),
    ...(c.profile === 10
      ? ['末跳绕行启动 ' + f.relay_bypasses + ' 次　取消过时重试 ' + f.relay_pruned + ' 次']
      : []),
    '联合验收 ' + (f.verified ? '通过' : '未通过') + '　全局协同、引擎收敛且独立 KKT ≤ 0.001',
    '最大节点分配偏差 ' + f.max_node_error + ' ' + units[c.scene],
    '首次联合通过 ' + when(first) + '　首次连续 30 步通过 ' + when(stable),
    '末段连续通过 ' + streak + ' 步　由通过转为未通过 ' + drops + ' 次',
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
    '相对本策略有效边双向全发节省 ' + (100 * f.saving).toFixed(2) + '%',
    '突发重连加速 ' + (c.rejoin && c.burst && c.algorithm === 2 ? '启用' : '关闭'),
    '备用中继 ' +
      (c.relay && (c.burst || c.profile >= 4) && c.algorithm === 2 ? '启用' : '未启用') +
      '　中继逐跳发送 ' +
      f.relay_hops +
      '　中继丢失 ' +
      f.relay_lost +
      '　接纳副本 ' +
      f.relayed,
    '无可行绕行 ' +
      f.relay_unroutable +
      ' 次　过期副本 ' +
      f.relay_expired +
      ' 个　已有更新 ' +
      f.relay_superseded +
      ' 个　拓扑变更撤销 ' +
      f.relay_canceled +
      ' 个',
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
    JSON.stringify(recipe(run)),
  ]
    .filter(Boolean)
    .join('\n')
}
