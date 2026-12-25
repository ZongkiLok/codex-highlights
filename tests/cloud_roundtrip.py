"""No account, network, or local conversation files are used."""
import json
import sys
import tempfile
import uuid
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import sync as s

with tempfile.TemporaryDirectory() as temp:
    root = Path(temp)
    s.BASE, s.STATE, s.VAULT = root, root/'MobileSync', root/'vault'
    s.OUT = root/'drive'/'Codex 阅读中心'
    folder = s.OUT.parent/'Codex 阅读中心同步'
    for directory in (s.STATE, s.VAULT, folder):
        directory.mkdir(parents=True)
    s.threads = lambda: ({}, 0)
    device = 'b'*32
    book = folder/('CodexReader-'+device+'.zip')
    book.write_text('reader104:'+device)
    inode = book.stat().st_ino
    key, uid = str(uuid.uuid4()), str(uuid.uuid4())
    body = '第一段。\n\n**Reading**'
    now = '2026-01-01T00:00:00.000Z'
    article = dict(id=key, title='练习', project='手机文章', date=now[:10],
                   messages=[dict(id=key, role='user', text=body, time=now)])
    mark = dict(uid=uid, id=key, mid=key, raw='第一段', quote='第一段', before='', after='。',
                pos=0, start=0, note='我的批注', tags='test', title='练习', project='手机文章',
                color=1, role='user', created=now, updated=now, star=True)
    journal = dict(format='reader1', library=device, changes={uid:mark}, documents={key:article})
    s.atomic(book.with_suffix('.json'), s.dump(journal))
    s.run()
    assert s.read(s.STATE/'inbox.json', []) == [mark]
    assert s.read(s.STATE/'imports'/(key+'.json'), {}) == article
    out = s.OUT/'手机文章'/(key+'.md')
    assert body in out.read_text() and mark['note'] in out.read_text()
    with zipfile.ZipFile(book) as snapshot:
        assert json.loads(snapshot.read('index.json'))['items']==[mark]
    before = book.stat().st_mtime_ns
    s.run()
    assert book.stat().st_mtime_ns == before and book.stat().st_ino == inode
    out.write_text('手写内容')
    s.atomic(s.STATE/'ack.json', s.dump({uid:'2026-01-02T00:00:00.000Z'}))
    s.run()
    assert not s.read(s.STATE/'inbox.json', [])
    assert next((s.OUT/'保留手改').glob('*.md')).read_text()=='手写内容'
    with zipfile.ZipFile(book) as snapshot:
        assert not json.loads(snapshot.read('index.json'))['items']
    journal['library']='wrong'
    mark['updated']='2026-01-03T00:00:00.000Z'
    s.atomic(book.with_suffix('.json'), s.dump(journal))
    s.run()
    assert not s.read(s.STATE/'inbox.json', [])
    print('PASS phone-first, article, annotation, retained edits, delete, replay and library isolation')
