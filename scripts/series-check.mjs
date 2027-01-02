// Offline verification. Recompute the accepted price trajectory, wire sizes
// and counters; never infer physical packet loss from application counters.
import assert from 'node:assert/strict'
import {readFileSync, writeFileSync} from 'node:fs'
import {createHash} from 'node:crypto'
import {fileURLToPath} from 'node:url'
import {resolve} from 'node:path'
import {plan,quantile} from './series-plan.mjs'
import * as left from './peer.mjs?left'
import * as right from './peer.mjs?right'
import * as originalA from './peer.mjs?standardA'
import * as originalB from './peer.mjs?standardB'

const sum=(rows,k)=>rows.reduce((n,r)=>n+r[k],0)
const integer=(n,min=0)=>assert(Number.isSafeInteger(n)&&n>=min)
const errorOf=xs=>Math.max(Math.abs(xs[0]-5),Math.abs(xs[1]-3))
const mean=xs=>xs.reduce((a,b)=>a+b,0)/xs.length
function countFault(profile,t){
  if(profile==='loss' && t%100===0)return 1
  if(profile==='burst' && (t===200||t===400))return 3
  return 0
}
function checkTrial(a,b,spec,network){
  for(const [side,role] of [[a,'run'],[b,'serve']]){
    for(const [key,value] of Object.entries({...spec,role,network,transport:'UDP',success:true,rounds:600}))
      assert.equal(side[key],value,spec.experiment+' '+key)
    assert.equal(side.trace.length,600)
    assert.deepEqual(side.allocation,side.trace.at(-1).allocation)
    assert.equal(side.maxError,errorOf(side.allocation))
    assert(side.maxError<1e-9)
    integer(side.invalid)
  }
  left.seriesInit(0,spec.compact)
  right.seriesInit(1,spec.compact)
  originalA.udpInit(0)
  originalB.udpInit(1)
  let requests=0,responses=0,advertisedA=0,advertisedB=0,stableAt=1
  let recovery=[]
  const size=x=>Buffer.byteLength('MR3/'+spec.experiment+'/'+x)
  for(let t=1;t<=600;t++){
    const x=a.trace[t-1],y=b.trace[t-1]
    assert.equal(x.round,t)
    assert.equal(y.round,t)
    integer(x.attempts,1)
    assert(x.attempts<=8)
    integer(y.copies,1)
    assert(Number.isFinite(x.ms)&&x.ms>=0)
    assert.equal(y.suppressed,countFault(spec.profile,t))
    assert.equal(y.delayMs,spec.profile==='delay' && t%25===0?60:0)
    assert(y.copies>y.suppressed)
    assert(x.attempts>y.suppressed)
    const req=left.seriesOffer(),resp=right.seriesReceive(req)
    assert(resp && left.seriesReceive(resp))
    const raw=originalB.udpReceive(originalA.udpOffer())
    assert(raw && originalA.udpReceive(raw))
    const ref=JSON.parse(originalA.udpResult())
    for(const value of [x.allocation,y.allocation,JSON.parse(left.udpResult()),JSON.parse(right.udpResult())])
      assert.deepEqual(value,ref,'Allocation mismatch at '+spec.experiment+' round '+t)
    assert.equal(x.tx,size(req)*x.attempts)
    assert.equal(x.rx,size(resp))
    assert.equal(y.rx,size(req))
    assert.equal(y.tx,size(resp)*(y.copies-y.suppressed))
    if(req.startsWith('='))advertisedA+=x.attempts
    if(resp.startsWith('='))advertisedB+=y.copies-y.suppressed
    requests+=y.rx*y.copies
    responses+=y.tx
    if(y.suppressed)recovery.push({round:t,ms:x.ms,withheld:y.suppressed,attempts:x.attempts})
    if(errorOf(ref)>=1e-9)stableAt=t+1
  }
  assert.equal(a.withheldResponses,0)
  assert.equal(a.attempts,sum(a.trace,'attempts'))
  assert.equal(a.retries,a.attempts-600)
  assert.equal(a.bytesSent,sum(a.trace,'tx'))
  assert.equal(a.bytesReceived,sum(a.trace,'rx'))
  assert.equal(b.bytesReceived,requests)
  assert.equal(b.bytesSent,responses)
  assert.equal(b.duplicates,sum(b.trace,'copies')-600)
  assert.equal(b.suppressed,sum(b.trace,'suppressed'))
  assert.equal(b.delayed,b.trace.filter(y=>y.delayMs>0).length)
  assert.equal(a.shortSent,advertisedA)
  assert.equal(b.shortSent,advertisedB)
  const times=a.trace.map(x=>x.ms)
  for(const [p,name] of [[0.5,'medianRoundMs'],[0.95,'p95RoundMs'],[0.99,'p99RoundMs']])
    assert.equal(a[name],quantile(times,p))
  return {...spec,rounds:600,stableAt,bytes:a.bytesSent+b.bytesSent,retries:a.retries,
    duplicates:b.duplicates,suppressed:b.suppressed,delayed:b.delayed,
    aSentMinusBReceived:a.bytesSent-b.bytesReceived,bSentMinusAReceived:b.bytesSent-a.bytesReceived,
    ignoredA:a.invalid,ignoredB:b.invalid,shortSent:a.shortSent+b.shortSent,
    medianMs:a.medianRoundMs,p95Ms:a.p95RoundMs,p99Ms:a.p99RoundMs,
    maxMs:Math.max(...times),timeMs:sum(a.trace,'ms'),recovery}
}

