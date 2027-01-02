// Independent checks run offline. No optimum is sent over the wire.
import assert from 'node:assert/strict'
import { readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { resolve } from 'node:path'
import { createHash } from 'node:crypto'
import * as hub from './peer.mjs?hub'
import * as leaves from './peer.mjs?leaves'
import * as oldA from './peer.mjs?oldA'
import * as oldB from './peer.mjs?oldB'

const sum=xs=>xs.reduce((x,y)=>x+y,0)
const quantile=(xs,p)=>[...xs].sort((a,b)=>a-b)[Math.ceil(xs.length*p)-1]
const b64=v=>Buffer.from(v).toString('base64')
const count=(n,min=0)=>assert(Number.isSafeInteger(n)&&n>=min)
function optimum(s){
  const supply=price=>Array.from({length:s.n},(_,i)=>Math.max(0,Math.min(i?10:s.cap,price-2*i)))
  let lo=0,hi=100
  for(let i=0;i<100;i++){
    const mid=(lo+hi)/2
    if(sum(supply(mid))<s.demand)lo=mid
    else hi=mid
  }
  return supply(hi)
}
function injected(profile,t){
  if(profile==='early'){
    if(t===15)return 3
    if([5,30,600].includes(t))return 1
  }
  if(profile==='burst'&&[200,400].includes(t))return 3
  return 0
}
function checkMeta(doc,role,loop,plan){
  assert.equal(doc.schema,7)
  assert.equal(doc.role,role)
  assert.equal(doc.loop,loop)
  assert.equal(doc.before,!loop)
  assert.equal(doc.after,!loop)
  assert.deepEqual(doc.plan,plan)
  assert(doc.rows.length>0 && doc.rows.length<=sum(plan.map(s=>s.limit)))
  assert(doc.checkpoints.length>0)
  for(const item of doc.checkpoints){
    count(item.rss,1)
    assert(Number.isFinite(item.at)&&item.at>=doc.initial.at&&item.at<=doc.final.at)
  }
  for(const f of doc.rejected){
    count(f.after);count(f.size)
    assert(f.after<=doc.rows.length&&['size','previous-response','out-of-order-or-invalid'].includes(f.reason))
  }
  return {rejected:doc.rejected.length,peakSampledRSS:Math.max(...doc.checkpoints.map(s=>s.rss),doc.initial.rss,doc.final.rss),
    cpuMs:(doc.final.cpu.user+doc.final.cpu.system-doc.initial.cpu.user-doc.initial.cpu.system)/1000,
    elapsedMs:doc.final.at-doc.initial.at}
}
export function audit(a,b,loop=false){
  const plan=JSON.parse(hub.pilotPlan())
  assert.match(a.id,/^MR7-\d{8}-[a-f0-9]{8}$/)
  assert.equal(a.id,b.id)
  const resources=[checkMeta(a,'run',loop,plan),checkMeta(b,'serve',loop,plan)]
  assert.equal(a.rows.length,b.rows.length)
  const token=parseInt(a.id.slice(-8),16)|0
  hub.pilotStart(0,a.id,token)
  leaves.pilotStart(1,a.id,token)
  const stages=[],gaps=[],errors=[],groups=[]
  let index=0,tx=0,rx=0,delayed=0,withheld=0,retries=0
  for(const [slot,s] of plan.entries()){
    const target=optimum(s)
    let payload=0,first40=0,attempts=0,planned=0,stable=1,lastError=Infinity,excess=0
    let quiet=0,cleanBytes=0,clean40=0,final
    const times=[]
    hub.pilotClock(s.mode)
    oldA.udpInit(0);oldB.udpInit(1)
    for(let t=1;t<=s.limit;t++){
      const x=a.rows[index],y=b.rows[index++]
      assert(x&&y,'Missing rows in stage '+slot)
      const req=hub.pilotOffer()
      assert.equal(leaves.pilotRead(req),1)
      const rep=leaves.pilotReply()
      assert.equal(hub.pilotRead(rep),1)
      if(y.copies>1){
        assert.equal(leaves.pilotRead(req),2)
        assert.deepEqual(leaves.pilotReply(),rep)
      }
      const trace=JSON.parse(hub.pilotTrace())
      assert.deepEqual(JSON.parse(leaves.pilotTrace()),trace)
      assert.equal(trace.slot,slot);assert.equal(trace.round,t)
      for(const row of [x,y]){
        assert.equal(row.request,b64(req))
        assert.equal(row.response,b64(rep))
        for(const [k,v] of Object.entries(trace))assert.deepEqual(row[k],v)
      }
      if(!s.event&&t<=600){
        const raw=oldA.udpOffer(),answer=oldB.udpReceive(raw)
        assert(answer&&oldA.udpReceive(answer))
        assert.deepEqual(trace.x,JSON.parse(oldA.udpResult()))
        if(s.mode==='text'){
          const tag='MR3/'+a.id+'-'+String(slot+1).padStart(2,'0')+'/'
          assert.equal(Buffer.from(req).toString(),tag+raw)
          assert.equal(Buffer.from(rep).toString(),tag+answer)
        }
      }
      lastError=Math.max(...trace.x.map((v,k)=>Math.abs(v-target[k])))
      if(lastError>=1e-9)stable=t+1
      quiet=Math.max(trace.primal,trace.dual,trace.balance)<1e-10?quiet+1:0
      assert.equal(trace.done,s.event?quiet>=5:t===s.limit)
      const dropped=injected(s.profile,t)
      const delay=s.profile==='early'&&t===25?60:0
      assert.equal(y.withheld,dropped);assert.equal(y.delayed,delay)
      count(y.copies,1);count(y.replies,1)
      assert.equal(y.copies,y.replies+dropped)
      assert(x.waits.length>=y.copies&&x.waits.length<=8)
      assert(Number.isFinite(x.ms)&&x.ms>=0)
      for(const [j,w] of x.waits.entries()){
        if(j)hub.pilotTimeout()
        assert.equal(w,hub.retryWait())
      }
      if(x.waits.length===1)hub.pilotSample(x.ms)
      const retried=x.waits.length-1,wait=sum(x.waits.slice(0,-1))
      assert(x.ms>=wait-3*retried)
      if(dropped||retried||delay){
        gaps.push({slot:slot+1,profile:s.profile,mode:s.mode,round:t,ms:x.ms,wait,dropped,delay,
          attempts:x.waits.length,accepted:y.copies,replies:y.replies})
      }
      const cost=req.length*x.waits.length+rep.length*y.replies
      tx+=req.length*x.waits.length;rx+=rep.length*y.replies
      payload+=cost;cleanBytes+=req.length+rep.length
      if(t<=40){first40+=cost;clean40+=req.length+rep.length}
      planned+=dropped;attempts+=retried;excess+=retried-dropped
      withheld+=dropped;retries+=retried;delayed+=Number(delay>0)
      times.push(x.ms)
      final=x.x
      if(trace.done)break
    }
    if(lastError>=1e-9)errors.push({slot,lastError})
    stages.push({stage:slot+1,profile:s.profile,mode:s.mode,n:s.n,demand:s.demand,cap:s.cap,
      rounds:times.length,stable,lastError,allocation:final.join('/'),payload,first40,cleanBytes,clean40,
      retries:attempts,withheld:planned,extra:excess,p50:quantile(times,.5),p95:quantile(times,.95),
      p99:quantile(times,.99),max:Math.max(...times),elapsed:sum(times)})
  }
  assert.equal(index,a.rows.length)
  assert.equal(hub.pilotOffer().length,0)
  assert.deepEqual(a.totals,{bytes:tx,retries,withheld:0,delayed:0})
  assert.deepEqual(b.totals,{bytes:rx,retries:0,withheld,delayed})
  assert.equal(withheld,96);assert.equal(delayed,8)
  assert.deepEqual(errors,[],'Allocation threshold 1e-9 violated')
  for(const mode of ['text','binary','lan','guard']){
    const rows=stages.filter(s=>s.stage<=24&&s.mode===mode)
    const total=k=>sum(rows.map(r=>r[k]))
    const all=a.rows.filter(x=>x.slot<24&&plan[x.slot].mode===mode).map(x=>x.ms)
    const bursts=gaps.filter(g=>g.mode===mode&&g.dropped===3).map(g=>g.ms)
    groups.push({mode,rounds:total('rounds'),bytes:total('payload'),first40:total('first40'),
      noRetryBytes:total('cleanBytes'),noRetry40:total('clean40'),extra:total('extra'),
      p95:quantile(all,.95),p99:quantile(all,.99),burstMedian:quantile(bursts,.5),burstMax:Math.max(...bursts)})
  }
  const [text,base]=groups
  const eligible=groups.slice(2).filter(g=>g.extra<=base.extra&&g.p99<=base.p99&&g.burstMedian<base.burstMedian)
  const advice=eligible.sort((a,b)=>a.burstMedian-b.burstMedian)[0]?.mode??'binary'
  return {id:a.id,loop,rounds:index,matched:true,withheld,delayed,retries,resources,
    advice,groups,saving:1-base.bytes/text.bytes,first40Saving:1-base.first40/text.first40,stages,gaps}
}

if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const [left,right,option]=process.argv.slice(2)
  assert(left&&right&&(!option||option==='--loopback'))
  const raw=[left,right].map(f=>readFileSync(f))
  const result=audit(...raw.map(v=>JSON.parse(v)),option==='--loopback')
  result.inputSHA256=raw.map(v=>createHash('sha256').update(v).digest('hex'))
  const output=(ext,s)=>writeFileSync(result.id+ext,s,{flag:'wx'})
  const table=rows=>[Object.keys(rows[0]).join(','),...rows.map(r=>Object.values(r).join(','))].join('\n')+'\n'
  output('-audit.json',JSON.stringify(result,null,2)+'\n')
  for(const name of ['stages','gaps','groups'])output('-'+name+'.csv',table(result[name]))
  const {stages,gaps,...summary}=result
  console.log(JSON.stringify(summary,null,2))
}
