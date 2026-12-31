<script setup>
import { ref, onUnmounted, watch } from 'vue'
import { ChartNoAxesCombined, X, Download, Play, Square } from '@lucide/vue'
import ScaleWorker from './scale-worker.js?worker&inline'
import { stabilityHeader as header, scaleMethods as methods } from '../benchmarks/budget/format.mjs'

const panel = ref(),
  n = ref(1000),
  channel = ref('combo'),
  seed = ref(791901009),
  ticks = ref(600)
const rows = ref([]),
  running = ref(false),
  message = ref('')
const labels = {
  reroute: '末跳绕行',
  diverse: '原双路',
  budget: '限额转发',
  triangles: '三角链路',
  reserve: '三角链路加备用路径',
  cascade: '三角链路级联转发',
  triangle_standard: '三角链路标准 ADMM',
}
const reasons = {
  pass: '通过',
  numeric: '数值超限',
  stale: '消息过旧',
  streak: '连续步不足',
  partition: '分区',
}
let worker
function stop() {
  worker?.terminate()
  worker = undefined
  if (running.value) message.value = '已停止。表中保留已完成的方案。'
  running.value = false
}
function reset() {
  stop()
  rows.value = []
  message.value = ''
}
watch([n, ticks], () => {
  seed.value =
    1009 +
    7919 *
      (ticks.value === 2000
        ? 110000
        : ticks.value === 1200
          ? 120000
          : ticks.value === 900
            ? 130000
            : n.value === 100
              ? 90000
              : 100000)
})
watch([n, channel, ticks, seed], reset)
function run() {
  reset()
  try {
    const current = new ScaleWorker()
    worker = current
    running.value = true
    current.onerror = (e) => {
      if (worker !== current) return
      stop()
      message.value = '浏览器未能运行离线计算。' + (e.message || '请检查本地 Worker 权限。')
    }
    current.onmessage = ({ data }) => {
      if (worker !== current) return
      const cols = data.split(',')
      const row = Object.fromEntries(header.split(',').map((k, i) => [k, cols[i]]))
      rows.value.push({ ...row, line: data })
      if (rows.value.length === methods.length) {
        stop()
        message.value = '本次对照已完成。可下载每个方案的 37 项记录。'
      }
    }
    current.postMessage({ n: n.value, channel: channel.value, seed: seed.value, ticks: ticks.value })
  } catch (e) {
    stop()
    message.value = String(e)
  }
}
function save() {
  const a = document.createElement('a')
  a.href = URL.createObjectURL(
    new Blob([[header, ...rows.value.map((r) => r.line)].join('\n') + '\n'], { type: 'text/csv' }),
  )
  a.download = ['moonresilient', n.value, channel.value, seed.value, ticks.value].join('-') + '.csv'
  a.click()
  setTimeout(() => URL.revokeObjectURL(a.href), 5000)
}
onUnmounted(stop)
defineExpose({ open: () => panel.value.showModal() })
</script>
<template>
  <dialog class="scale" ref="panel" @close="stop" aria-label="规模对照">
    <header>
      <h2><ChartNoAxesCombined />规模对照</h2>
      <button aria-label="关闭规模对照" @click="panel.close()"><X /></button>
    </header>
    <form @submit.prevent="run">
      <div class="fields options">
        <label
          >虚拟电厂节点<select v-model="n" :disabled="running">
            <option v-for="value in [100, 500, 1000]" :key="value" :value="value">{{ value }}</option>
          </select></label
        >
        <label
          >信道<select v-model="channel" :disabled="running">
            <option value="combo">突发丢包 + 延迟 0–4 步</option>
            <option value="burst">突发丢包</option>
            <option value="severe">独立丢包 55% + 延迟 0–4 步</option>
            <option value="mild">独立丢包 10% + 延迟 0–1 步</option>
            <option value="clean">无损</option>
          </select></label
        >
        <label
          >迭代步数<select v-model="ticks" :disabled="running">
            <option v-for="t in [600, 900, 1200, 2000]" :key="t" :value="t">{{ t }}</option>
          </select></label
        >
        <label
          >随机种子<input
            v-model.number="seed"
            type="number"
            min="0"
            max="2147483647"
            step="1"
            required
            :disabled="running"
        /></label>
      </div>
      <p>
        七种方案共用同一组节点和种子。不同拓扑的边数与通信成本不同。每次只运行一个种子，结果不代表整批通过率。
      </p>
      <div class="buttons">
        <button type="submit" class="primary" v-if="!running"><Play />运行对照</button>
        <button v-else type="button" @click="stop"><Square />停止计算</button>
        <span aria-live="polite">{{
          running
            ? '正在计算 ' + labels[methods[rows.length]] + ' · ' + rows.length + ' / ' + methods.length
            : message
        }}</span>
        <button type="button" :disabled="running || !rows.length" @click="save"><Download />导出 CSV</button>
      </div>
    </form>
    <div class="scroll">
      <table>
        <thead>
          <tr>
            <th>方案</th>
            <th>边数</th>
            <th>累计发送</th>
            <th>转发峰值 / 上限</th>
            <th>末步验收</th>
            <th>末段连续步</th>
            <th>末 100 步通过数</th>
            <th>阻塞 / 重验 / 超限 / 分区</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="r in rows" :key="r.method">
            <td>{{ labels[r.method] }}</td>
            <td>{{ r.edges }}</td>
            <td>{{ Number(r.sent).toLocaleString('en-US') }}</td>
            <td>{{ r.peak }} / {{ +r.cap < 0 ? (r.method === 'diverse' ? '不限' : '关闭') : r.cap }}</td>
            <td :class="{ pass: r.reason === 'pass' }">{{ reasons[r.reason] }}</td>
            <td>{{ r.streak }}</td>
            <td>
              <span class="meter"><i :style="{ width: r.last100 + '%' }"></i></span>{{ r.last100 }}
            </td>
            <td>
              {{ r.tail_blocked }} / {{ r.tail_streak }} / {{ r.tail_numeric }} / {{ r.tail_partition }}
            </td>
          </tr>
          <tr v-if="!rows.length">
            <td colspan="8" class="empty">
              {{ running ? '正在本机计算，请稍候…' : '点击运行对照，逐项查看结果' }}
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    <p>
      最后一列统计末 100 步未通过的原因。“重验”表示连续合格不足 3 步。每步验收要求全局协同、引擎连续 3
      步合格且独立 KKT ≤ 0.001。发送量包含每次转发与重试。关闭窗口会停止计算。
    </p>
  </dialog>
