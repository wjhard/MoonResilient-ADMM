import {execFileSync} from 'node:child_process'
import {fileURLToPath} from 'node:url'
import {mkdirSync,writeFileSync,appendFileSync,copyFileSync} from 'node:fs'
import {cpus} from 'node:os'
import assert from 'node:assert/strict'
process.chdir(fileURLToPath(new URL('../',import.meta.url)))
// The 0.1 suite owns results/raw. This checkout writes paired results separately.
if(!process.argv.includes('--legacy-layout')){
  console.log('Using 0.3 resilience experiments. Pass --legacy-layout only in a disposable checkout.')
  await import('./resilience.mjs')
  process.exit(0)
}
for(const dir of ['raw','figures','summary','logs']) mkdirSync('results/'+dir,{recursive:true})
const moon=(...args)=>execFileSync('moon',args,{encoding:'utf8',maxBuffer:64*1024*1024})
moon('build','benchmarks','--target','js','--release')
const js='_build/js/release/build/benchmarks/benchmarks'
copyFileSync(js+'.js',js+'.mjs')
const b=await import('../'+js+'.mjs')
const ticks=600,methods=['ADMM','ET','Adaptive']
const base=['ideal','mild','severe','burst','delay','outage','partition','recovery','anomaly','chain','hub']
const jobs=base.map(profile=>[profile,6,.02,30])
for(const n of [5,10,20,50,100]) jobs.push(['scale',n,.02,5])
for(const level of [0,.002,.01,.05,.2]) jobs.push(['mild',6,level,30])
const log={started:new Date(),node:process.version,platform:process.platform,cpu:cpus()[0].model,moon:moon('version').trim(),ticks,methods,jobs,command:'node scripts/run.mjs',seed:'1009 + 7919 * index'}
const raw='results/raw/trials.jsonl'
writeFileSync(raw,'')
const traces=[]
function run(profile,method,n,seed,level,record=false){
 b.start(profile,method,n,seed,level)
 const t0=performance.now()
 for(let i=1;i<=ticks;i++){
   b.advance(i)
   if(record) {
     const {step,mode,cost,balance,primal,dual,quality,unmet,sent,received}=JSON.parse(b.trace())
     traces.push({profile,method:methods[method],step,mode,cost,balance,primal,dual,quality,unmet,sent,received})
   }
 }
 const ms=performance.now()-t0
 const obj=JSON.parse(b.result())
 assert(obj.reference.kkt<1e-7 && obj.box===0 && obj.frame.step===ticks)
 return {profile,method:methods[method],n,seed,threshold:level,ms,rss:process.memoryUsage().rss,...obj}
}
for(let m=0;m<3;m++) run('mild',m,6,91,.02)
let count=0
for(const [profile,n,level,reps] of jobs) {
 for(let index=0;index<reps;index++){
   const seed=1009+7919*index
   for(let j=0;j<3;j++){
     const m=(j+index)%3
     const row=run(profile,m,n,seed,level)
     if(index===0 && level===.02 && n===6) {
       const replay=run(profile,m,n,seed,level,true)
       assert.deepEqual(replay.frame,row.frame)
     }
     appendFileSync(raw,JSON.stringify(row)+'\n');count++
   }
 }
 console.log(profile,n,level,count)
}
writeFileSync('results/raw/traces.jsonl',traces.map(t=>JSON.stringify(t)).join('\n')+'\n')
for(const name of ['virtual_power_plant','edge_resource_allocation','industrial_iot']){
 const data=moon('run','examples/'+name,'--target','js','--release').trim()
 const frames=data.split(/\r?\n/).map(s=>JSON.parse(s))
 assert.equal(frames.length,600)
 assert(frames.at(-1).converged)
 writeFileSync('results/raw/'+name+'.jsonl',data+'\n')
}
writeFileSync('results/logs/run.json',JSON.stringify({...log,finished:new Date(),count,maxRSSKiB:process.resourceUsage().maxRSS},null,2)+'\n')

