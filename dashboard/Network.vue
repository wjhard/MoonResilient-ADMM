<script setup>
import { computed } from 'vue'
import {
  Sun,
  Wind,
  BatteryCharging,
  Cpu,
  Radio,
  PlugZap,
  Building2,
  Cloud,
  Plane,
  Box,
  Link2Off,
  Waypoints,
} from '@lucide/vue'
import { modeLabels, pct, id, nodeLabel, linkLabel, units } from './metrics.js'
const props = defineProps({ frame: Object, scene: Number, selected: Number })
defineEmits(['pick', 'inspect'])
const icon = (i) =>
  props.scene === 0
    ? [Sun, Wind, BatteryCharging][i % 3]
    : [null, Cpu, Radio, PlugZap, BatteryCharging, Building2, Cloud, Plane, Box][props.scene]
const total = computed(() => props.frame.nodes.length)
const live = computed(() => props.frame.edges.filter((e) => e.active).length)
const clusters = computed(() => Array.from(new Set(props.frame.nodes.map((n) => n.cluster))))
const color = (n) =>
  !n.online
    ? '#ff7779'
    : clusters.value.length === 1
      ? '#62e4c7'
      : 'hsl(' + ((42 + clusters.value.indexOf(n.cluster) * 135) % 360) + ' 82% 70%)'
const isolated = (n) => !props.frame.edges.some((e) => e.active && (e.a === n.id || e.b === n.id))
const coords = computed(() =>
  Array.from({ length: total.value }, (_, i) => {
    const hub = props.scene === 1
    if (hub && i === 0) return { x: 350, y: 156 }
    const theta = (2 * Math.PI * (hub ? i - 1 : i)) / (hub ? total.value - 1 : total.value) + Math.PI
    const yMax = (hub ? total.value === 7 : total.value === 6) ? 0.866 : 1
    return {
      x: 350 + Math.cos(theta) * (total.value <= 8 ? 256 : 299),
      y: 156 + (Math.sin(theta) * 115) / yMax,
    }
  }),
)
const lineColor = (e) => (!e.active ? 'var(--red)' : e.quality < 0.8 ? 'var(--amber)' : 'var(--mint)')
const r = computed(() => Math.min(16, Math.max(3, 330 / total.value)))
// Separate extra links from the ring perimeter without changing endpoints.
const edgePath = (e) => {
  const a = coords.value[e.a],
    b = coords.value[e.b]
  const distance = Math.abs(e.a - e.b)
  const shortcut = props.scene === 0 && total.value >= 20 && Math.min(distance, total.value - distance) > 1
  const ctrl = shortcut
    ? 'Q' + (350 + ((a.x + b.x) / 2 - 350) * 0.58) + ' ' + (156 + ((a.y + b.y) / 2 - 156) * 0.58)
    : 'L'
  return 'M' + a.x + ' ' + a.y + ctrl + ' ' + b.x + ' ' + b.y
}
const middle = (e, axis) => (coords.value[e.a][axis] + coords.value[e.b][axis]) / 2
</script>

