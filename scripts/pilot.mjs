// One connected UDP socket per host. Prices, stage transitions, convergence,
// wire validation, fault decisions and retry policy are compiled MoonBit.
import { createSocket } from 'node:dgram'
import { once } from 'node:events'
import { isIPv4 } from 'node:net'
import { execFileSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import { writeFileSync, copyFileSync, existsSync } from 'node:fs'
import assert from 'node:assert/strict'
import * as m from './peer.mjs'

const [role,local,peer,id,portArg]=process.argv.slice(2)
const loop=local==='127.0.0.1' && peer===local
const privateIP=x=>isIPv4(x)&&/^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.)/.test(x)
assert(/^(run|serve)$/.test(role)&&/^MR7-\d{8}-[a-f0-9]{8}$/.test(id))
assert(loop || (!portArg && privateIP(local)&&privateIP(peer)&&local!==peer))
const port=loop?Number(portArg):43710
assert(Number.isInteger(port)&&port>=1024&&port<=65534)
const server=role==='serve', prefix=id+'-'+role
const path=name=>fileURLToPath(new URL(name,import.meta.url))
function route(){
  if(loop)return
  const proof=execFileSync(process.env.MR_PWSH||'pwsh',['-NoProfile','-NoLogo','-File',
    path('radio.ps1'),'-Role',role,'-LocalAddress',local,'-PeerAddress',peer,
    '-Experiment',id,'-CheckOnly'],{encoding:'utf8',timeout:25000,windowsHide:true})
  assert.equal(proof.trim(),'Wi-Fi route verified locally. No UDP packets sent.')
}
const save=(suffix,data)=>writeFileSync(prefix+suffix,JSON.stringify(data)+'\n',{flag:'wx'})
const plan=JSON.parse(m.pilotPlan())
const now=()=>new Date().toISOString()
const stats=()=>({rss:process.memoryUsage.rss(),cpu:process.cpuUsage(),at:performance.now()})
const doc={schema:7,id,role,loop,plan,node:process.version,started:now(),before:false,
  after:false,rows:[],rejected:[],checkpoints:[],initial:stats()}
