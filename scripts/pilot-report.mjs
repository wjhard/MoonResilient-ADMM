// Produce a self-contained comparison from two original input files.
// Always replay the inputs first, never load an externally supplied summary.
import { readFileSync, writeFileSync } from 'node:fs'
import assert from 'node:assert/strict'
import { audit } from './pilot-check.mjs'
const [left,right,opt]=process.argv.slice(2)
assert(left&&right&&(!opt||opt==='--loopback'))
const [a,b]=[left,right].map(file=>JSON.parse(readFileSync(file,'utf8')))
const data=audit(a,b,opt==='--loopback')
const modes={text:'文本对照',binary:'二进制原计时',lan:'快速计时',guard:'抖动保护'}
const profiles={clean:'无注入',early:'早期故障',burst:'连续漏答',initial:'初始', 'demand-up':'需求上调',
  derate:'容量下降',restore:'容量恢复',join:'节点加入',leave:'节点退出',rejoin:'重新加入',endurance:'连续运行'}
const num=n=>n.toLocaleString('en-US')
const ms=n=>n.toFixed(n<1?3:2)
const pct=n=>(n*100).toFixed(2)+'%'
const summary=data.groups.map(g=>'<tr><th>'+modes[g.mode]+'</th><td>'+num(g.first40)+'</td><td>'+num(g.bytes)+'</td><td>'+ms(g.p95)+'</td><td>'+ms(g.p99)+'</td><td>'+ms(g.burstMedian)+'</td><td>'+g.extra+'</td></tr>').join('')
const dynamic=data.stages.filter(s=>s.stage>24&&s.stage<32).map(s=>'<tr><th>'+profiles[s.profile]+'</th><td>'+s.n+'</td><td>'+s.demand+'</td><td>'+s.cap+'</td><td>'+s.allocation.split('/').map(x=>(+x).toFixed(3)).join(' / ')+'</td><td>'+s.rounds+'</td><td>'+s.lastError.toExponential(2)+'</td></tr>').join('')
const options=data.stages.map(s=>'<option value="'+s.stage+'">第 '+s.stage+' 场　'+profiles[s.profile]+' · '+modes[s.mode]+'</option>').join('')
const plots=a.rows.map(row=>[row.slot+1,+row.ms.toFixed(4),row.waits.length-1])
const kind=data.loop?'本机回环 · 双进程':'双机 UDP · 固定位置'
const allocation=data.stages.at(-1)
const html=String.raw`<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1"><title>MoonResilient · 通信实验核验</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#f2f5f8;color:#142d44;font:15px/1.65 "Microsoft YaHei",sans-serif}main{max-width:1120px;margin:auto;padding:3vw}
h1{font-size:clamp(22px,3vw,35px);margin:.65em 0 .15em}h2{margin:0 0 12px;font-size:19px}small,p{font-size:14px;color:#526778}b{color:#097060}
header,footer{display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap}
section,article{border-radius:12px;background:white;border:1px solid #dde5ea;padding:19px 22px}
article{margin:18px 0}aside{display:grid;grid-template-columns:repeat(auto-fit,minmax(200px,1fr));gap:12px}
strong{display:block;font:600 28px/1.6 Consolas,monospace;color:#07685d}table{width:100%;border-collapse:collapse;white-space:nowrap;font-size:14px}
tbody tr:hover{background:#f3faf8}th,td{padding:9px 10px;border-bottom:1px solid #e2eaef;text-align:right;font-variant-numeric:tabular-nums}
th:first-child{text-align:left}thead{background:#edf5f6;color:#26485b}div{overflow:auto}
select{padding:9px;border:1px solid #a2bdc5;border-radius:6px;max-width:100%;color:#1c4357;background:white}
canvas{display:block;width:100%;height:200px}input{width:100%;accent-color:#087766}
@media(max-width:600px){article,section{padding:14px}aside{grid-template-columns:1fr 1fr}strong{font-size:23px}}
</style>
<main><header><b>MoonResilient-ADMM　/　0.7.0</b><small>${kind}　·　${data.id}</small></header>
<h1>通信开销与故障恢复</h1>
<p>${data.stages.length} 场双端记录通过逐轮核验。固定工况按四种策略比较，动态任务与连续运行单列。${data.loop?'这里的时间反映本机进程与计时器开销，不能代表无线链路。':'两端在批次开始和结束时检查 Wi-Fi 选路，未采集链路层报文。'}</p>
<aside><section>累计提交轮数<strong>${num(data.rounds)}</strong></section><section>前 40 轮载荷节省<strong>${pct(data.first40Saving)}</strong></section><section>600 轮载荷节省<strong>${pct(data.saving)}</strong></section><section>额外重试次数<strong>${data.retries-data.withheld}</strong></section></aside>
<article><h2>同一静态问题的四组对照</h2><div><table><thead><tr><th>通信策略</th><th>前 40 轮 / B</th><th>全程 / B</th><th>P95 / ms</th><th>P99 / ms</th><th>三次漏答中位数 / ms</th><th>额外重试</th></tr></thead><tbody>${summary}</tbody></table></div>
<p>每组各 6 场、3,600 轮。节省率比较文本与二进制原计时两组，包含重发，排除网络协议头。时延按组合并后取最近秩分位数。三次漏答列取各组 6 次恢复的第 3 小值。</p>
<small>按本批次规则推荐<b> ${modes[data.advice]} </b>。候选策略须同时满足额外重试和 P99 均不高于二进制原计时，且连续漏答恢复更快。该建议仅供本次环境参考。</small></article>
<article><header><h2>逐轮耗时与重试</h2><select aria-label="选择场次" id="pick">${options}</select></header>
<canvas id="plot"></canvas><input id="round" type="range" min="1" aria-label="轮次"><footer><b id="detail"></b><small>橙点表示发生重试 · 纵轴采用 log(1 + 毫秒)</small></footer></article>
<article><h2>动态需求、容量与逻辑节点</h2><div><table><thead><tr><th>事件</th><th>节点</th><th>需求</th><th>首节点上限</th><th>最终分配</th><th>停止轮次</th><th>最大绝对误差</th></tr></thead><tbody>${dynamic}</tbody></table></div>
<p>7 个预定事件共提交 400 轮。两端分别计算中心和叶节点，最多 4 个逻辑节点。每次连续 5 轮达到三项阈值后停发，等待下一次预定事件。</p></article>
<article><h2>持续运行与进程资源</h2>
<p>末场连续 ${num(allocation.rounds)} 轮，最终分配 [${allocation.allocation.replace('/',', ')}]。两端采样内存峰值分别为 ${data.resources.map(r=>(r.peakSampledRSS/1048576).toFixed(1)).join(' / ')} MiB，累计进程 CPU 时间分别为 ${data.resources.map(r=>r.cpuMs.toFixed(0)).join(' / ')} ms，包含记录和监控开销。</p>
<small>B 端按计划扣留 ${data.withheld} 次响应，延迟 ${data.delayed} 次。A 端共重试 ${data.retries} 次。应用计数无法直接换算为无线丢包率。</small></article></main>
<script>
const all=${JSON.stringify(plots)}
let rows
const el=id=>document.getElementById(id),pick=el('pick'),slider=el('round'),plot=el('plot')
function render(){
 const selected=Number(slider.value)-1
 const g=plot.getContext('2d'),w=plot.clientWidth,h=plot.clientHeight
 plot.width=w*2;plot.height=h*2;g.scale(2,2)
 const peak=Math.max(...rows.map(r=>r[1]),.01),mx=Math.log1p(peak)
 const x=i=>54+(w-62)*i/Math.max(1,rows.length-1), y=f=>h-15-f*(h-32)
 for(let k=0;k<=4;k++){
   g.fillStyle='#506474';g.fillText(Math.expm1(k*mx/4).toFixed(2),0,y(k/4)+3)
   g.fillStyle='#e1e8eb';g.fillRect(52,y(k/4),w-60,1)
 }
 g.strokeStyle='#0b7d71';g.lineWidth=1.5;g.beginPath()
 rows.forEach((r,i)=>g.lineTo(x(i),y(Math.log1p(r[1])/mx)));g.stroke()
 rows.forEach((r,i)=>{if(r[2]){g.fillStyle='#c26318';g.beginPath();g.arc(x(i),y(Math.log1p(r[1])/mx),4,0,Math.PI*2);g.fill()}})
 g.fillStyle='#1d3957';g.fillRect(x(selected),8,1,h-18)
 const r=rows[selected];el('detail').textContent='第 '+(selected+1)+' 轮　'+r[1]+' ms　重试 '+r[2]+' 次'
}
function choose(){
 rows=all.filter(r=>r[0]===Number(pick.value))
 slider.max=rows.length
 slider.value=rows.reduce((j,r,i)=>r[1]>rows[j][1]?i:j,0)+1
 render()
}
pick.value=7;pick.onchange=choose;slider.oninput=render;window.onresize=render;choose()
</script></html>`
writeFileSync(data.id+'-report.html',html,{flag:'wx'})
