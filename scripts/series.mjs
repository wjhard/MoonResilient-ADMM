// Node owns UDP I/O, clocks and recording. Price encoding, deduplication,
// fault schedule, backoff and all optimization steps are in MoonBit.
import { createSocket } from 'node:dgram'
import { once } from 'node:events'
import { isIPv4 } from 'node:net'
import { execFileSync } from 'node:child_process'
import { existsSync,writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import assert from 'node:assert/strict'
import { plan,quantile } from './series-plan.mjs'
import { seriesInit,seriesOffer,seriesReceive,seriesFault,udpResult,
  retryWait,retryTimeout,retrySample } from './peer.mjs'

const [role,local,remote,id,portArg] = process.argv.slice(2)
const tests=plan(id), serving=role==='serve'
assert(serving || role==='run')
const loop=local==='127.0.0.1' && remote===local
const privateIp=ip=>isIPv4(ip)&&/^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)/.test(ip)
assert(loop || (privateIp(local)&&privateIp(remote)&&local!==remote&&!portArg))
const port=loop?Number(portArg):43710
assert(Number.isInteger(port)&&port>=1024&&port<65535)
const prefix=id+'-'+role, output=prefix+'.json'
const network=loop?'loopback':'private-address pair'
const record={schema:1,id,role,network,node:process.version,started:new Date().toISOString(),
  wifiRouteCheckedBeforeAndAfter:false,trials:[]}
