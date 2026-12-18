import { openSync, readSync } from 'node:fs'
import { project } from '../dist/trace.mjs'
const args = process.argv.slice(2)
const usage = 'node tools/cli.mjs FILE|- [ROW=0] [1|10|100] [--verify REPORT]'
function fail(reason,code=2) {
  process.stderr.write(reason+'\n')
  process.exit(code)
}
function load(path,limit) {
  const fd = path==='-' ? 0 : openSync(path,'r')
  const bytes = Buffer.alloc(limit + 1)
  let n=0
  while (n<=limit) {
    const count=readSync(fd,bytes,n,limit+1-n,null)
    if (!count) break
    n+=count
  }
  if (n>limit) fail('Input too large')
  return new TextDecoder('utf-8',{fatal:true}).decode(bytes.subarray(0,n))
}
if (args[0]==='--help') { console.log(usage);process.exit(0) }
const [path,row='0',q='1',verify,candidate]=args
if (!path || !/^\d{1,5}$/.test(row) || !['1','10','100'].includes(q) ||
    args.length>3 && (verify!=='--verify'||args.length!==5||candidate==='-')) fail(usage)
try {
  const out = project(load(path,8388608),Number(row),Number(q))
  if (JSON.parse(out).error) fail(out)
  if (verify) {
    if (load(candidate,4194304).trim()!==out) fail('MISMATCH',1)
    console.log('MATCH')
  } else console.log(out)
} catch { fail('Cannot read UTF-8 input or produce report') }
