<script setup>
import { ref, shallowRef, computed, watch, onUnmounted } from 'vue'
import {
  Activity,
  Unplug,
  SlidersHorizontal,
  Play,
  Pause,
  RotateCcw,
  Download,
  StepForward,
  Zap,
  Factory,
  Server,
  ShieldCheck,
  Network,
  X,
  Signal,
  GitFork,
  BarChart3,
  SquareTerminal,
  RefreshCcw,
  Link2Off,
  CheckCircle2,
  CircleDot,
} from '@lucide/vue'
import Scale from './Scale.vue'
import NetworkMap from './Network.vue'
import Comparison from './Comparison.vue'
import {
  createRun,
  recovery,
  replay,
  report,
  recipe,
  exportRun,
  limitBytes,
  profiles,
  version,
  historyStats,
} from './simulation.js'
import {
  scenes,
  algorithms,
  defaults,
  allocation,
  units,
  modeLabels,
  faults,
  pct,
  fmt,
  id,
  nodeLabel,
  linkLabel,
} from './metrics.js'

const scale = ref()
const notice = ref(''),
  fileInput = ref()
const icons = [Zap, Server, Factory]
const config = ref({ ...defaults })
const draft = ref({})
const frame = shallowRef()
const run = shallowRef()
const playing = ref(false),
  speed = ref(1)
const selected = ref(0),
  settings = ref(),
  faultsPanel = ref(),
  failure = ref('')
const node = ref(0),
  edge = ref(0),
  kind = ref(6),
  lag = ref(5),
  drop = ref(0.8)
