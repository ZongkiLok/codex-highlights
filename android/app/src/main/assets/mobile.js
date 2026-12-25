let deferred,cloud=false,notice=""
let catalog=[],connected=false,lastRead='',pending=false,paused=false,stamp=0,mode=0,wait
function hideNotes(){cfg.hidden=true;$("aside").hidden=true}
function library(data){
 cloud=data.cloud;notice=data.status||'';catalog=data.list;connected=data.linked;pending=data.pending;paused=data.paused;stamp=data.last


 if(box.open||!bar.hidden){deferred=true;return}
 deferred=false
 const map=new Map(data.items.map(x=>[x.uid,x]))
 for(const x of Object.values(data.changes)){
  if(!Number.isInteger(x.color))x.color=0;let prev=map.get(x.uid)
  if((data.ack?.[x.uid]||'')>=x.updated||prev&&prev.updated>=x.updated)continue
  if(x.deleted)map.delete(x.uid);else map.set(x.uid,x)
 }
 cfg={color:0,names:[...defaults],size:17,width:346,...data.cfg,hidden:$("aside").hidden||!cfg.names}
 items=[...map.values()];apply();draw()
 if(!cur.id)shelf()

}
function addDocument(){
 modal("新增文章")
 let title=el("input"),body=el("textarea")
 title.placeholder="文章标题";title.maxLength=160
 body.placeholder="粘贴或输入正文，支持 Markdown";body.rows=10;body.maxLength=500000
 form.append(title,body,el("small",cloud?"先存到本机，联网后同步到 Google Drive。":"仅存到离线书库。登录后的书库单独保存。"),button("保存并阅读",()=>{
  if(!title.value.trim()||!body.value.trim()){title.placeholder="请填写标题和正文";return}
  send("add",{title:title.value,text:body.value})
 }))
 title.focus()
}
box.addEventListener("close",()=>{if(deferred){deferred=false;send("reload")}})
function shelf(){
 const old=page.querySelector("input[type=search]"),query=old?.value||"",offset=old?main.scrollTop:0,focused=old===document.activeElement
 if(cur.id)lastRead=cur.id
 hideNotes();bar.hidden=true;cur={};messages.clear();draw();main.scrollTop=0
 $("#title").textContent="Codex 阅读中心"
 let search=el("input"),rows=el("div"),tabs=el("div","","line"),info=el("small",summary())
 search.type="search";search.placeholder="搜索标题、项目或公众号"
 let top=el("div","","line")
 top.append(el("strong","我的书架"),button("新增",addDocument),button("设置",settings))
 page.replaceChildren(el("small","CODEX   /   阅读中心     1.0.5"),top,info)
 if(!cloud)page.append(credentialsButton("使用 Google 账号登录"))
 else page.append(button(paused?"恢复同步":"立即同步",()=>{tip("正在同步…");send(paused?"pause":"sync")}))
 page.append(search,tabs,rows)
 const renderRows=()=>{
  let q=search.value.toLowerCase(),list=catalog.filter(r=>(!mode||mode===(r.project==="手机文章"?3:isWx(r)?2:1))&&(r.title+" "+r.project).toLowerCase().includes(q))
  rows.replaceChildren()
  Array.from(tabs.children).forEach((n,i)=>n.classList.toggle("on",mode===i))
  if(!catalog.length&&!cloud)rows.append(el("p","长按文字，拖动选区，再点颜色或批注。"),button("打开练习页 →",demo))
  if(!catalog.length&&cloud)rows.append(el("p","可直接新增文章。其他设备上传的内容会自动出现在这里。"))
  if(catalog.length&&!list.length)rows.append(el("p","没有匹配的内容"))
  for(let r of list){
   let b=button("",()=>{cfg.recent=r.id;save();send("open",{id:r.id})})
   b.className="volume"
   b.append(el("small",[(lastRead||cfg.recent)===r.id?"最近阅读":"",r.project==="手机文章"?"":isWx(r)?"公众号":"对话",r.project,r.date].filter(Boolean).join("   ·   ")),el("div",r.title))
   if((lastRead||cfg.recent)===r.id)rows.prepend(b);else rows.append(b)
  }
 }
 ;["全部 "+catalog.length,"对话","公众号","文章"].forEach((s,i)=>tabs.append(button(s,()=>{mode=i;renderRows()})))
 search.value=query;search.oninput=renderRows;renderRows();main.scrollTop=offset;if(focused)search.focus()
}
function driveProblem(message){
 if(!box.open)settings()
 if($("#driveError"))$("#driveError").textContent=message
 else tip(message)
}
function beginLogin(){
 if(box.open)box.close()
 tip("正在请求 Google 授权…")
 send("login")
}
function credentialsButton(label){
 const b=button(label,beginLogin)
 b.className="google"
 return b
}
function settings(){
 if(box.open)return
 modal("Google Drive")
 const cmd=a=>{box.close();send(a)}
 const error=el("div");error.id="driveError";error.setAttribute("role","alert")
 form.append(error)
 if(!cloud){
  form.append(el("p","选择与 Mac 云端硬盘相同的 Google 账号。只访问阅读中心创建或获准使用的文件。"),credentialsButton("使用 Google 账号登录"),button("仅离线导入 ZIP 副本",()=>cmd("offline")),el("small","需要 Google Play 服务。登录后自动打开「Codex 阅读中心同步」，手机可独立读写云端内容。"))
  return
 }
 form.append(el("p",summary()),el("small","保存后自动上传，前台每分钟检查更新。后台由 Android 调度，离线时保留在本机。请勿移动、改名或共享「Codex 阅读中心同步」。"))
 if(!paused)form.append(button("立即同步",()=>{tip("正在同步…");cmd("sync")}))
 form.append(button(paused?"恢复同步":"暂停同步",()=>cmd("pause")),credentialsButton("切换账号或重新授权"),
 button("退出当前账号",()=>{modal("退出 Google 账号");form.append(el("p",pending?"有笔记待上传。退出后可重新登录同一账号继续同步。":"当前账号的离线数据将保留在本机，重新登录同一账号可继续阅读。"),button("确认退出",()=>cmd("logout")))}),
 button("在 Google 管理或撤销授权 ↗",()=>cmd("revoke")))
}
function summary(){
 if(!cloud)return catalog.length?"离线书库 · 尚未登录":"登录后自动获取对话、文章与批注"
 if(paused)return "已暂停同步"
 if(notice)return notice
 return connected?("Google Drive · "+time(stamp)+(pending?" · 待上传":" · 已同步")):"已登录 · 正在连接阅读库…"
}
function back(){
 if(box.open)box.close()
 else if(!bar.hidden)bar.hidden=true
 else if(!$("aside").hidden)hideNotes()
 else if(cur.id)shelf()
 else return false
 return true
}
$("#pick").onclick=shelf
$("#refresh").onclick=()=>send("sync")
document.addEventListener("selectionchange",()=>{
 clearTimeout(wait)
 let s=getSelection()
 if(box.open||!s.rangeCount||s.isCollapsed||!main.contains(s.anchorNode))return
 wait=setTimeout(()=>{if(!s.isCollapsed&&!box.open)main.onmouseup({button:0,clientX:innerWidth/2})},350)
})
if(!CSS.highlights||!crypto.randomUUID)page.textContent="请先更新 Android System WebView 后再打开阅读中心。"
else send("ready")
