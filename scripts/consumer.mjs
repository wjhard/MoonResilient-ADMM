// Test precisely the files selected by the current MoonBit packaging rules.
import {execFileSync} from 'node:child_process'
import {mkdtempSync, mkdirSync,writeFileSync,readFileSync} from 'node:fs'
import {join} from 'node:path'
import {tmpdir} from 'node:os'
import {fileURLToPath} from 'node:url'
import assert from 'node:assert/strict'
const root=fileURLToPath(new URL('../',import.meta.url))
const work=mkdtempSync(join(tmpdir(),'admm-probe-'))
execFileSync('moon',['package'],{cwd:root,stdio:'inherit'})
const version=readFileSync(join(root,'moon.mod'),'utf8').match(/^version\s*=\s*"([^"]+)"/m)[1]
const zip=join(root,`_build/publish/wjhard-moonresilient-admm-${version}.zip`)
const extract=`
import sys,zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    assert 'moon.mod' in z.namelist() and 'engine.mbt' in z.namelist()
    for name in z.namelist():
        assert not name.startswith(('/', 'results/', 'dashboard/', 'bridge/', 'loopback/', 'benchmarks/', 'scripts/','crosscheck/'))
        assert '..' not in name and ':' not in name and chr(92) not in name
    z.extractall(sys.argv[2])
    print('Validated',len(z.namelist()),'archive entries')
`
const win=process.platform==='win32'
execFileSync(win?'py':'python3',[...(win?['-3']:[]),'-c',extract,zip,join(work,'lib')],{stdio:'inherit'})
mkdirSync(join(work,'consumer'))
writeFileSync(join(work,'moon.work'),'members = ["lib", "consumer"]\n')
writeFileSync(join(work,'consumer/moon.mod'),`name = "example/probe"\nimport { "wjhard/moonresilient-admm@${version}" }\n`)
writeFileSync(join(work,'consumer/moon.pkg'),'import { "wjhard/moonresilient-admm" @mr }\npkgtype(kind:"executable")\n')
writeFileSync(join(work,'consumer/main.mbt'),`fn main {
  let a : @mr.Node = {a:0.5,b:0.0,lo:0.0,hi:10.0,demand:4.0}
  let edges = try! @mr.ring(2)
  let engine = try! @mr.create([a,{..a,b:2.0}],edges)
  let f = try! engine.run(300)
  try! engine.redispatch([{..a,demand:6.0,hi:4.0},{..a,b:2.0,demand:6.0}])
  let g = try! engine.run(600)
  println(f.converged && (f.nodes[0].x-5.0).abs()<0.001 && f.balance<0.001 &&
    g.converged && (g.nodes[1].x-8.0).abs()<0.001)
}
`)
for(const target of ['wasm','js']){
  const actual=execFileSync('moon',['run','.','--target',target],{cwd:join(work,'consumer'),encoding:'utf8'})
  assert.equal(actual.trim(),'true')
  console.log(target,'external import and allocation passed')
}