export function check(a,b,loop=false){
  const network=loop?'loopback':'private-address pair'
  const specs=plan(a.id)
  for(const [record,role] of [[a,'run'],[b,'serve']]){
    assert.equal(record.schema,1)
    assert.equal(record.role,role)
    assert.equal(record.id,a.id)
    assert.equal(record.network,network)
    assert.equal(record.success,true)
    assert.equal(record.wifiRouteCheckedBeforeAndAfter,!loop)
    assert.equal(record.trials.length,specs.length)
  }
  const trials=specs.map((s,i)=>checkTrial(a.trials[i],b.trials[i],s,network))
  const groups=[]
  for(const profile of ['clean','delay','loss','burst']){
    const group=trials.filter(t=>t.profile===profile)
    const bytes=[false,true].map(mode=>sum(group.filter(t=>t.compact===mode),'bytes'))
    const byPair=[]
    for(const pair of new Set(group.map(t=>t.pair))){
      const standard=group.find(t=>t.pair===pair&&!t.compact)
      const compact=group.find(t=>t.pair===pair&&t.compact)
      byPair.push({pair,saving:1-compact.bytes/standard.bytes,
        deltaP95Ms:compact.p95Ms-standard.p95Ms,deltaTimeMs:compact.timeMs-standard.timeMs})
    }
    groups.push({profile,byPair,standardBytes:bytes[0],compactBytes:bytes[1],
      saving:1-bytes[1]/bytes[0],meanDeltaP95Ms:mean(byPair.map(x=>x.deltaP95Ms))})
  }
  return {id:a.id,network,routeChecks:!loop,matched:true,rounds:sum(trials,'rounds'),
    trials,groups,retries:sum(trials,'retries'),withheld:sum(trials,'suppressed'),
    delays:sum(trials,'delayed'),payloadBytes:sum(trials,'bytes'),
    matchingByteCounts:trials.filter(t=>!t.aSentMinusBReceived&&!t.bSentMinusAReceived).length}
}

if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const [a,b,opt]=process.argv.slice(2)
  assert(a && b && (opt===undefined||opt==='--loopback'))
  const files=[a,b].map(f=>readFileSync(f))
  const summary=check(...files.map(f=>JSON.parse(f.toString('utf8').replace(/^\uFEFF/,''))),opt==='--loopback')
  summary.inputSHA256=files.map(f=>createHash('sha256').update(f).digest('hex'))
  const keys=Object.keys(summary.trials[0]).filter(k=>k!=='recovery')
  const rows=[keys.join(','),...summary.trials.map(t=>keys.map(k=>t[k]).join(','))]
  writeFileSync(summary.id+'-audit.json',JSON.stringify(summary,null,2)+'\n',{flag:'wx'})
  writeFileSync(summary.id+'-trials.csv',rows.join('\n')+'\n',{flag:'wx'})
  console.log(JSON.stringify({...summary,trials:summary.trials.length},null,2))
}
