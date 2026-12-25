import os,io,json,hashlib,zipfile,re,datetime,time,collections,sys,tempfile,shutil,fcntl
from pathlib import Path
import zstandard
HOME=Path.home()
BASE=HOME/'Library/Application Support/Codex Highlights'
STATE=BASE/'MobileSync'
CX=HOME/'.codex'
VAULT=Path(os.environ.get('READER_VAULT','/missing'))
OUT=Path(os.environ.get('READER_OUT','/missing'))
def dump(x):return json.dumps(x,ensure_ascii=False,separators=(',',':'))
def sha(x):return hashlib.sha256(x.encode()).hexdigest()
def lines(f):
 return zstandard.open(f,'rt',encoding='utf8') if f.suffix=='.zst' else f.open(encoding='utf8')
def atomic(path,raw):
 path.parent.mkdir(parents=True,exist_ok=True)
 if isinstance(raw,str):raw=raw.encode()
 if path.exists() and path.read_bytes()==raw:return
 with tempfile.NamedTemporaryFile(dir=path.parent,delete=False) as w:
  w.write(raw);w.flush();os.fsync(w.fileno())
 os.replace(w.name,path)
def cache(f):
 st=f.stat()
 name=STATE/'parts'/(sha('v4'+str(f))+'.json')
 if name.exists() and name.stat().st_mtime_ns==st.st_mtime_ns:return json.loads(name.read_text())
 with lines(f) as g:
  head=json.loads(next(g))['payload']
  if head.get('source') not in ('vscode','cli') or head.get('thread_source') not in ('user',None):
   atomic(name,'null');os.utime(name,ns=(st.st_mtime_ns,st.st_mtime_ns));return
  ident=head['id'];msgs=[]
  if not re.fullmatch('[a-f0-9-]{36}',ident):raise ValueError('thread identifier')
  for line in g:
   if '"response_item"' not in line[:180] or '"message"' not in line[:320]:continue
   event=json.loads(line);x=event['payload'];role=x.get('role')
   if x.get('type')!='message' or role not in ('user','assistant'):continue
   body='\n'.join(i['text'] for i in x.get('content',[]) if i.get('type') in ('input_text','output_text','text') and i.get('text'))
   if not body.strip() or body.lstrip().startswith(('<recommended_plugins','<external_codex_apps_open','# AGENTS.md instructions','<skill>','<environment_context>','<permissions instructions>','<turn_aborted>','<subagent_notification>','<system-reminder>','<collaboration_mode>','<developer_instructions>','<app-context>')): continue
   t=event.get('timestamp','')
   mid=x.get('id') or 'local-'+sha(t+role+body)
   msgs.append(dict(id=mid,role=role,text=body,time=t))
 r=dict(id=ident,messages=msgs,project=Path(head.get('cwd','')).name if '/Documents/Codex/' not in head.get('cwd','') else '未分组')
 atomic(name,dump(r));os.utime(name,ns=(st.st_mtime_ns,st.st_mtime_ns));return r
def threads():
 titles={}
 idx=CX/'session_index.jsonl'
 for line in (idx.read_text().splitlines() if idx.is_file() else []):
  try:o=json.loads(line);titles[o['id']]=o['thread_name']
  except (KeyError,ValueError):continue
 docs={};skipped=0
 for folder in ['sessions','archived_sessions']:
  for f in sorted((CX/folder).rglob('rollout-*.jsonl*')):
   if f.suffix not in ('.jsonl','.zst') or f.is_symlink():continue
   try:part=cache(f)
   except (OSError,ValueError,KeyError,StopIteration,zstandard.ZstdError):skipped+=1;continue
   if not part or not part['messages']:continue
   ident=part['id']
   d=docs.setdefault(ident,dict(id=ident,project=part['project'] or '未分组',messages={}))
   for m in part['messages']:d['messages'][m['id']]=m
 for ident,d in docs.items():
  ms=sorted(d['messages'].values(),key=lambda x:x['time'])
  d['messages']=ms
  d['title']=titles.get(ident) or next((m['text'].strip().splitlines()[0][:64] for m in ms if m['role']=='user'),'未命名对话')
  d['date']=ms[-1]['time'][:10]
 return docs,skipped
import uuid,base64,articles
secret=re.compile(r"""-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z ]*PRIVATE KEY-----|\b(?:sk-[\w-]{18,}|gh[pousr]_[\w-]{25,}|github_pat_[\w-]{30,}|AIza[\w-]{35}|AKIA[A-Z0-9]{16}|eyJ[\w-]+\.[\w-]+\.[\w-]+|Bearer\s+[\w./+=-]{12,})|(?:password|passwd|api[_-]?key|access[_-]?token|refresh[_-]?token|client_secret|密码|密钥)["']?\s*[:=：]\s*["']?[^\s,"'，。]{6,}""",re.I)
def clean(s):
 s=re.sub(r'# AGENTS.md instructions[\s\S]*?</environment_context>','',s)
 return secret.sub('[已隐藏疑似凭据]',s)