assert(!existsSync(prefix+'.json')&&!existsSync(prefix+'.start'),'Use a fresh experiment ID')
route()
doc.before=!loop
save('.start',{id,role,loop,started:doc.started})
if(!server)copyFileSync(path('pilot.html'),'monitor.html',1)
m.pilotStart(+server,id,parseInt(id.slice(-8),16)|0)
const socket=createSocket('udp4')
const {promise,resolve,reject}=Promise.withResolvers()
let pending=null, timer,deadline,grace,next,closed=false,lastSent,lastIncoming,checkpoint=0
const delays=new Set(), recent=[], totals={bytes:0,retries:0,withheld:0,delayed:0}
const safely=fn=>(...args)=>{if(!closed)try{fn(...args)}catch(e){reject(e)}}
function arm(limit){
  clearTimeout(deadline)
  deadline=setTimeout(()=>reject(Error('Idle deadline after '+doc.rows.length+' commits')),limit)
}
function send(bytes){
  totals.bytes+=bytes.length
  socket.send(bytes)
}
const b64=data=>Buffer.from(data).toString('base64')
function rejectFrame(packet,reason){
  if(doc.rejected.length>=1000)throw Error('Too many rejected datagrams')
  doc.rejected.push({after:doc.rows.length,reason,size:packet.length,ms:performance.now()-doc.initial.at})
}
function record(row){
  doc.rows.push(row)
  arm(30000)
  if(!server){
    recent.push([row.round,row.ms,row.primal,row.dual,row.waits.length])
    if(recent.length>120)recent.shift()
    if(row.done||row.round===1||row.round%20===0){
      writeFileSync('progress.js','window.progress='+JSON.stringify({id,loop,stage:plan[row.slot],
        row,count:doc.rows.length,total:plan.length,totals,recent,rto:m.retryWait(),rejected:doc.rejected.length})+'\n')
    }
  }
  if(row.done || row.round%1000===0){
    doc.checkpoints.push({...stats(),slot:row.slot,round:row.round})
    console.log('SAMPLE',row.slot+1,plan[row.slot].profile,plan[row.slot].mode,row.round,doc.rows.length)
  }
}
// The previous B row can still change on a duplicate. Freeze a stage
// only after receiving the first valid request for the next stage.
function checkpointStage(){
  const last=doc.rows.at(-1)
  if(!last?.done || checkpoint===doc.rows.length)return
  save('-'+(last.slot+1)+'.partial.json',doc.rows.slice(checkpoint))
  checkpoint=doc.rows.length
}
function serve(packet){
  const status=m.pilotRead(packet)
  if(!status)return rejectFrame(packet,'out-of-order-or-invalid')
  if(status===1){
    checkpointStage()
    lastSent=Buffer.from(m.pilotReply())
    record({...JSON.parse(m.pilotTrace()),request:b64(packet),response:b64(lastSent),
      copies:0,withheld:0,delayed:0,replies:0})
  }
  const row=doc.rows.at(-1), reply=lastSent
  const action=m.pilotFault(plan[row.slot].profile,row.round,++row.copies)
  if(action<0){row.withheld++;totals.withheld++;return}
  const emit=()=>{
    send(reply)
    row.replies++
    if(row.done&&row.slot===plan.length-1&&!grace)grace=setTimeout(resolve,8500)
  }
  if(action>0){
    totals.delayed++;row.delayed=action
    const token=setTimeout(safely(()=>{delays.delete(token);emit()}),action)
    delays.add(token)
  }else emit()
}
function attempt(){
  if(pending.waits.length>=8)throw Error('Eight unsuccessful attempts at commit '+(doc.rows.length+1))
  if(pending.waits.length){m.pilotTimeout();totals.retries++}
  const wait=m.retryWait()
  pending.waits.push(wait)
  send(pending.bytes)
  timer=setTimeout(safely(attempt),wait)
}
function offer(){
  const bytes=Buffer.from(m.pilotOffer())
  assert(bytes.length>0)
  pending={bytes,start:performance.now(),waits:[]}
  attempt()
}
function receive(packet){
  if(!pending||m.pilotRead(packet)!==1){
    const duplicate=lastIncoming?.equals(packet)
    return rejectFrame(packet,duplicate?'previous-response':'out-of-order-or-invalid')
  }
  clearTimeout(timer)
  const ms=performance.now()-pending.start
  if(pending.waits.length===1)m.pilotSample(ms)
  const row={...JSON.parse(m.pilotTrace()),request:b64(pending.bytes),response:b64(packet),ms,waits:pending.waits}
  pending=null
  lastIncoming=packet
  record(row)
  if(row.done){
    checkpointStage()
    if(row.slot===plan.length-1){resolve();return}
    m.pilotClock(plan[row.slot+1].mode)
    // Hold the settled allocation without polling during the scripted idle gap.
    if(plan[row.slot+1].event){next=setTimeout(safely(offer),250);return}
  }
  offer()
}
try{
  socket.bind(port+Number(server),local)
  await once(socket,'listening')
  socket.connect(port+Number(!server),peer)
  await once(socket,'connect')
  socket.on('error',reject)
  socket.on('message',safely(packet=>{
    if(packet.length>256 || !packet.length)return rejectFrame(packet,'size')
    if(server)serve(packet)
    else receive(packet)
  }))
  process.once('SIGINT',()=>reject(Error('Interrupted')))
  if(server){
    arm(1800000)
    console.log('READY',id,'waiting up to 30 minutes')
  }else{
    arm(30000)
    m.pilotClock(plan[0].mode)
    offer()
  }
  await promise
  closed=true
  clearTimeout(deadline)
  checkpointStage()
  doc.final=stats()
  route()
  doc.after=!loop
  doc.finished=now()
  doc.totals=totals
  save('.json',doc)
  console.log('Recorded',prefix+'.json',doc.rows.length)
}catch(e){
  save('.failure.json',{...doc,totals,error:String(e)})
  throw e
}finally{
  closed=true
  for(const t of [timer,deadline,grace,next,...delays])clearTimeout(t)
  socket.close()
}
