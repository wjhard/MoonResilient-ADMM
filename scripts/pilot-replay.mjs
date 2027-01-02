// Estimate fixed wire sizes and timeout exposure on an existing series.
// No counterfactual arrival times, lost packets or throughput are estimated.
import { readFileSync } from 'node:fs'
import { check } from './series-check.mjs'
import * as clock from './peer.mjs?historical'
import * as a7 from './peer.mjs?request'
import * as b7 from './peer.mjs?reply'
import assert from 'node:assert/strict'
const [fa,fb,opt]=process.argv.slice(2)
assert(fa&&fb&&(!opt||opt==='--loopback'))
const [a,b]=[fa,fb].map(f=>JSON.parse(readFileSync(f,'utf8')))
const original=check(a,b,opt==='--loopback')
const timers=[],windows=[]
for(const mode of ['binary','lan','guard']){
  for(const [i,t] of a.trials.entries()){
    clock.pilotClock(mode)
    let samples=0,exposed=0,eligible=0
    for(const x of t.trace){
      if(x.attempts===1){
        samples++
        if(clock.retryWait()<250)eligible++
        if(x.ms>=clock.retryWait())exposed++
        clock.pilotSample(x.ms)
      }else{
        for(let k=1;k<x.attempts;k++)clock.pilotTimeout()
      }
    }
    timers.push({mode,stage:i+1,samples,eligible,exposed})
  }
}
// Obtain lengths from actual binary packets for the same static problem.
// Stage 0 is the text control, stage 1 uses the full-precision binary frame.
a7.pilotStart(0,'MR7-20000101-12345678',0x12345678)
b7.pilotStart(1,'MR7-20000101-12345678',0x12345678)
const sizes=[]
for(let k=0;k<1200;k++){
  const req=a7.pilotOffer()
  assert.equal(b7.pilotRead(req),1)
  const resp=b7.pilotReply()
  assert.equal(a7.pilotRead(resp),1)
  if(k>=600){
    const {x}=JSON.parse(a7.pilotTrace())
    for(const t of a.trials)assert.deepEqual(t.trace[k-600].allocation,x)
    sizes.push([req.length,resp.length])
  }
}
for(const compact of [false,true]){
  for(const limit of [40,600]){
    let recorded=0,reencoded=0
    for(const [i,t] of a.trials.entries()){
      if(t.compact!==compact)continue
      for(const [j,x] of t.trace.slice(0,limit).entries()){
        const y=b.trials[i].trace[j]
        recorded+=x.tx+y.tx
        reencoded+=sizes[j][0]*x.attempts+sizes[j][1]*(y.copies-y.suppressed)
      }
    }
    windows.push({compact,limit,recorded,reencoded,saving:1-reencoded/recorded})
  }
}
const totals=['binary','lan','guard'].map(mode=>{
  const sum=k=>timers.filter(t=>t.mode===mode).reduce((v,row)=>v+row[k],0)
  return {mode,samples:sum('samples'),eligible:sum('eligible'),exposed:sum('exposed')}
})
console.log(JSON.stringify({kind:'offline-replay',id:original.id,rounds:original.rounds,totals,windows,timers},null,2))
