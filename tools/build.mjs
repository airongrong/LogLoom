import { readFileSync as read, mkdirSync, writeFileSync as write } from 'node:fs'
import { fileURLToPath } from 'node:url'
process.chdir(fileURLToPath(new URL('..', import.meta.url)))
const engine = read('_build/js/release/build/trace.js','utf8')
const demo = read('examples/demo.jsonl','utf8')
const template = read('web/index.html','utf8')
const symbol = engine.match(/export\s*\{\s*([\w$]+)\s+as project\s*\}/)?.[1]
if (!symbol || /<\/script/i.test(engine)) throw Error('Check ESM exports')
const script = engine + '\nconst project = '+symbol+';\nconst demo = ' + JSON.stringify(demo).replaceAll('<','\\u003c') +
  ';\n' + read('web/app.js','utf8')
mkdirSync('dist',{recursive:true})
write('dist/trace.mjs',engine)
write('dist/LogLoom.html',template.replace('/* module */',()=>script))