<template>
  <div class="graph">
    <svg viewBox="0 0 700 312" aria-label="动态通信图">
      <defs>
        <radialGradient id="halo">
          <stop stop-color="currentColor" stop-opacity=".13" />
          <stop offset="1" stop-color="currentColor" stop-opacity="0" />
        </radialGradient>
        <linearGradient id="plate" x1="0%" x2="100%" y1="0%" y2="100%">
          <stop stop-color="#233443" />
          <stop offset="1" stop-color="#15222e" />
        </linearGradient>
      </defs>
      <g
        v-for="e in frame.edges"
        :key="linkLabel(e)"
        role="button"
        tabindex="0"
        class="edge"
        :aria-label="linkLabel(e)"
        :style="{ color: lineColor(e) }"
        @click="$emit('inspect', e)"
        @keydown.enter="$emit('inspect', e)"
      >
        <title>{{ linkLabel(e) }} · {{ e.up ? pct(e.quality) : '中断' }} · 配置链路故障</title>
        <path
          :d="edgePath(e)"
          fill="none"
          stroke="currentColor"
          :stroke-width="total > 24 ? 1.5 : 2"
          :stroke-dasharray="e.active ? '' : '5 6'"
          opacity=".74"
        />
        <path :d="edgePath(e)" fill="none" stroke="transparent" :stroke-width="total > 24 ? 5 : 14" />
        <g v-if="total <= 6" :transform="'translate(' + middle(e, 'x') + ' ' + middle(e, 'y') + ')'">
          <rect
            x="-22"
            y="-10"
            width="44"
            height="20"
            rx="6"
            fill="#11232d"
            stroke="currentColor"
            stroke-opacity=".3"
          />
          <text v-if="e.active" y="4" fill="currentColor" class="mono" font-size="12" text-anchor="middle">
            {{ pct(e.quality, 0) }}
          </text>
          <Link2Off v-else x="-7" y="-7" :size="14" />
        </g>
      </g>
      <g
        v-for="n in frame.nodes"
        :key="n.id"
        :transform="'translate(' + coords[n.id].x + ' ' + coords[n.id].y + ')'"
        role="button"
        tabindex="0"
        :aria-label="nodeLabel(scene, n.id)"
        class="node"
        @click="$emit('pick', n.id)"
        @keydown.enter="$emit('pick', n.id)"
        :style="{ color: color(n) }"
      >
        <title>
          {{ nodeLabel(scene, n.id) }} · {{ n.x.toFixed(3) }} {{ units[scene] }} · 簇 {{ n.cluster }} · 信任
          {{ pct(n.trust) }} {{ isolated(n) ? '· 孤立' : '' }}
        </title>
        <template v-if="total <= 8">
          <rect
            x="-67"
            y="-29"
            width="134"
            height="58"
            rx="12"
            fill="url(#plate)"
            stroke="currentColor"
            :stroke-opacity="n.id === selected ? 1 : 0.45"
            :stroke-dasharray="isolated(n) ? '5 3' : ''"
          />
          <rect x="-56" y="-17" width="34" height="34" rx="9" fill="currentColor" opacity=".11" />
          <component :is="icon(n.id)" x="-49" y="-10" :size="20" />
          <text x="-12" y="-5" fill="#dcf1fc" font-weight="600" font-size="13">
            {{ nodeLabel(scene, n.id) }}
          </text>
          <circle cx="54" cy="-12" r="3.5" :fill="isolated(n) ? 'var(--red)' : 'currentColor'" />
          <text x="-12" y="15" class="mono" font-size="12" fill="currentColor">
            {{
              !n.online ? (n.trust < 0.5 ? '低信任隔离' : '通信离线') : n.x.toFixed(1) + ' ' + units[scene]
            }}
          </text>
        </template>
        <template v-else>
          <circle :r="r" fill="#182936" stroke="currentColor" :stroke-width="n.id === selected ? 3 : 1.5" />
          <text v-if="total <= 24" y="4" text-anchor="middle" class="mono" font-size="12" fill="currentColor">
            {{ id(n.id) }}
          </text>
          <circle v-else :r="r * 0.6" fill="currentColor" />
        </template>
      </g>
      <g v-if="scene !== 1" transform="translate(350 156)" class="center" text-anchor="middle">
        <circle r="88" fill="url(#halo)" />
        <circle class="orbit" r="58" fill="none" stroke="currentColor" opacity=".26" stroke-dasharray="1 4" />
        <circle r="52" fill="none" stroke="currentColor" opacity=".23" />
        <Waypoints :size="22" x="-11" y="-33" />
        <text fill="currentColor" font-size="16" font-weight="600" y="10">
          {{ modeLabels[frame.mode] }}
        </text>
        <text fill="#a6b8c6" font-size="11" y="29">
          {{ clusters.length }} 簇 · {{ live }}/{{ frame.edges.length }} 链路
        </text>
      </g>
    </svg>
  </div>
</template>
<style scoped>
.graph {
  background:
    radial-gradient(#34445480 0.8px, transparent 1px) center / 16px 16px,
    radial-gradient(ellipse at center, #14202d, #111920 80%);
  display: grid;
  place-items: center;
  min-height: 280px;
  flex: 1;
  overflow: auto;
}
.graph > svg {
  width: 100%;
  height: 100%;
  min-height: 270px;
  max-height: 340px;
  min-width: 565px;
}
.edge,
.node {
  cursor: pointer;
}
.edge:hover path:first-of-type,
.edge:focus-visible path:first-of-type {
  stroke-width: 4;
}
.node:hover rect,
.node:focus-visible rect {
  stroke-opacity: 1;
}
.node:hover {
  filter: brightness(1.2);
}
.center {
  color: var(--mode);
}
@media (prefers-reduced-motion: no-preference) {
  .playing .orbit {
    animation: orbit 34s linear infinite;
  }
  @keyframes orbit {
    to {
      transform: rotate(360deg);
    }
  }
}
</style>
