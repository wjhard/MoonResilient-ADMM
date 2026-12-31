export const algorithms = ['ADMM', 'ET-ADMM', '自适应 ET-ADMM']
export const scenes = [
  '虚拟电厂',
  '边缘计算',
  '工业物联网',
  '汽车充电站',
  '分布式储能',
  '园区用能',
  '云计算配额',
  '无人机带宽',
  '自定义模型',
]
export const units = ['kW', 'vCPU', 'Mbps', 'kW', 'kW', 'kW', 'vCPU', 'Mbps', '单位']
export const modeLabels = { Global: '全局协同', Local: '局部聚类', Autonomous: '完全自治' }
export const faults = [
  '网络恢复',
  '链路延迟',
  '链路丢包',
  '链路中断',
  '节点通信隔离',
  '异常上报',
  '网络分裂',
  '全部断开',
]
export const defaults = {
  scene: 0,
  n: 6,
  seed: 42,
  loss: 0.03,
  burst: false,
  relay: true,
  delay: 0,
  threshold: 0.02,
  heartbeat: 5,
  algorithm: 2,
  steps: 600,
  profile: 1,
  stack: true,
}
export const pct = (x, d = 1) => (100 * x).toFixed(d) + '%'
export const fmt = (x, d = 2) => (x !== 0 && Math.abs(x) < 10 ** -d ? x.toExponential(2) : x.toFixed(d))
export const id = (i) => String(i).padStart(2, '0')
export const nodeType = (scene, i) =>
  scene === 0
    ? ['光伏', '风电', '储能'][i % 3]
    : ['', '算力', '网关', '充电桩', '电池', '建筑', '租户', '无人机', '节点'][scene]
export const nodeLabel = (scene, i) => nodeType(scene, i) + ' ' + id(i)
export const linkLabel = ({ a, b }) => id(a) + ' ↔ ' + id(b)
export const allocation = (f) => f.nodes.reduce((sum, n) => sum + n.x, 0)
export const seriesMeta = {
  balance: '平衡误差',
  primal: '原始残差',
  cost: '目标成本',
  sent: '发送量',
  relay_hops: '中继跳数',
  dual: '对偶残差',
  gap: '成本偏差',
  kkt: '独立 KKT 误差',
  max_node_error: '最大节点分配偏差',
}
export const comparable = (key) => !['gap', 'kkt', 'max_node_error'].includes(key)
export const logScale = (key) => !['sent', 'relay_hops', 'cost'].includes(key)
