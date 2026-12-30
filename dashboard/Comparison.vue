<script setup>
import { ref, computed, onMounted, onUnmounted } from 'vue'
import { ChartLine } from '@lucide/vue'
import { seriesMeta, logScale, comparable, fmt } from './metrics.js'
const props = defineProps({ injections: Array, history: Array, frame: Object, algorithm: String })
const key = ref('balance')
const container = ref()
const width = ref(600)
const cursor = ref(null)
let observer
onMounted(() => {
  observer = new ResizeObserver(([entry]) => (width.value = entry.contentRect.width))
  observer.observe(container.value)
})
onUnmounted(() => observer.disconnect())
const series = computed(() => {
  const k = key.value
  const data = props.history.slice(0, props.frame.step + 1)
  const curves = [{ label: props.algorithm, values: data.map((f) => f[k]), color: 'var(--mint)' }]
  if (comparable(k) && props.algorithm !== 'ADMM')
    curves.push({ label: '标准 ADMM', values: data.map((f) => f.standard[k]), color: 'var(--violet)' })
  return curves
})
const log = computed(() => logScale(key.value))
const transform = (v) => (log.value ? Math.log10(Math.max(1e-12, v)) : v)
const axis = computed(() => {
  const values = series.value.flatMap((s) => s.values.map(transform))
  let max = Math.ceil(Math.max(...values)),
    min = Math.floor(Math.min(...values))
  if (max === min) max++
  if (log.value) max = min + Math.ceil((max - min) / 4) * 4
  return { min, max, ticks: Array.from({ length: 5 }, (_, i) => max - ((max - min) * i) / 4) }
})
const x = (i) => 51 + (i * (width.value - 64)) / Math.max(1, props.frame.step)
const y = (v) => 10 + (146 * (axis.value.max - transform(v))) / (axis.value.max - axis.value.min)
const path = (s) =>
  s.values.map((v, i) => (i ? 'L' : 'M') + x(i).toFixed(2) + ' ' + y(v).toFixed(2)).join('')
const ticks = computed(() => [
  ...new Set(Array.from({ length: 6 }, (_, i) => Math.round((props.frame.step * i) / 5))),
])
const index = computed(() => Math.min(props.frame.step, cursor.value ?? props.frame.step))
function inspect(e) {
  const offset = e.clientX - e.currentTarget.getBoundingClientRect().left
  cursor.value = Math.max(
    0,
    Math.round(((offset - 51) / (width.value - 64)) * Math.max(1, props.frame.step)),
  )
}
</script>
<template>
  <section class="comparison panel">
    <header>
      <h2><ChartLine />算法对照</h2>
      <select v-model="key" aria-label="曲线指标">
        <option v-for="(v, k) in seriesMeta" :value="k" :key="k">{{ v }}</option>
      </select>
    </header>
    <div class="legend">
      <span v-for="s in series" :key="s.label"
        ><i :style="{ background: s.color }"></i>{{ s.label }}
        <strong :style="{ color: s.color }">{{ fmt(s.values[index], 3) }}</strong></span
      >
      <small>{{
        cursor === null ? (log ? '对数轴 · 下限 1e−12' : '线性轴') : '第 ' + index + ' 步'
      }}</small>
    </div>
    <div ref="container" class="chart">
      <svg
        width="100%"
        height="186"
        @pointermove="inspect"
        @pointerleave="cursor = null"
        :aria-label="seriesMeta[key] + '随迭代步变化'"
      >
        <g v-for="(v, i) in axis.ticks" :key="i" :transform="'translate(0 ' + (10 + 36.5 * i) + ')'">
          <line x1="51" :x2="width - 13" stroke="#34404c" stroke-dasharray="2 4" />
          <text x="43" y="4" text-anchor="end">{{ log ? '1e' + v : parseFloat(v.toFixed(1)) }}</text>
        </g>
        <text v-for="t in ticks" :key="t" :x="x(t)" y="179" text-anchor="middle">{{ t }}</text>
        <line
          v-for="e in injections"
          :key="e.afterStep"
          :x1="x(e.afterStep + 1)"
          :x2="x(e.afterStep + 1)"
          y1="10"
          y2="156"
          :stroke="e.kind === 0 ? 'var(--mint)' : 'var(--amber)'"
          stroke-dasharray="4 3"
        >
          <title>第 {{ e.afterStep + 1 }} 步 · {{ e.kind === 0 ? '恢复' : '故障' }}</title>
        </line>
        <line v-if="cursor !== null" :x1="x(index)" :x2="x(index)" y1="10" y2="156" stroke="#7993a7" />
        <g v-for="(s, j) in series" :key="s.label">
          <path
            :d="path(s)"
            :stroke="s.color"
            stroke-width="1.9"
            :stroke-dasharray="j ? '6 4' : ''"
            stroke-linejoin="round"
            fill="none"
          />
          <circle :cx="x(index)" :cy="y(s.values[index])" r="4" :fill="s.color" stroke="#18202b" />
        </g>
      </svg>
    </div>
  </section>
</template>
<style scoped>
.comparison {
  padding-bottom: 10px;
}
.legend {
  display: flex;
  align-items: center;
  gap: 14px;
  flex-wrap: wrap;
  font-size: 12px;
  padding: 2px 20px 12px;
  color: var(--sub);
}
.legend strong {
  font: 500 12px var(--mono);
}
.legend i {
  height: 3px;
  width: 12px;
  display: inline-block;
  margin: 0 6px 3px 0;
}
.legend small {
  margin-left: auto;
}
.chart {
  margin: 0 16px 0 10px;
  height: 186px;
}
svg {
  cursor: crosshair;
}
svg text {
  font: 11px var(--mono);
  fill: var(--sub);
}
</style>
