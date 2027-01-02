// Build the exact portable kit and exercise all 20 cases with independent
// Node processes. This test binds only to IPv4 loopback.
import {execFileSync,spawn} from 'node:child_process'
import {once} from 'node:events'
import {createSocket} from 'node:dgram'
import {mkdirSync,mkdtempSync,copyFileSync,readFileSync} from 'node:fs'
import {fileURLToPath} from 'node:url'
import {join,resolve} from 'node:path'
import assert from 'node:assert/strict'

process.chdir(fileURLToPath(new URL('../',import.meta.url)))
const kit=resolve('_build/series')
mkdirSync(kit,{recursive:true})
execFileSync('moon',['build','loopback','--target','js','--release'])
copyFileSync('_build/js/release/build/loopback/loopback.js',join(kit,'peer.mjs'))
for(const name of ['series','series-plan','series-check','series-view','pair-results']){
  copyFileSync('scripts/'+name+'.mjs',join(kit,name+'.mjs'))
}
for(const name of ['scripts/radio.ps1','LICENSE','docs/SERIES.md']){
  copyFileSync(name,join(kit,name.split('/').at(-1)))
}
if(process.argv.includes('--build-only'))process.exit(0)
const {check}=await import('../_build/series/series-check.mjs')
const dir=mkdtempSync(resolve('_build/series-loop-'))
const local='127.0.0.1', id='MRB-looptest-00000000'
async function freePorts(){
  for(let i=0;i<12;i++){
    const a=createSocket('udp4'), b=createSocket('udp4')
    try{
      a.bind(0,local)
      await once(a,'listening')
      const port=a.address().port
      if(port===65535)continue
      b.bind(port+1,local)
      await once(b,'listening')
      return String(port)
    }catch(err){if(err.code!=='EADDRINUSE')throw err}
    finally{a.close();b.close()}
  }
  throw Error('No available loopback pair')
}
const port=await freePorts()
function start(role){
  const child=spawn(process.execPath,[join(kit,'series.mjs'),role,local,local,id,port],
    {cwd:dir,stdio:['ignore','pipe','inherit'],windowsHide:true})
  const done=once(child,'exit').then(([code])=>code)
  return {child,done}
}
const server=start('serve')
let client
const deadline=setTimeout(()=>{
  server.child.kill()
  client?.child.kill()
},180000)
try{
  const ready=await Promise.race([once(server.child.stdout,'data').then(([s])=>String(s)),server.done])
  assert.match(ready,/^READY /)
  server.child.stdout.resume()
  client=start('run')
  client.child.stdout.resume()
  assert.equal(await client.done,0)
  assert.equal(await server.done,0)
}finally{
  clearTimeout(deadline)
  for(const p of [client,server])if(p?.child.exitCode===null)p.child.kill()
}
const read=role=>JSON.parse(readFileSync(join(dir,id+'-'+role+'.json'),'utf8'))
const a=read('run'),b=read('serve')
const summary=check(a,b,true)
assert.equal(summary.rounds,12000)
assert.equal(summary.withheld,48)
assert.equal(summary.delays,96)
assert(summary.retries>=48)
assert(summary.groups.every(x=>x.compactBytes<x.standardBytes))
assert.throws(()=>check(a,b)) // no loopback report can count as a Wi-Fi trial
for(const mutate of [
  x=>{x.trials[0].trace[5].allocation[0]+=1},
  x=>{x.trials[0].trace[5].round++},
  x=>{x.trials[0].bytesSent++},
  x=>{x.trials[0].maxError=10},
  x=>{x.trials[0].compact=true},
  x=>{x.trials[4].trace[599].suppressed=0},
  x=>{x.trials.pop()},
  x=>{x.id='another-id'},
]){
  const bad=structuredClone(b)
  mutate(bad)
  assert.throws(()=>check(a,bad,true))
}
const rerun=spawn(process.execPath,[join(kit,'series.mjs'),'run',local,local,id,port],
  {cwd:dir,stdio:'ignore',windowsHide:true})
assert.notEqual((await once(rerun,'exit'))[0],0)
assert.deepEqual(read('run'),a)
console.log('20 paired loopback trials, 12000 updates per peer, all fault and negative checks passed')
