import tempfile,sys,os,shutil
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import articles as a
with tempfile.TemporaryDirectory() as t:
 root=Path(t)
 url="https://mp.weixin.qq.com/s/localTestID"
 data='<div id="activity-name">文章示例</div><span id="js_name">练习号</span><div id="js_content"><p>一句话。另一句话。</p></div>'
 note,_=a.c.save(root,url,data)
 before=note.read_bytes()
 m=a.library(root)[0]
 assert m['id'].startswith('wx-') and m['project']=='练习号'
 assert a.read(root,m['id'])['url']==url
 assert a.add(root,url)['id']==m['id'] and note.read_bytes()==before
 note.rename(note.with_name('新标题.md'))
 assert a.read(root,m['id'])['id']==m['id']
 try:a.add(root,'https://example.com/a')
 except ValueError:pass
 else:raise AssertionError()
 print('article list/read/duplicate/rename/URL OK')