const unit = computed(() => units[config.value.scene])
const algorithm = computed(() => algorithms[config.value.algorithm])
const finished = computed(() => frame.value?.step >= config.value.steps)
const current = computed(() => frame.value.nodes.find((n) => n.id === selected.value))
const faultLink = computed(() => kind.value > 0 && kind.value <= 3)
const faultNode = computed(() => kind.value === 4 || kind.value === 5)
const power = computed(() => allocation(frame.value))
const latestTransition = computed(() => frame.value.events.findLast((e) => e.includes(' -> ')))
const alerts = computed(() => frame.value.events.filter((e) => e !== latestTransition.value).reverse())
const recovered = computed(() => {
  const end = frame.value.step
  const r = recovery(run.value)
  if (!r) return ''
  const ticks = (v) => (v == null ? '未达到' : v + ' 步')
  return (
    '恢复全局用时 ' +
    ticks(r.global) +
    ' · 首次收敛 ' +
    ticks(r.first) +
    ' · 持续收敛至第 ' +
    end +
    ' 步 ' +
    ticks(r.sustained)
  )
})
const progress = computed(() => historyStats(run.value.frames.slice(0, frame.value.step + 1)))
const reason = computed(() => {
  const f = frame.value
  if (f.verified) return '联合通过'
  if (f.mode !== 'Global') return '未全局协同'
  if (f.blocked) return '消息未更新'
  if (f.converged) return 'KKT 超限'
  if (f.streak) return '连续 ' + f.streak + '/3 步'
  return '残差未达标'
})
const available = computed(() => draft.value.scene === 0 && draft.value.n >= 20)
const metrics = computed(() => {
  const f = frame.value
  return [
    [
      '链路质量',
      pct(f.quality),
      (f) => f.quality,
      '平均延迟 ' + f.latency.toFixed(2) + ' 步',
      Signal,
      'var(--mint)',
    ],
    [
      '资源分配 · ' + unit.value,
      fmt(power.value, 1),
      allocation,
      '需求 ' + fmt(f.demand, 1) + ' · 未满足 ' + fmt(f.unmet),
      BarChart3,
      'var(--blue)',
    ],
    ['目标成本', fmt(f.cost), (f) => f.cost, '与参考解绝对偏差 ' + fmt(f.gap), Activity, 'var(--amber)'],
    [
      '相对标准版节省',
      f.relative_saving == null ? '—' : pct(f.relative_saving),
      (f) => f.relative_saving ?? 0,
      '发送 ' + f.sent + ' · 接收 ' + f.received,
      GitFork,
      'var(--violet)',
    ],
  ]
})
function spark(metric) {
  const points = run.value.frames.slice(-60).map(metric)
  const min = Math.min(...points),
    max = Math.max(...points)
  return points
    .map(
      (v, i) =>
        (i ? 'L' : 'M') +
        (i * 76) / Math.max(points.length - 1, 1) +
        ' ' +
        (max === min ? 15 : 27 - ((v - min) * 24) / (max - min)),
    )
    .join(' ')
}
function guarded(action) {
  try {
    action()
  } catch (e) {
    failure.value = String(e)
    playing.value = false
  }
}
function start(cfg, auto = false, warmup = 0) {
  playing.value = false
  notice.value = ''
  failure.value = ''
  guarded(() => {
    const r = createRun(cfg)
    for (let i = 0; i < warmup; i++) r.advance()
    run.value = r
    config.value = { ...r.config }
    frame.value = r.frames.at(-1)
    selected.value = node.value = edge.value = 0
    playing.value = auto
  })
}
function step() {
  guarded(() => {
    frame.value = run.value.advance()
  })
  if (finished.value) playing.value = false
}
function stepOnce() {
  playing.value = false
  step()
}
function applySettings() {
  settings.value.close()
  start(
    { ...draft.value, profile: available.value ? draft.value.profile : Math.min(1, draft.value.profile) },
    true,
  )
}
function toggle() {
  if (finished.value) start(config.value, true)
  else playing.value = !playing.value
}
function openConfig() {
  draft.value = { ...config.value }
  settings.value.showModal()
}
function openFault(which = 6, e = null) {
  if (finished.value) return
  node.value = selected.value
  if (e) edge.value = frame.value.edges.findIndex((item) => item.a === e.a && item.b === e.b)
  kind.value = which
  faultsPanel.value.showModal()
}
function inject(k) {
  if (finished.value) return
  const line = frame.value.edges[edge.value]
  const [a, b] = k >= 1 && k <= 3 ? [line.a, line.b] : [k === 4 || k === 5 ? node.value : 0, 0]
  guarded(() => {
    frame.value = run.value.inject(k, a, b, k === 1 ? lag.value : k === 2 ? drop.value : 0)
  })
  if (finished.value) playing.value = false
  faultsPanel.value.close()
}
function save(suffix, data, type = 'application/json') {
  const a = document.createElement('a')
  a.href = URL.createObjectURL(new Blob([data], { type }))
  a.download =
    'moonresilient-' + scenes[config.value.scene] + '-' + config.value.seed + '-t' + frame.value.step + suffix
  a.click()
  setTimeout(() => URL.revokeObjectURL(a.href), 5000)
}
function download() {
  guarded(() => {
    const output = exportRun(run.value)
    save(output.compact ? '-replay.json' : '.json', output.text)
    notice.value = output.compact
      ? '完整帧超过 128 MiB，已改存可导入的精简回放。重新导入会重算全部帧。'
      : '已导出完整结果，含回放参数及逐步数据。'
  })
}
function openScale() {
  playing.value = false
  scale.value.open()
}
function inspectCase(event) {
  const choice = event.target.value
  event.target.value = ''
  const paired = { n: 100, burst: true, loss: 0.01, seed: 712711009, delay: 4 }
  const presets = {
    diverse: { ...paired, profile: 4 },
    budget: { ...paired, profile: 5 },
    triangles: { ...paired, profile: 6 },
    reserve: { ...paired, profile: 7 },
    cascade: { ...paired, profile: 8 },
    reroute: { ...paired, profile: 10 },
    economy: { ...paired, profile: 9 },
    historicBudget: { ...paired, seed: 554331009, profile: 5 },
    historicEconomy: { ...paired, seed: 554331009, profile: 9 },
    historicCascade: { ...paired, seed: 554331009, profile: 8 },
    mild: { loss: 0.1, delay: 1 },
    severe: { loss: 0.55, delay: 4 },
    burst: { loss: 0.01, burst: true },
    recovery: { loss: 0.08, delay: 1 },
    stale: { loss: 0.01, burst: true, seed: 24280663, relay: false },
    rescued: { loss: 0.01, burst: true, seed: 24280663, relay: true },
    timeout: { loss: 0.01, burst: true, seed: 81915145, relay: true },
    large: { n: 100, loss: 0 },
    factory: { scene: 2, n: 100, loss: 0 },
    factoryOld: { scene: 2, n: 100, loss: 0, profile: 0 },
    ringBurst: { n: 100, burst: true, loss: 0.01, seed: 475141009 },
    fastBurst: { n: 100, burst: true, loss: 0.01, seed: 475141009, profile: 2 },
    meshBurst: { n: 100, burst: true, loss: 0.01, seed: 475141009, profile: 3 },
    delayed: { n: 100, burst: true, loss: 0.01, seed: 554331009, delay: 4, profile: 3 },
    dual: { n: 100, burst: true, loss: 0.01, seed: 554331009, delay: 4, profile: 4 },
  }
  const config = { ...defaults, steps: 600, seed: 23758009, ...presets[choice] }
  const injections =
    choice === 'recovery'
      ? [
          { afterStep: 79, kind: 6 },
          { afterStep: 159, kind: 0 },
        ]
      : []
  guarded(() => {
    mountReplay(replay({ config, injections }))
    const f = frame.value
    notice.value =
      '已重算 600 步 · ' +
      (f.verified ? '通过末步检查' : '未通过末步检查') +
      ' · 种子 ' +
      config.seed +
      ' · 基础丢包率 ' +
      pct(config.loss) +
      ' · 最大延迟 ' +
      config.delay +
      ' 步' +
      (choice === 'stale' ? ' · 消息过期，试试同种子中继恢复' : '') +
      (choice === 'rescued' ? ' · 接纳中继副本 ' + f.relayed + ' 条' : '') +
      (choice === 'timeout' ? ' · 第 598 步双向超时，未能在截止前恢复' : '')
  })
}
function saveRecipe() {
  save('-replay.json', JSON.stringify(recipe(run.value)))
}
function saveReport() {
  save('.txt', '\uFEFF' + report(run.value), 'text/plain;charset=utf-8')
}
function chooseScene(scene) {
  const { model, ...base } = config.value
  start({ ...base, scene, profile: 1 }, true)
}
function mountReplay(r) {
  playing.value = false
  run.value = r
  frame.value = r.frames.at(-1)
  config.value = { ...r.config }
  selected.value = node.value = edge.value = 0
  notice.value = ''
  failure.value = ''
}
async function loadExperiment(event) {
  const file = event.target.files[0]
  if (!file) return
  event.target.value = ''
  playing.value = false
  try {
    if (file.size > limitBytes) throw Error('文件超过 128 MiB，请使用精简回放文件')
    const data = JSON.parse(await file.text())
    mountReplay(replay(data))
    notice.value =
      '已用 MoonBit 重算至第 ' + frame.value.step + ' 步 · ' + run.value.injections.length + ' 次操作'
  } catch (e) {
    notice.value = '导入失败 · ' + e.message
  }
}
let timer
watch([playing, speed], () => {
  clearInterval(timer)
  if (playing.value) timer = setInterval(step, 300 / speed.value)
})
onUnmounted(() => clearInterval(timer))
// On first load, populate a short trace by stepping both solvers.
start(defaults, true, 20)
</script>

