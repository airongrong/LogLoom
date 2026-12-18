import { project } from '../dist/trace.mjs'
import { readFileSync } from 'node:fs'
import { strict as assert } from 'node:assert'
import { spawnSync } from 'node:child_process'
const sample = readFileSync('examples/demo.jsonl','utf8')
const run=(s,f=0,q=1)=>JSON.parse(project(s,f,q))
const sampleOut=run(sample)
assert.equal(sampleOut.events.length,5)
assert.equal(sampleOut.services,4)
assert.equal(run(sample,2).events.length,1)
const make=(i,parent=null)=>({trace:'request',span:'span'+i,service:'s'+(i%3),parent,
  at_ms:100000+i*7,duration_ms:99,status:i%3?'ok':'error'})
const pack=rows=>rows.map(x=>JSON.stringify(x)).join('\n')
const rejected=(input,code)=>assert.equal(run(input).error,code)
rejected(pack([make(1,'span1')]),'cycle')
rejected(pack([make(1),{...make(2),at_ms:100000000}]),'range')
rejected('x'.repeat(2097153),'size')
// MoonBit switches to an iterative parser beyond the recursion threshold.
const nested='['.repeat(2000)+'"fake-only"'+']'.repeat(2000)
const one=pack([make(0)])
assert.deepEqual(run(one.slice(0,-1)+',"secret":'+nested+'}'),run(one))
rejected('{"secret":'+nested.slice(1)+'}','json')
assert.deepEqual(run(pack([make(2,'lost'),make(1,'lost'),make(3,'lost2')])).events.map(x=>x.parent),[-1,-1,-2])
for(let size=1;size<=100;size++) {
  const rows=Array.from({length:size},(_,i)=>make(i,i?'span'+Math.floor((i-1)/2):null))
  const twin=rows.map(x=>({...x,trace:'new',span:'p'+x.span,service:'π'+x.service,
    parent:x.parent?'p'+x.parent:null,at_ms:x.at_ms+1700000000000,extras:{token:'fake-only'}})).reverse()
  for(const q of [1,10,100]) {
    const a=run(pack(rows),0,q)
    assert.deepEqual(run(pack(twin),0,q),a)
    assert.equal(a.events.length,size)
    a.events.forEach((e,i)=>{
      assert.equal(e.parent,i?Math.floor((i-1)/2)+1:0)
      assert.equal(e.offset_ms,Math.floor(7*i/q)*q)
      assert.equal(e.duration_ms,Math.ceil(99/q)*q)
    })
  }
}
const deep=pack(Array.from({length:10000},(_,i)=>make(i,i===9999?null:'span'+(i+1))))
assert.equal(run(deep).events.length,10000)
rejected(deep+'\n'+pack([make(10000)]),'limit')
const cli=(s,...args)=>spawnSync(process.execPath,['tools/cli.mjs','-',...args],{input:s,encoding:'utf8'})
assert.deepEqual(JSON.parse(cli(sample).stdout),sampleOut)
assert.equal(cli(sample,'0','1','--verify','examples/expected.json').status,0)
assert.equal(cli(sample,'0','10','--verify','examples/expected.json').status,1)
for (const input of ['private-user',Buffer.from([255]),sample+'\n{"oops"']) {
  const r=cli(input)
  assert.equal(r.status,2)
  assert.equal(r.stdout,'')
  assert.ok(!r.stderr.includes('private-user'))
}
console.log('PASS: 300 transformations, 10000-span chain, limits, graph, CLI validation and comparison')
