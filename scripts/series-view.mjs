// Generate a self-contained viewer from the original pair after auditing it.
// Embedded data consists only of validated IDs, plan metadata and numbers.
import {readFileSync,writeFileSync} from 'node:fs'
import {check} from './series-check.mjs'
import assert from 'node:assert/strict'
const [left,right,opt]=process.argv.slice(2)
assert(left && right && (!opt||opt==='--loopback'))
const [a,b]=[left,right].map(p=>JSON.parse(readFileSync(p,'utf8').replace(/^\uFEFF/,'')))
const result=check(a,b,opt==='--loopback')
result.trials.forEach((t,i)=>{
  t.points=a.trials[i].trace.map((x,j)=>[
    +x.ms.toFixed(4),x.attempts,b.trials[i].trace[j].suppressed,b.trials[i].trace[j].delayMs,
    b.trials[i].trace[j].copies
  ])
})
const data=JSON.stringify(result).replaceAll('<','\\u003c')
writeFileSync(a.id+'-view.html',`<!doctype html>
<html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>MoonResilient · 双端 UDP 对照</title>
<style>
:root{--ink:#112d42;--sub:#425d70;--a:#466aa8;--b:#027964;--hot:#bd581b;--line:#d7e2e8}
*{box-sizing:border-box}body{margin:auto;max-width:1120px;background:#f1f5f7;color:var(--ink);font:15px/1.65 system-ui,"Microsoft YaHei",sans-serif;padding:26px 22px}
header{border-top:4px solid var(--b);padding-top:16px}small,p{color:var(--sub)}p{margin:.5em 0}b,strong{font-weight:650}
h1{font-size:clamp(22px,4vw,32px);margin:5px 0}h2{font-size:19px;margin:0 0 10px}section{background:white;margin:16px auto;padding:20px;border:1px solid var(--line);border-radius:10px}
#metrics{display:grid;grid-template-columns:repeat(4,1fr);gap:12px}#metrics strong{display:block;font-size:26px;color:var(--b)}
.scroll{overflow:auto}table{width:100%;border-collapse:collapse;text-align:right;font-variant-numeric:tabular-nums;white-space:nowrap}
td,th{font-weight:400;padding:9px 7px;border-bottom:1px solid var(--line)}th{color:var(--sub);background:#f6f9fa;font-size:13px}th:first-child,td:first-child{text-align:left}
tr.active{background:#e2f4ef}tbody tr:hover{background:#f5f7ef}
select,button{border:1px solid #a6b8c1;background:#fff;padding:7px;border-radius:5px;color:var(--ink);font:inherit;cursor:pointer}
button{color:var(--b);padding:3px 8px}select{max-width:100%}
.a{color:var(--a)}.b{color:var(--b)}.hot{color:var(--hot)}.row{display:flex;gap:12px;align-items:center;justify-content:space-between;flex-wrap:wrap}
canvas{width:100%;height:245px;display:block}input{width:100%;accent-color:var(--b)}#detail{padding:9px 12px;background:#f0f6fa;border-radius:4px;font-variant-numeric:tabular-nums}
@media(max-width:700px){body{padding:12px}section{padding:13px}#metrics{grid-template-columns:1fr 1fr}#metrics strong{font-size:21px}}
</style></head>
<body>
<header><div class="row"><b>MoonResilient-ADMM 0.6.0</b><small id="id"></small></div>
<h1 id="heading"></h1><p>同一标准 ADMM 迭代，比较完整价格与无损短确认。每场均逐轮对照原始算法。</p></header>
<section id="metrics"></section>
<section><h2>哪种条件下节省了载荷？</h2>
<div class="scroll"><table><thead><tr><th>条件</th><th>配对数</th><th class="a">标准组 / 字节</th><th class="b">短确认组 / 字节</th><th>节省</th><th>平均 P95 差 / ms</th></tr></thead><tbody id="groups"></tbody></table></div>
<p>载荷计入实验前缀与重发，不含网络协议头。P95 差按同一对的短确认减标准，再取均值。负值表示这批记录中短确认组较快。不同场次的实际链路条件会变化。</p></section>
<section><div class="row"><h2>每一轮花了多久？</h2><select id="choose" aria-label="选择实验场次"></select></div>
<p>纵轴为 A 端单轮耗时，单位为毫秒。<span class="hot">橙色点表示重试</span>。移动鼠标或拖动滑块查看原始记录。</p>
<canvas id="chart" aria-label="单轮耗时图"></canvas>
<input id="step" type="range" min="1" max="600" value="1" aria-label="当前轮次"><div id="detail"></div></section>
<section><h2>20 场逐场核对</h2><div class="scroll"><table>
<thead><tr><th>场次</th><th>条件</th><th>编码</th><th>中位 / ms</th><th>P95</th><th>P99</th><th>重试</th><th>扣留</th><th>稳定起始轮</th><th>载荷 / 字节</th></tr></thead><tbody id="rows"></tbody></table></div>
<p id="note"></p><p>稳定起始轮指从该轮到第 600 轮，两个分配值的最大绝对误差一直小于 10⁻⁹。漏答和延迟由 B 的应用程序注入。额外重试与收发差额不能直接解释为无线丢包。该实验只覆盖双节点、固定需求。</p></section>
<script>
const d=${data}
const $=id=>document.getElementById(id),fmt=x=>x.toLocaleString('zh-CN'),dec=x=>x.toFixed(2)
const names={clean:d.routeChecks?'自然网络':'未注入',delay:'响应延迟',loss:'单次漏答',burst:'连续漏答'}
const sum=(rows,f)=>rows.reduce((n,t)=>n+f(t),0)
$('heading').textContent=d.routeChecks?'固定位置双机 UDP 实测':'双进程回环测试'
$('id').textContent=d.id
const ratio=1-sum(d.groups,g=>g.compactBytes)/sum(d.groups,g=>g.standardBytes)
for(const [label,n] of [['核验轮数',fmt(d.rounds)],['双向载荷节省',dec(100*ratio)+'%'],['重试 / 主动扣留',d.retries+' / '+d.withheld],['最终分配','[5, 3]']]){
 const box=document.createElement('div');box.innerHTML=label+'<strong>'+n+'</strong>';$('metrics').append(box)
}
$('groups').innerHTML=d.groups.map(g=>'<tr><td>'+names[g.profile]+'</td><td>'+g.byPair.length+'</td><td>'+fmt(g.standardBytes)+'</td><td>'+fmt(g.compactBytes)+'</td><td>'+dec(g.saving*100)+'%</td><td>'+dec(g.meanDeltaP95Ms)+'</td></tr>').join('')
$('note').textContent=d.matchingByteCounts+' 场双向发送与接收计数完全相等。全批共 '+d.delays+' 次注入延迟，重试数比主动扣留数多 '+(d.retries-d.withheld)+' 次。'
const mode=t=>t.compact?'短确认':'标准'
d.trials.forEach((t,i)=>{
 const n=i+1
 $('choose').add(new Option('第 '+n+' 场 · '+names[t.profile]+' · '+mode(t),i))
 const tr=document.createElement('tr')
 tr.innerHTML='<td><button>第 '+n+' 场</button></td>'+[names[t.profile],mode(t),dec(t.medianMs),dec(t.p95Ms),dec(t.p99Ms),t.retries,t.suppressed,t.stableAt,fmt(t.bytes)].map(x=>'<td>'+x+'</td>').join('')
 tr.querySelector('button').onclick=()=>{$('choose').value=i;pick();$('chart').scrollIntoView({block:'center'})}
 $('rows').append(tr)
})
const c=$('chart'),g=c.getContext('2d'),pad=52
function draw(){
 const i=+$('choose').value,t=d.trials[i],j=+$('step').value-1
 const [ms,n,w,delay,rx]=t.points[j]
 $('detail').textContent='第 '+(j+1)+' 轮　'+ms.toFixed(4)+' ms　A 请求 '+n+' 次　B 接纳 '+rx+' 次　主动扣留 '+w+' 次　注入延迟 '+delay+' ms'
 const W=c.clientWidth,H=c.clientHeight,r=devicePixelRatio||1
 c.width=W*r;c.height=H*r;g.scale(r,r)
 const top=Math.max(1,Math.ceil(t.maxMs)),x=k=>pad+k*(W-pad-16)/599,y=v=>H-24-(H-42)*v/top
 function line(a,b,u,v,color){g.beginPath();g.strokeStyle=color;g.moveTo(a,b);g.lineTo(u,v);g.stroke()}
 g.fillStyle='#455e72';g.font='12px system-ui'
 for(let k=0;k<=4;k++){const v=k*top/4;line(pad,y(v),W-16,y(v),'#d7e2e8');g.fillText(v.toFixed(top<5?2:0),2,y(v)+4)}
 for(let k of [0,149,299,449,599])g.fillText(String(k+1),x(k)-8,H-4)
 g.beginPath();g.strokeStyle=t.compact?'#027964':'#466aa8'
 t.points.forEach(([v],k)=>g.lineTo(x(k),y(v)));g.stroke()
 t.points.forEach(([v,a],k)=>{if(a>1){g.fillStyle='#bd581b';g.beginPath();g.arc(x(k),y(v),3,0,Math.PI*2);g.fill()}})
 line(x(j),12,x(j),H-24,'#102c41')
}
function pick(){
 const i=+$('choose').value
 Array.from($('rows').children).forEach((r,k)=>r.classList.toggle('active',i===k))
 const peak=Math.max(...d.trials[i].points.map(v=>v[0]))
 $('step').value=d.trials[i].points.findIndex(x=>x[0]===peak)+1
 draw()
}
$('choose').onchange=pick;$('step').oninput=draw
c.onpointermove=e=>{$('step').value=Math.round(599*(e.offsetX-pad)/(c.clientWidth-pad-16))+1;draw()}
window.onresize=draw;pick()
</script></body></html>`,{flag:'wx'})