function verifyRoute(){
  if(loop)return
  const proof=execFileSync(process.env.MR_PWSH||'pwsh',['-NoLogo','-NoProfile','-File',
    fileURLToPath(new URL('radio.ps1',import.meta.url)),'-Role',role,'-LocalAddress',local,
    '-PeerAddress',remote,'-Experiment',id,'-CheckOnly'],{timeout:20000,encoding:'utf8',windowsHide:true})
  assert.equal(proof.trim(),'Wi-Fi route verified locally. No UDP packets sent.')
}
const save=(file,object)=>writeFileSync(file,JSON.stringify(object)+'\n',{flag:'wx'})
assert(!existsSync(output),'Result already exists')
verifyRoute()
save(prefix+'.start', {id,role,network,started:record.started})
const socket=createSocket('udp4')
let trial,index=-1,deadline,grace,retry,sendDelay,closed=false,previous=''
let finish,fail
const complete=new Promise((resolve,reject)=>{finish=resolve;fail=reject})
function arm(ms){
  clearTimeout(deadline)
  deadline=setTimeout(()=>fail(Error('Timeout at '+(trial?.experiment||'startup'))),ms)
}
function begin(i) {
  index=i
  const spec=tests[i]
  seriesInit(serving?1:0,spec.compact)
  previous=''
  trial={...spec,role,network,transport:'UDP',started:new Date().toISOString(),rounds:0,
    bytesSent:0,bytesReceived:0,shortSent:0,invalid:0,trace:[],
    ...(serving?{duplicates:0,suppressed:0,delayed:0}:{attempts:0,withheldResponses:0})}
  arm(180000)
}
function commit(){
  assert.equal(trial.rounds,600)
  trial.allocation=JSON.parse(udpResult())
  trial.maxError=Math.max(Math.abs(trial.allocation[0]-5),Math.abs(trial.allocation[1]-3))
  trial.success=trial.maxError<1e-9
  if(!serving){
    const times=trial.trace.map(row=>row.ms)
    trial.retries=trial.attempts-600
    trial.medianRoundMs=quantile(times,0.5)
    trial.p95RoundMs=quantile(times,0.95)
    trial.p99RoundMs=quantile(times,0.99)
    trial.finalTimeoutMs=retryWait()
  }
  trial.finished=new Date().toISOString()
  record.trials.push(trial)
  save(trial.experiment+'-'+role+'.partial.json',trial)
  console.log(trial.experiment,trial.profile,trial.compact?'compact':'standard',
    trial.rounds,'error',trial.maxError,'bytes',trial.bytesSent)
}
const tag=i=>'MR3/'+tests[i].experiment+'/'
function send(str){
  const packet=Buffer.from(tag(index)+str)
  assert(packet.length<=256)
  trial.bytesSent+=packet.length
  if(str.startsWith('='))trial.shortSent++
  socket.send(packet)
  return packet.length
}
const guarded=fn=>(...args)=>{if(!closed)try{fn(...args)}catch(e){fail(e)}}
function serve(packet){
  if(packet.length>256)return
  const data=packet.toString('utf8')
  if(index+1<tests.length && data.startsWith(tag(index+1)) && (!trial||trial.rounds===600)){
    if(trial)commit()
    begin(index+1)
  }
  if(!trial || !data.startsWith(tag(index)))return
  const request=data.slice(tag(index).length)
  const reply=seriesReceive(request)
  if(!reply){trial.invalid++;return}
  trial.bytesReceived+=packet.length
  if(request===previous) trial.duplicates++
  else {
    previous=request
    trial.rounds++
    trial.trace.push({round:trial.rounds,copies:0,suppressed:0,delayMs:0,
      rx:packet.length,tx:0,allocation:JSON.parse(udpResult())})
  }
  const row=trial.trace.at(-1)
  const action=seriesFault(trial.profile,trial.rounds,++row.copies)
  if(action<0){trial.suppressed++;row.suppressed++;return}
  const emit=()=>{
    row.tx+=send(reply)
    if(index===tests.length-1 && trial.rounds===600 && !grace){
      grace=setTimeout(guarded(()=>{commit();finish()}),8500)
    }
  }
  if(action>0){
    trial.delayed++
    row.delayMs=action
    sendDelay=setTimeout(guarded(emit),action)
  }else emit()
}
let pending
function offer(){
  const raw=seriesOffer()
  pending={raw,start:performance.now(),attempts:0,tx:0}
  attempt()
}
function attempt(){
  if (pending.attempts===8)throw Error('No reply after eight attempts at round '+(trial.rounds+1))
  if(pending.attempts)retryTimeout()
  pending.attempts++
  trial.attempts++
  pending.tx+=send(pending.raw)
  retry=setTimeout(guarded(attempt),retryWait())
}
function accept(packet){
  if(packet.length>256 || !pending)return
  const data=packet.toString('utf8'), header=tag(index)
  if(!data.startsWith(header)||!seriesReceive(data.slice(header.length))){trial.invalid++;return}
  clearTimeout(retry)
  const ms=performance.now()-pending.start
  if(pending.attempts===1)retrySample(ms)
  trial.bytesReceived+=packet.length
  trial.rounds++
  trial.trace.push({round:trial.rounds,ms,attempts:pending.attempts,tx:pending.tx,
    rx:packet.length,allocation:JSON.parse(udpResult())})
  pending=null
  if(trial.rounds===600){
    commit()
    if(index===tests.length-1){finish();return}
    begin(index+1)
  }
  offer()
}
try{
  socket.bind(serving?port+1:port,local)
  await once(socket,'listening')
  socket.connect(serving?port:port+1,remote)
  await once(socket,'connect')
  socket.on('error',fail)
  socket.on('message',guarded(serving?serve:accept))
  process.once('SIGINT',()=>fail(Error('Interrupted by operator')))
  if(serving){
    arm(600000) // no trial starts until the first request
    console.log('READY',id,'waiting for A (10 min). Do not close this window.')
  }else{
    begin(0)
    offer()
  }
  await complete
  closed=true
  clearTimeout(deadline)
  verifyRoute()
  record.wifiRouteCheckedBeforeAndAfter=!loop
  record.finished=new Date().toISOString()
  record.success=record.trials.length===tests.length && record.trials.every(x=>x.success)
  save(output,record)
  console.log('Recorded',output,record.trials.length,'trials')
  if(!record.success)process.exitCode=1
}catch(error){
  save(prefix+'.failure.json',{...record,error:String(error),active:trial})
  throw error
}finally{
  closed=true
  for(const timer of [deadline,grace,retry,sendDelay])clearTimeout(timer)
  socket.close()
}
