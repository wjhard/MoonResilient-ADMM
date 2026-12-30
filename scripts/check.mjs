import {execFileSync} from 'node:child_process'
import {fileURLToPath} from 'node:url'
import assert from 'node:assert/strict'
process.chdir(fileURLToPath(new URL('../',import.meta.url)))
const run=(cmd,...args)=>execFileSync(cmd,args,{stdio:'inherit'})
const moon=(...args)=>run('moon',...args)
moon('fmt','--check')
for(const target of ['wasm','js','wasm-gc','native']){
  for(const task of ['check','build','test'])moon(task,'--target',target)
}
for(const example of ['virtual_power_plant','edge_resource_allocation','industrial_iot','ev_charging','battery_storage','campus_power','cloud_quota','aerial_bandwidth']){
 const out=execFileSync('moon',['run','examples/'+example,'--target','js'],{encoding:'utf8',maxBuffer:1e7})
 const frames=out.trim().split(/\r?\n/).map(line=>JSON.parse(line))
 assert.equal(frames.length,600)
 assert(frames.at(-1).converged && frames.some(f=>f.mode!='Global'))
 console.log(example,frames.length,frames.at(-1).cost,frames.at(-1).balance)
}
run('node','scripts/compare.mjs','js','wasm','wasm-gc','native')
run('node','scripts/loopback.mjs')
run('node','scripts/udp.mjs')
run('node','scripts/consumer.mjs')
moon('coverage','analyze','--','-f','full_summary')