def md(d,notes):
 a=['# '+d['title'],d['project']+' · '+d['date'],d.get('url',d['id'])]
 if d.get('author'):a.append(d['author'])
 for m in d['messages']:
  if m['role']!='wechat':a.append('## '+('我' if m['role']=='user' else 'Codex')+' · '+m['time'])
  a.append(re.sub(r'!\[\[附件/微信公众号/([\w.]+)\]\]',r'![](../图片/\1)',m['text']) if m['role']=='wechat' else m['text'])
 if notes:a.append('---\n\n## 划线与批注')
 for h in sorted(notes,key=lambda x:(x['pos'],x['start'])):
  a+=['### '+['黄色','绿色','蓝色','粉色','紫色','下划线'][h['color']]+(' ★' if h.get('star') else '')+' · '+h['created'],'> '+h['quote'].replace('\n','\n> '),h['note'],h['tags'],'消息 '+h['mid']+' · 位置 '+str(h['start'])+' · '+h['uid']]
 return '\n\n'.join(a)+'\n'
def read(p,default):
 return json.loads(p.read_text()) if p.exists() else default
# The Android OAuth client creates these files in the owner's My Drive.
# Preserve file identity so the drive.file grant survives Mac updates.
def mobile_targets():
 root=OUT.parent
 folder=root/'Codex 阅读中心同步'
 paths=list(root.glob('CodexReader-*.zip'))
 if folder.is_dir() and not folder.is_symlink():paths.extend(folder.glob('CodexReader-*.zip'))
 for p in paths:
  if not re.fullmatch(r'CodexReader-[0-9a-f]{32}\.zip',p.name):continue
  if p.is_symlink() or not p.is_file() or p.stat().st_nlink!=1:continue
  yield p

def mobile_notes(j,lid,targets,docs):
 merged=dict(j['changes'])
 for p in targets:
  f=p.with_suffix('.json')
  if not f.is_file() or f.is_symlink() or f.stat().st_size>32*1024*1024:continue
  try:
   x=read(f,{})
   if x.get('format')!='reader1' or x.get('library') not in (lid,p.stem[12:]):continue
   for key,d in x.get('documents',{}).items():
    if not re.fullmatch('[a-f0-9-]{36}',key) or d.get('id')!=key or d.get('project')!='手机文章':continue
    if key in docs or not all(isinstance(d.get(k),str) for k in ('title','date')):continue
    m=d['messages'][0]
    if m.get('id')!=key or not isinstance(m.get('text'),str) or not isinstance(m.get('time'),str):continue
    docs[key]=dict(id=key,title=d['title'],date=d['date'],project='手机文章',
     messages=[dict(id=key,role='user',time=m['time'],text=m['text'])])
   for k,v in x['changes'].items():
    if v['updated']>merged.get(k,{}).get('updated',''):merged[k]=v
  except (KeyError,TypeError,ValueError,AttributeError,OSError):print('mobile journal deferred')
 return merged

def mirror_mobile(p,lid,z,stamp):
 proof=STATE/(p.stem+'.receipt')
 marker=('reader104:'+p.stem[12:]).encode()
 if p.stat().st_size==len(marker):
  if p.read_bytes()!=marker:raise ValueError('mobile marker mismatch')
 elif proof.exists():
  r=read(proof,{})
  if r.get('library')!=lid:raise ValueError('mobile identity mismatch')
  if r.get('stamp')==stamp and p.stat().st_size==z.stat().st_size:return
 else:
  with zipfile.ZipFile(p) as old:
   if json.loads(old.read('index.json')).get('library')!=lid:raise ValueError('mobile library mismatch')
 if p.is_symlink() or p.stat().st_nlink!=1:raise ValueError('unsupported target')
 atomic(proof,dump(dict(library=lid)))
 with z.open('rb') as src,p.open('r+b') as dst:
  shutil.copyfileobj(src,dst);dst.truncate();dst.flush();os.fsync(dst.fileno())
 if p.read_bytes()!=z.read_bytes():raise IOError('mobile readback')
 atomic(proof,dump(dict(library=lid,stamp=stamp)))
 print('android snapshot verified')