<template>
  <nav>
    <div class="wrap navbar">
      <div class="brand">
        <img src="./mark.svg?inline" alt="" width="35" />MoonResilient <small>ADMM</small>
      </div>
      <div class="scenes">
        <button
          v-for="(s, i) in scenes.slice(0, 3)"
          :key="s"
          :aria-pressed="config.scene === i"
          @click="chooseScene(i)"
        >
          <component :is="icons[i]" />{{ s }}
        </button>
        <select
          aria-label="更多场景"
          :value="config.scene >= 3 ? config.scene : -1"
          @change="chooseScene(Number($event.target.value))"
        >
          <option disabled :value="-1">更多场景</option>
          <option v-for="(s, i) in scenes.slice(3, 8)" :key="s" :value="i + 3">{{ s }}</option>
          <option v-if="config.scene === 8" :value="8" disabled>自定义模型</option>
        </select>
      </div>
      <div class="end">
        <span class="status"><b></b>MoonBit 本地仿真 · {{ version }}</span
        ><button aria-label="导出 JSON" @click="download" :disabled="!frame"><Download />导出 JSON</button>
      </div>
    </div>
  </nav>
  <main class="wrap">
    <p v-if="failure" role="alert">{{ failure }} <button @click="start(defaults)">恢复默认参数</button></p>
    <template v-if="frame && !failure">
      <div class="tools">
        <div class="controls">
          <button class="primary" @click="toggle">
            <Pause v-if="playing" /><Play v-else />{{
              playing ? '暂停' : finished ? '重跑' : frame.step ? '继续' : '开始'
            }}
          </button>
          <button title="单步" aria-label="单步" :disabled="finished" @click="stepOnce">
            <StepForward />
          </button>
          <button title="重置" aria-label="重置" @click="start(config)"><RotateCcw /></button>
          <select v-model="speed" aria-label="运行速度">
            <option v-for="s in [0.5, 1, 2, 4, 8]" :key="s" :value="s">{{ s }}×</option>
          </select>
        </div>
        <div class="step">
          <span>{{ finished ? '已结束' : playing ? '迭代中' : '已暂停' }}</span
          ><strong>{{ frame.step }}</strong
          ><span>/ {{ config.steps }}</span>
          <div class="track"><b :style="{ width: pct(frame.step / config.steps) }"></b></div>
        </div>
        <div class="actions">
          <span class="config">{{ algorithm }} · SEED {{ config.seed }}</span>
          <button @click="openConfig"><SlidersHorizontal />实验参数</button>
          <button class="fault" :disabled="finished" @click="openFault()"><Unplug />故障注入</button>
          <button :disabled="finished" @click="inject(0)"><RefreshCcw />网络恢复</button>
        </div>
      </div>
      <div class="experiment">
        <span
          >{{ scenes[config.scene] }} · {{ config.burst ? '突发丢包' : '独立丢包' }} · ρ
          {{ fmt(frame.rho) }} · α {{ frame.relaxation }} · 心跳 {{ frame.heartbeat }} 步 ·
          {{ profiles[config.profile] }}
          <template v-if="frame.relay_budget >= 0">
            · 转发上限 {{ frame.relay_budget }} 跳/步 · 报价复用 {{ frame.relay_reused }} · 延后
            {{ frame.relay_postponed }}</template
          ></span
        >
        <div>
          <button @click="openScale"><BarChart3 />规模对照</button>
          <select aria-label="复现实验" @change="inspectCase">
            <option value="" disabled selected>复现实验</option>
            <option value="mild">轻度丢包</option>
            <option value="severe">重度丢包</option>
            <option value="burst">突发丢包</option>
            <option value="recovery">分区与重连</option>
            <option value="stale">原策略 · 消息过期</option>
            <option value="rescued">同种子 · 中继恢复</option>
            <option value="timeout">失败样本 · 末段超时</option>
            <option value="large">100 节点 · 无损环网</option>
            <optgroup label="百节点工业物联网">
              <option value="factoryOld">原链路参数</option>
              <option value="factory">联合调参</option>
            </optgroup>
            <optgroup label="百节点虚拟电厂 · 同种子突发丢包">
              <option value="ringBurst">原始单环</option>
              <option value="fastBurst">加速单环</option>
              <option value="meshBurst">增加 100 条短链路</option>
            </optgroup>
            <optgroup label="百节点加边 · 突发丢包与延迟">
              <option value="delayed">单路中继</option>
              <option value="dual">双路中继</option>
              <option value="historicEconomy">低预算级联 · 200 条边</option>
              <option value="historicBudget">限额转发 · 200 条边</option>
              <option value="historicCascade">三角链路级联 · 300 条边</option>
            </optgroup>
            <optgroup label="百节点 · 同种子通信预算对照">
              <option value="diverse">原双路 · 200 条边</option>
              <option value="economy">低预算级联 · 200 条边</option>
              <option value="budget">限额转发 · 200 条边</option>
              <option value="triangles">三角链路 · 300 条边</option>
              <option value="reroute">末跳绕行 · 300 条边</option>
              <option value="cascade">三角链路级联转发 · 300 条边</option>
              <option value="reserve">三角链路加备用路径 · 300 条边</option>
            </optgroup>
          </select>
          <input
            hidden
            ref="fileInput"
            type="file"
            accept=".json"
            aria-label="回放文件"
            @change="loadExperiment"
          />
          <button @click="fileInput.click()">导入回放</button>
          <button @click="saveRecipe">保存回放</button>
          <button @click="saveReport">下载报告</button>
        </div>
      </div>
      <p class="notice" v-if="notice" role="status">
        {{ notice }} <button @click="notice = ''">关闭</button>
      </p>
      <div class="kpis">
        <section
          v-for="([name, value, metric, sub, icon, color], i) in metrics"
          :key="name"
          class="panel kpi"
          :style="{ '--accent': color }"
          :title="
            i === 3
              ? '同图同参数下，相对标准 ADMM 累计发送量。含中继和重试，负值表示多发。'
              : i === 2
                ? '未满足约束时，成本偏差不能视为最优性证据。'
                : '小图为最近 60 帧，各自缩放。'
          "
        >
          <h3><component :is="icon" />{{ name }}</h3>
          <div>
            <strong>{{ value }}</strong>
            <svg viewBox="0 0 76 32" width="76" height="32" aria-hidden="true">
              <defs>
                <linearGradient :id="'fill' + i" x1="0" y1="0" x2="0" y2="1">
                  <stop :stop-color="color" stop-opacity=".22" />
                  <stop offset="1" :stop-color="color" stop-opacity="0" />
                </linearGradient>
              </defs>
              <path :d="spark(metric) + 'L76 32H0Z'" :fill="'url(#fill' + i + ')'" />
              <path
                :d="spark(metric)"
                fill="none"
                :stroke="color"
                stroke-width="1.6"
                stroke-linejoin="round"
              />
            </svg>
          </div>
          <small>{{ sub }}</small>
        </section>
      </div>
      <div class="diagnostics" aria-label="验收诊断">
        <div>
          <small>引擎停止条件</small><strong>{{ frame.converged ? '已达到' : '未达到' }}</strong>
          <small>待更新 {{ frame.blocked }} 个方向 · 重同步 {{ frame.resyncs }} 次</small>
        </div>
        <div>
          <small>独立 KKT · 上限 0.001</small
          ><strong :class="{ warn: frame.kkt > 0.001 }">{{ fmt(frame.kkt, 6) }}</strong>
          <small>节点最大偏差 {{ fmt(frame.max_node_error, 5) }} {{ unit }}</small>
        </div>
        <div>
          <small>首次联合通过</small
          ><strong>{{ progress.first ? '第 ' + progress.first.step + ' 步' : '尚未通过' }}</strong>
          <small>{{
            progress.first ? '当时已发送 ' + progress.first.sent + ' 次' : '需同时通过引擎与 KKT 检查'
          }}</small>
        </div>
        <div>
          <small>末段连续通过</small><strong>{{ progress.streak }} 步</strong>
          <small>中途失效 {{ progress.drops }} 次 · 中继接纳 {{ frame.relayed }} 次</small>
        </div>
      </div>
      <div class="workspace" :class="[frame.mode, { playing }]">
        <section class="panel topology">
          <header>
            <h2>
              <Network />通信拓扑
              <small
                >{{ frame.nodes.length }} 个节点 ·
                {{ frame.edges.filter((e) => e.active).length }} 条有效边</small
              >
            </h2>
            <span class="mode"><b></b>{{ modeLabels[frame.mode] }}</span>
          </header>
          <NetworkMap
            :frame="frame"
            :scene="config.scene"
            :selected="selected"
            @pick="(i) => (selected = i)"
            @inspect="(e) => openFault(3, e)"
          />
          <div class="caption">
            <span><b></b>正常</span><span><b></b>弱链路</span><span><b></b>停用</span>
            <small>点击节点查看详情，点击链路注入故障</small>
          </div>
        </section>
        <section class="panel resources">
          <header>
            <h2>
              <BarChart3 />节点分配 <small>{{ unit }}</small>
            </h2>
            <span
              class="state"
              :class="{ ok: frame.verified }"
              title="全局协同、连续三步满足引擎停止条件且本步独立 KKT ≤ 0.001"
              ><CheckCircle2 v-if="frame.verified" /><CircleDot v-else />{{ reason }}</span
            >
          </header>
          <div class="scroll">
            <table>
              <thead>
                <tr>
                  <th>节点</th>
                  <th>簇</th>
                  <th>分配 / 上限</th>
                  <th title="资源分配绝对值 / 上下限绝对值中的较大值，储能负值代表充电">利用率</th>
                  <th>信任</th>
                </tr>
              </thead>
              <tbody>
                <tr
                  v-for="n in frame.nodes"
                  :key="n.id"
                  :class="{ picked: n.id === selected, offline: !n.online }"
                  @click="selected = n.id"
                >
                  <td>
                    <button @click="selected = n.id"><b></b>{{ nodeLabel(config.scene, n.id) }}</button>
                  </td>
                  <td>{{ id(n.cluster) }}</td>
                  <td>
                    {{ n.x.toFixed(2) }} <span>/ {{ n.hi.toFixed(1) }}</span>
                  </td>
                  <td>
                    <div class="meter">
                      <div class="track">
                        <b
                          :style="{
                            width: pct(
                              Math.max(
                                0,
                                Math.min(1, Math.abs(n.x) / (Math.max(Math.abs(n.hi), Math.abs(n.lo)) || 1)),
                              ),
                            ),
                          }"
                        ></b>
                      </div>
                      {{ pct(Math.abs(n.x) / (Math.max(Math.abs(n.hi), Math.abs(n.lo)) || 1), 0) }}
                    </div>
                  </td>
                  <td :class="{ warn: n.trust < 0.5 }">{{ pct(n.trust, 0) }}</td>
                </tr>
              </tbody>
            </table>
          </div>
          <div class="detail">
            <div>
              <strong
                ><ShieldCheck />{{ nodeLabel(config.scene, selected) }} ·
                {{ current.online ? '已接入' : '已隔离' }}</strong
              >
              <small
                >需求 {{ fmt(current.demand) }} · 下限 {{ fmt(current.lo) }} {{ unit }}
                <template v-if="config.scene === 0 && selected % 3 === 2">
                  · 期末 SOC {{ pct(0.55 - current.x / 40) }}</template
                >
                <template v-if="config.scene === 1">
                  · 总满足率 {{ pct(Math.max(0, 1 - frame.unmet / frame.demand)) }}</template
                >
              </small>
            </div>
            <button @click="openFault(4)" :disabled="finished"><Link2Off />节点测试</button>
          </div>
        </section>
        <Comparison
          :injections="run.injections"
          :history="run.frames"
          :frame="frame"
          :algorithm="algorithm"
        />
        <section class="panel audit">
          <header>
            <h2><SquareTerminal />运行日志</h2>
            <small>模式切换 {{ frame.switches }} 次 · 最近 32 条</small>
          </header>
          <div class="residuals">
            <span
              v-for="[k, label] in [
                ['balance', '平衡误差'],
                ['primal', '原始残差'],
                ['dual', '对偶残差'],
              ]"
              :key="k"
              >{{ label }}<strong>{{ fmt(frame[k], 3) }}</strong></span
            >
          </div>
          <div class="log">
            <p v-if="config.profile === 10" class="sub">
              启动绕行 {{ frame.relay_bypasses }} 次 · 取消过时重试 {{ frame.relay_pruned }} 次
            </p>
            <p v-if="frame.relay_unroutable" class="warn">
              未找到有效期内的备用路径 {{ frame.relay_unroutable }} 次，未计入发送。
            </p>
            <p v-if="frame.relay_hops" class="sub">
              中继 {{ frame.relay_hops }} 跳 · 过期 {{ frame.relay_expired }} · 已有更新
              {{ frame.relay_superseded }} · 撤销 {{ frame.relay_canceled }}
            </p>
            <p v-if="recovered" class="ok">{{ recovered }}</p>
            <p v-if="latestTransition" class="transition">{{ latestTransition }}</p>
            <p
              v-for="(event, i) in alerts"
              :key="i"
              :class="{ warn: /invalid|timeout=true|online=false/.test(event), ok: event.includes(' -> ') }"
            >
              {{ event }}
            </p>
            <p v-if="!alerts.length && !latestTransition" class="sub">
              基础丢包率 {{ pct(config.loss) }} · 最大延迟 {{ config.delay }} 步 · 随机种子
              {{ config.seed }}
            </p>
            <p class="sub">t=0 {{ scenes[config.scene] }} · {{ algorithm }} · {{ config.n }} 节点</p>
          </div>
          <div class="caption">
            <span>容量缺口 {{ fmt(frame.shortage) }} · 下限超额 {{ fmt(frame.excess) }}</span
            ><span>丢失 {{ frame.lost }}</span
            ><small
              >标准 ADMM 发送 {{ frame.standard.sent
              }}<template v-if="frame.relay_hops"> · 中继 {{ frame.relay_hops }} 跳</template></small
            >
          </div>
        </section>
      </div>
      <footer>
        仿真步与物理时间无对应关系。成本偏差须结合平衡误差及各簇缺口解读。发送量含中继逐跳尝试和重试。节省率以相同拓扑下标准
        ADMM 的累计发送量为基准。
      </footer>
      <Scale ref="scale" />
      <dialog ref="settings">
        <form @submit.prevent="applySettings">
          <header>
            <h2><SlidersHorizontal />实验参数</h2>
            <button type="button" aria-label="关闭" @click="settings.close()"><X /></button>
          </header>
          <div class="fields">
            <label
              >协调算法<select v-model="draft.algorithm">
                <option v-for="(a, i) in algorithms" :value="i" :key="a">{{ a }}</option>
              </select></label
            >
            <label
              >节点数<input
                v-model.number="draft.n"
                :disabled="draft.scene === 8"
                required
                type="number"
                min="4"
                max="100"
            /></label>
            <label
              >随机种子<input v-model.number="draft.seed" type="number" required min="0" max="2147483647"
            /></label>
            <label
              >迭代上限<input v-model.number="draft.steps" type="number" required min="1" max="2000"
            /></label>
            <label
              >基础丢包率（0–1）<input
                v-model.number="draft.loss"
                required
                type="number"
                min="0"
                max="1"
                step="any"
            /></label>
            <label
              >最大随机延迟（步）<input v-model.number="draft.delay" required type="number" min="0" max="10"
            /></label>
            <label
              >事件阈值<input
                v-model.number="draft.threshold"
                required
                type="number"
                min="0"
                max="100"
                step="any"
                :disabled="draft.algorithm === 0"
            /></label>
            <label
              >最大静默（步）<input
                v-model.number="draft.heartbeat"
                required
                type="number"
                min="1"
                max="100"
                :disabled="draft.algorithm === 0"
            /></label>
          </div>
          <p>
            <label
              >信道模型　<select v-model="draft.burst" aria-label="信道模型">
                <option :value="false">独立丢包</option>
                <option :value="true">突发丢包</option>
              </select></label
            >
          </p>
          <p>
            <label
              >选参方案　<select v-model="draft.profile" aria-label="选参方案">
                <option v-for="(name, i) in profiles" :key="name" :value="i" :disabled="i > 1 && !available">
                  {{ name }}
                </option>
              </select></label
            >
          </p>
          <p v-if="draft.profile === 4 && available">
            存在延迟时，最多同时尝试两条内部节点不重叠的备用路径。额外转发和重试计入发送量。
          </p>
          <p v-if="draft.profile > 1 && available">
            {{
              (draft.profile >= 6 && draft.profile <= 8) || draft.profile === 10
                ? '在原单环上增设两组短链路，边数为节点数的三倍。'
                : draft.profile > 2
                  ? '增加与节点数相同的实体链路，图和发送预算均改变。'
                  : '保持单环，采用过松弛更新。'
            }}每步发送，适合对照实验。
          </p>
          <p v-else>推荐方案可能缩短最大静默时间。加速与短链路实验适用于至少 20 节点的虚拟电厂。</p>
          <p v-if="draft.profile >= 5 && available && draft.algorithm === 2">
            每步最多尝试
            {{ draft.profile === 9 ? Math.floor(draft.n / 2) : draft.n * (draft.profile === 5 ? 2 : 1) }}
            次转发，含失败与重试。<template v-if="draft.profile >= 8"
              >可复用已核验的中继报价，保留原始时间戳。</template
            ><template v-else>仅复用已收到的直达报价。</template>
            <template v-if="draft.profile === 9"
              >缓存落后 8 步再启动中继，适合严格限制发送量时做对照。</template
            >
            <template v-if="draft.profile === 10"
              >最后一跳近期探测失败时，从相邻三角链路绕行，保持原始消息时限。</template
            >
            <template v-if="draft.profile === 7">缓存落后 9 步时，最多另选两条备用路径。</template>
          </p>
          <p v-if="(draft.burst || draft.profile >= 4) && draft.algorithm === 2">
            <label
              >备用中继　<select v-model="draft.relay" aria-label="备用中继">
                <option :value="true">启用</option>
                <option :value="false">关闭</option>
              </select></label
            >
          </p>
          <p v-if="draft.burst && draft.algorithm === 2">
            <label
              >重连加速　<select v-model="draft.rejoin" aria-label="重连加速">
                <option :value="true">启用</option>
                <option :value="false">关闭</option>
              </select></label
            >
          </p>
          <p v-if="draft.burst">良好转差概率 8%，恢复概率 24%，差状态下丢包率 95%。</p>
          <p>应用参数将开始新实验，清空本次记录。需要保留数据时请先导出。</p>
          <div class="buttons">
            <button
              type="button"
              @click="
                draft = {
                  ...defaults,
                  rejoin: true,
                  scene: config.scene,
                  ...(config.model ? { model: config.model, n: config.n } : {}),
                }
              "
            >
              填入默认值</button
            ><button class="primary"><Play />应用并运行</button>
          </div>
        </form>
      </dialog>
      <dialog ref="faultsPanel">
        <form @submit.prevent="inject(kind)">
          <header>
            <h2><Unplug />故障注入</h2>
            <button type="button" aria-label="关闭" @click="faultsPanel.close()"><X /></button>
          </header>
          <div class="fields">
            <label
              >故障类型<select v-model="kind">
                <option v-for="(f, i) in faults.slice(1)" :value="i + 1" :key="f">{{ f }}</option>
              </select></label
            >
            <label v-if="faultLink"
              >目标链路<select v-model="edge">
                <option v-for="(e, i) in frame.edges" :key="i" :value="i">
                  {{ linkLabel(e) }} · {{ pct(e.quality) }}
                </option>
              </select></label
            >
            <label v-if="faultNode"
              >目标节点<select v-model="node">
                <option v-for="n in frame.nodes" :key="n.id" :value="n.id">
                  {{ nodeLabel(config.scene, n.id) }}
                </option>
              </select></label
            >
            <label v-if="kind === 1"
              >最大延迟（步）<input v-model.number="lag" type="number" min="0" max="10" required
            /></label>
            <label v-if="kind === 2"
              >丢包率（0–1）<input v-model.number="drop" type="number" min="0" max="1" step="any" required
            /></label>
          </div>
          <p>
            {{
              finished
                ? '实验已结束，请重置后再试。'
                : kind === 4
                  ? '仅隔离通信，设备保留容量和需求。恢复网络会重设所有节点的信任。'
                  : (config.stack ? '同一链路的丢包和延迟可叠加。' : '旧版回放会用新故障替换原链路配置。') +
                    '每次推进一步。恢复网络会重置所有链路和节点信任。'
            }}
          </p>
          <div class="buttons">
            <button type="button" @click="faultsPanel.close()">取消</button
            ><button class="fault" :disabled="finished">注入并推进</button>
          </div>
        </form>
      </dialog>
    </template>
  </main>
</template>
