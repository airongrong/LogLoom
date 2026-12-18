const el = id=>document.getElementById(id)
const source=el('source'), focusRow=el('focusRow'), quantum=el('quantum')
const messages={identifier:'检查 trace、span、service 与 parent 字符串。',time:'检查整数毫秒时间与耗时。',status:'status 只允许 ok、error 或 unset。',cycle:'父调用关系存在环。',duplicate:'同一请求中的 span 重复。',object:'每行必须是 JSON 对象。',json:'检查 JSON 语法、嵌套层数或重复的键。',limit:'最多 10000 条记录，每行至多 65536 个 UTF-16 单元。',range:'同一请求的开始时间跨度不能超过一天。',empty:'请导入日志或恢复样例。',focus:'请输入存在的非空行号。',size:'输入太大，请先拆分日志。'}
let result='', epoch=0
function reset(){
  result=''
  el('save').disabled=true
  for (const id of ['plot','output','stats','note','notice']) el(id).replaceChildren()
}
function tag(parent,name,text,cls=''){
  const node=document.createElement(name)
  node.className=cls
  node.textContent=text
  parent.append(node)
  return node
}
function render(data){
  const events=data.events
  let end=1, failed=0, outside=0
  for (const e of events) {
    end=Math.max(end,e.offset_ms+e.duration_ms)
    if(e.status==='error') failed++
    if(e.outside_parent) outside++
  }
  el('stats').textContent=events.length+' 次调用 · '+data.services+' 个服务 · '+failed+' 次错误'
  const plot=el('plot')
  const axis=tag(plot,'div','','track axis')
  tag(axis,'span','调用')
  tag(axis,'span','服务')
  const ruler=tag(axis,'div','','ruler')
  for(let n=0;n<=4;n++) tag(ruler,'span',Math.round(end*n/4)+(n===4?' ms':''))
  tag(axis,'span','耗时')
  tag(axis,'span','状态')
  for (const e of events.slice(0,200)) {
    const row=tag(plot,'div','','track')
    tag(row,'span','#'+e.id)
    tag(row,'span','S'+e.service+(e.parent>0?' ← '+e.parent:e.parent<0?' ← ?':''))
    const rail=tag(row,'div','','rail')
    const bar=tag(rail,'div','','bar '+e.status)
    bar.style.left=Math.min(99.5,100*e.offset_ms/end)+'%'
    bar.style.width=(100*e.duration_ms/end)+'%'
    rail.title='开始 +'+e.offset_ms+' ms，持续 '+e.duration_ms+' ms'
    tag(row,'span',e.duration_ms+' ms')
    tag(row,'span',({ok:'成功',error:'错误',unset:'未知'})[e.status],e.status)
  }
  el('note').textContent=(events.length>200?'图中仅展示前 200 次，导出含全部调用。':'')+
    'S 为服务代号，箭头指向父调用编号。缺失父节点 '+data.missing_parents+' 个，超出父调用时间范围 '+outside+' 次。'
  el('output').textContent=JSON.stringify(data,null,2)
}
function update(){
  reset()
  const f=focusRow.value
  if (!focusRow.validity.valid || f && !/^\d+$/.test(f)){el('notice').textContent=messages.focus;return}
  try{
    const raw=project(source.value,Number(f),Number(quantum.value))
    const data=JSON.parse(raw)
    if(data.error){
      el('notice').textContent=(data.line?'第 '+data.line+' 行 · ':'')+(messages[data.error]||'请检查输入。')
      return
    }
    render(data)
    result=raw
    el('save').disabled=false
  }catch{reset();el('notice').textContent='处理失败，请检查输入格式或缩小文件。'}
}
function loadText(text,name){
  epoch++
  source.value=text
  focusRow.value=''
  el('name').textContent=name
  update()
}
el('demo').onclick=()=>loadText(demo,'虚构样例 · 结算请求重试')
el('open').onclick=()=>el('file').click()
el('file').onchange=async e=>{
  const file=e.target.files[0]
  if (!file) return
  e.target.value=''
  loadText('','正在读取本地文件')
  const id=epoch
  try{
    if(file.size>8388608) throw Error()
    const bytes=await file.arrayBuffer()
    if(id===epoch) loadText(new TextDecoder('utf-8',{fatal:true}).decode(bytes),'本地文件')
  }catch{
    if(id===epoch){el('name').textContent='导入失败';el('notice').textContent='请使用不超过 8 MiB 的 UTF-8 文件。'}
  }
}
el('clear').onclick=()=>{loadText('','等待输入');source.focus()}
source.oninput=()=>{epoch++;el('name').textContent='手动输入';update()}
focusRow.oninput=quantum.onchange=update
el('save').onclick=()=>{
  if(!result)return
  const link=document.createElement('a')
  link.href=URL.createObjectURL(new Blob([result+'\n'],{type:'application/json'}))
  link.download='logloom.json'
  link.click()
  setTimeout(()=>URL.revokeObjectURL(link.href),30000)
}
el('demo').click()