def run():
 if not VAULT.is_dir() or not OUT.parent.is_dir() or OUT.is_symlink():raise ValueError('Drive unavailable')
 state=read(STATE/'state.json',{})
 lid=state.get('library') or str(uuid.uuid4())
 docs,errors=threads()
 if errors:raise ValueError('incomplete sessions '+str(errors))
 for m in articles.library(VAULT):docs[m['id']]=articles.read(VAULT,m['id'])
 missing=set(state.get('ids',[]))-set(docs)
 if missing:
  # Keep the last verified version when a source is moved or temporarily offline.
  with zipfile.ZipFile(STATE/'last.zip') as prev:
   for key in missing:
    docs[key]=json.loads(prev.read('items/'+key+'.json'))
  print('retained from prior sync',len(missing))
 notes={}
 phone=OUT/'手机批注.json'
 if not phone.exists() and state:raise ValueError('journal missing')
 j=read(phone,dict(library=lid,format='reader1',changes={}))
 if j['library']!=lid or j['format']!='reader1':raise ValueError('library mismatch')
 ack=read(STATE/'ack.json',{})
 pending={}
 targets=list(mobile_targets())
 if len(targets)>1:raise ValueError('ambiguous mobile library')
 changes=mobile_notes(j,lid,targets,docs)
 for x in read(BASE/'notes-v1.json',{}).get('items',[]):
  if x['id'] in docs:notes[x['uid']]=x
 imports=STATE/'imports'
 catalog=[]
 for key,d in docs.items():
  if d.get('project')=='手机文章' and re.fullmatch('[a-f0-9-]{36}',key) and d['messages'][0]['id']==key:
   atomic(imports/(key+'.json'),dump(d))
   catalog.append(dict(id=key,title=d['title'],mobile='1'))
 atomic(imports/'list.json',dump(catalog))
 for k,x in changes.items():
  if str(uuid.UUID(k))!=k.lower() or x['uid']!=k or x['id'] not in docs:raise ValueError('invalid note')
  if ack.get(k,'')>=x['updated']:continue
  if k in notes and x['updated']<=notes[k].get('updated',notes[k]['created']):continue
  if not x.get('deleted'):
   if not all(isinstance(x.get(n),str) for n in ('raw','before','after','quote','note','tags','mid','title','role','project','created')):raise ValueError('incomplete note')
   if not all(isinstance(x.get(n),int) for n in ('start','pos')):raise ValueError('position')
   if x.get('color') not in range(6):x['color']=0
  pending[k]=x
  if x.get('deleted'):notes.pop(k,None)
  else:notes[k]=x
 groups=collections.defaultdict(list)
 for h in notes.values():
  h={k:clean(v) if isinstance(v,str) else v for k,v in h.items()}
  groups[h['id']].append(h)
 index=[];files={};raw={};redacted=0
 for key,d in sorted(docs.items()):
  for m in d['messages']:
   old=m['text'];m['text']=clean(old);redacted+=int(m['text']!=old)
  d['title']=clean(d['title'])
  for name,img in d.get('images',{}).items():files['图片/'+name]=base64.b64decode(img.split(',')[1])
  path=('公众号/' if key.startswith('wx-') else '手机文章/' if d.get('project')=='手机文章' else '对话/')+key+'.md'
  files[path]=md(d,groups[key]).encode()
  index.append({k:d[k] for k in ('id','title','project','date')})
  raw['items/'+key+'.json']=dump(d).encode()
 index.sort(key=lambda x:x['date'],reverse=True)
 raw['index.json']=dump(dict(library=lid,format='reader1',ack=ack,list=index,items=sum(groups.values(),[]))).encode()
 digest=hashlib.sha256()
 for val in raw.values():digest.update(val)
 stamp=digest.hexdigest()
 print('documents',len(docs),'articles',sum(k.startswith('wx-') for k in docs),'notes',len(notes),'masked messages',redacted,'missing anchors',sum(h['mid'] not in {m['id'] for m in docs[h['id']]['messages']} for h in notes.values()),'MB',sum(map(len,raw.values()))//1000000)
 if '--audit' in sys.argv:return
 OUT.mkdir(exist_ok=True)
 if not phone.exists():
  atomic(STATE/'state.json',dump(dict(library=lid)))
  with phone.open('x') as f:f.write(dump(j))
 hashes=state.get('hashes',{})
 for name,b in files.items():
  p=OUT/name;h=hashlib.sha256(b).hexdigest()
  if hashes.get(name)==h and p.exists():continue
  if p.exists() and hashlib.sha256(p.read_bytes()).hexdigest() not in (hashes.get(name),h):
   atomic(OUT/'保留手改'/(str(time.time_ns())+'-'+p.name),p.read_bytes())
  atomic(p,b)
  if p.read_bytes()!=b:raise IOError('readback')
  hashes[name]=h
 z=OUT/'阅读库.zip'
 if stamp!=state.get('stamp') or not z.exists() or z.stat().st_size!=state.get('size'):
  tmp=STATE/'next.zip'
  with zipfile.ZipFile(tmp,'w',zipfile.ZIP_DEFLATED,compresslevel=3) as w:
   for n,b in raw.items():w.writestr(n,b)
  with zipfile.ZipFile(tmp) as w:
   if w.testzip():raise IOError('zip')
  with tmp.open('rb') as src,z.open('wb') as dst:
   shutil.copyfileobj(src,dst);dst.flush();os.fsync(dst.fileno())
  if tmp.read_bytes()!=z.read_bytes():raise IOError('zip readback')
  os.replace(tmp,STATE/'last.zip')
 for target in targets:
  mirror_mobile(target,lid,z,stamp)
 atomic(STATE/'inbox.json',dump(list(pending.values())))
 atomic(STATE/'state.json',dump(dict(library=lid,hashes=hashes,ids=list(docs),stamp=stamp,size=z.stat().st_size)))
if __name__=='__main__':
 os.umask(0o077);STATE.mkdir(exist_ok=True,parents=True)
 lock=(STATE/'lock').open('w');fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
 run()
