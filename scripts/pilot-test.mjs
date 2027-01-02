import { execFileSync, spawn } from 'node:child_process'
import { once } from 'node:events'
import { createSocket } from 'node:dgram'
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { resolve, join } from 'node:path'
import assert from 'node:assert/strict'
process.chdir(fileURLToPath(new URL('../',import.meta.url)))
const kit=resolve('_build/pilot')
mkdirSync(kit,{recursive:true})
execFileSync('moon',['build','loopback','--target','js','--release'],{stdio:'inherit'})
copyFileSync('_build/js/release/build/loopback/loopback.js',join(kit,'peer.mjs'))
for(const file of ['scripts/pilot.mjs','scripts/pilot.html','scripts/pilot-check.mjs','scripts/pilot-replay.mjs',
  'scripts/pilot-report.mjs','scripts/series-check.mjs','scripts/series-plan.mjs','scripts/radio.ps1','docs/PILOT.md','LICENSE']){
  copyFileSync(file,join(kit,file.split('/').at(-1)))
}
if(process.argv.includes('--build-only'))process.exit(0)
const work=mkdtempSync(resolve('_build/pilot-loop-'))
const local='127.0.0.1',id='MR7-20000101-e3d1c5b4'
async function freePorts(){
  for(let n=0;n<12;n++){
    const a=createSocket('udp4'),b=createSocket('udp4')
    try{
      a.bind(0,local)
      await once(a,'listening')
      const port=a.address().port
      if(port===65535)continue
      b.bind(port+1,local)
      await once(b,'listening')
      return String(port)
    }catch(e){if(e.code!=='EADDRINUSE')throw e}
    finally{a.close();b.close()}
  }
  throw Error('No loopback port pair')
}
const port=await freePorts()
console.log('OUTPUT',work)
function start(role){
  const child=spawn(process.execPath,[join(kit,'pilot.mjs'),role,local,local,id,port],
    {cwd:work,windowsHide:true,stdio:['ignore','pipe','inherit']})
  return {child,done:once(child,'exit').then(([code])=>code)}
}
const b=start('serve')
let a
const deadline=setTimeout(()=>{b.child.kill();a?.child.kill()},150000)
try{
  const ready=await Promise.race([once(b.child.stdout,'data').then(([data])=>String(data)),b.done])
  assert.match(ready,/^READY /)
  b.child.stdout.resume()
  a=start('run')
  a.child.stdout.pipe(process.stdout,{end:false})
  assert.equal(await a.done,0)
  assert.equal(await b.done,0)
}finally{
  clearTimeout(deadline)
  for(const p of [a,b])if(p?.child.exitCode===null)p.child.kill()
}
const read=role=>JSON.parse(readFileSync(join(work,id+'-'+role+'.json'),'utf8'))
const left=read('run'),right=read('serve')
assert.equal(left.rows.length,24800)
assert.equal(right.rows.length,left.rows.length)
console.log('Paired rows',left.rows.length)
const {audit}=await import('../_build/pilot/pilot-check.mjs')
const result=audit(left,right,true)
assert.equal(result.stages.length,32)
assert.equal(result.stages.at(-1).rounds,10000)
assert(result.first40Saving>.7&&result.saving>.65)
assert.throws(()=>audit(left,right))
const raw=[id+'-run.json',id+'-serve.json','--loopback']
for(const script of ['pilot-check','pilot-report']){
  execFileSync(process.execPath,[join(kit,script+'.mjs'),...raw],{cwd:work})
}
assert(readFileSync(join(work,id+'-report.html'),'utf8').includes('本机回环'))
const current=JSON.parse(readFileSync(join(work,id+'-audit.json'),'utf8'))
assert.deepEqual(current.groups,result.groups)
for(const corrupt of [
  d=>{d.rows[1].response=d.rows[2].response},
  d=>{d.rows[6].x[0]+=0.2},
  d=>{d.rows[5].withheld++},
  d=>{d.rows[0].copies++},
  d=>{d.rows[0].slot=2},
  d=>{d.plan[0].mode='guard'},
  d=>{d.rows.pop()},
  d=>{d.role='run'},
]){
  const bad=structuredClone(right)
  corrupt(bad)
  assert.throws(()=>audit(left,bad,true))
}
console.log('Pilot OK: paired replay, 32 stages, original trajectory, KKT and negative tests')
