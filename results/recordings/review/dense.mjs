import {createRun,replay} from './dashboard/simulation.js'
import {defaults} from './dashboard/metrics.js'
const n=100
const cfg={...defaults,n,scene:8,loss:0.1,delay:1,seed:42,steps:2000}
const edges=[1,2,3].flatMap(k=>Array.from({length:100},(_,a)=>({a,b:(a+k)%n})))
const nodes=Array.from({length:100},(_,i)=>({a:0.15+i%7/20,b:(i%9)/5,lo:-1.4162352134556-i/7,hi:10.4177889134546+i/13,demand:4.112233445566+i/97}))
const t=performance.now()
const r=createRun({...cfg,model:{nodes,edges}})
let frameBytes=0
for(let i=0;i<2000;i++){const f=r.advance();frameBytes+=Buffer.byteLength(JSON.stringify(f))}
let full=Buffer.byteLength(JSON.stringify(r))
let compact=Buffer.byteLength(JSON.stringify({config:r.config,injections:r.injections,untilStep:2000}))
console.log(JSON.stringify({full,compact,frameBytes,fullMiB:full/1048576,limitMiB:128,exceeds:full>128*1048576,sec:(performance.now()-t)/1000}))
