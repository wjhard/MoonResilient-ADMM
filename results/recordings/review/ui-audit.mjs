import {createRun,replay} from './dashboard/simulation.js'
import {defaults} from './dashboard/metrics.js'
const show=x=>console.log(JSON.stringify(x))
const cfg={...defaults,loss:0,seed:42,steps:600}
const fresh=createRun({...cfg,n:6})
fresh.advance()
const next=createRun({...cfg,n:10})
show({multiInstance:[fresh.config.n,fresh.advance().nodes.length,next.advance().step]})
const x=createRun({...cfg,n:6})
x.inject(2,0,1,1)
for(let i=0;i<25;i++) x.advance()
const before=x.frames.at(-1)
x.inject(1,0,1,1)
for(let i=0;i<40;i++) x.advance()
const after=x.frames.at(-1)
show({stackTest:[before.edges[0],after.edges[0]]})
const N=(a,b,lo,hi,demand)=>({a,b,lo,hi,demand})
const edges=[{a:0,b:1},{a:1,b:2},{a:2,b:3},{a:3,b:0}]
for(const [tag,nodes] of Object.entries({
 rounding:[N(.5,0,0,.3,.1),N(.5,0,0,0,.2),N(.5,0,0,0,0),N(.5,0,0,0,0)],
 equal:[N(.5,0,0,.3,.3),N(.5,0,0,0,0),N(.5,0,0,0,0),N(.5,0,0,0,0)],
 negative:Array.from({length:4},()=>N(.3,0,-4,4,-2)),
 fixed:[N(.5,0,0,1,1),N(.5,10,0,1,0),N(.5,0,0,1,1),N(.5,10,0,1,0)],
 })){
 try {let r=replay({nodes,edges});for(let i=0;i<300;i++)r.advance();let f=r.frames.at(-1);show({tag,engine:f.converged,kkt:f.kkt,balance:f.balance,x:f.nodes.map(n=>n.x),cost:f.cost,delta:f.gap})} catch(e){show({tag,error:e.message})}
}
for(const [scene,steps] of [[0,600],[1,2000],[8,2000]]){
 const n=100
 const model=scene===8?{nodes:Array.from({length:100},()=>N(.5,0,0,10,4)),edges:[1,2,3].flatMap(k=>Array.from({length:100},(_,a)=>({a,b:(a+k)%n})))}:undefined
 const t=performance.now()
 const r=createRun({...cfg,scene,n,model,steps})
 let bytes=0
 for(let i=0;i<steps;i++){const f=r.advance();bytes+=Buffer.byteLength(JSON.stringify(f))}
 const memory=process.memoryUsage().heapUsed
 show({scene,n,steps,elapsedSec:(performance.now()-t)/1e3,framesOnlyMiB:bytes/(1024*1024),heapUsedMiB:memory/(1024*1024),importLimitMiB:128})
}