</template>
<style scoped>
.scale {
  width: min(1180px, 96vw);
}
.options {
  grid-template-columns: 1fr 2fr 1fr 1.35fr;
}
.buttons {
  display: flex;
  align-items: center;
  gap: 12px;
  flex-wrap: wrap;
}
.buttons span {
  color: var(--sub);
  font-size: 13px;
  flex: 1;
  min-width: 100px;
}
.scroll {
  overflow-x: auto;
  margin: 0 20px;
}
table {
  width: 100%;
  min-width: 980px;
  table-layout: auto;
  white-space: nowrap;
}
td,
th {
  text-align: right;
  padding: 13px 8px;
  font-size: 13px;
  color: var(--fg);
  font-family: inherit;
}
th {
  color: var(--sub);
  background: var(--bg);
}
td:first-child,
th:first-child {
  text-align: left;
}
td:nth-child(5) {
  color: var(--amber);
}
td.pass {
  color: var(--mint);
}
td.empty {
  color: var(--sub);
  text-align: center;
  padding: 32px;
}
p {
  color: var(--sub);
  font-size: 13px;
  margin: 0 20px 18px;
}
.scroll + p {
  margin-top: 20px;
}
.meter {
  display: inline-block;
  width: 70px;
  background: var(--stroke);
  margin-right: 12px;
  vertical-align: middle;
}
.meter i {
  display: block;
  height: 5px;
  background: var(--mint);
}
@media (max-width: 720px) {
  .options {
    grid-template-columns: 1fr 1fr;
  }
  .buttons span {
    order: 3;
    flex-basis: 100%;
  }
}
</style>
