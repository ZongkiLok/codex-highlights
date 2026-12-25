#!/usr/bin/python3
"""双击粘贴微信链接，或在终端传入一个链接。依赖 beautifulsoup4、markdownify 1.2、Pillow。"""
import sys, re, json, html, hashlib, subprocess, datetime as dt
from pathlib import Path
from urllib.parse import urlsplit, parse_qs, urlencode, quote
from io import BytesIO
from concurrent.futures import ThreadPoolExecutor
from bs4 import BeautifulSoup
from markdownify import MarkdownConverter
from PIL import Image

UA='Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36'
def fetch(url):
    result=subprocess.run(['/usr/bin/curl','-q','-fsS','--proto','=https','--max-time','35','--max-filesize','40000000','-A',UA,'--',url],capture_output=True)
    if result.returncode:
        raise ValueError('下载失败，请检查网络或链接。'+result.stderr.decode(errors='replace')[:150])
    return result.stdout

def canonical(url):
    u=urlsplit(url.strip())
    if u.netloc=='mp.weixin.qq.com' and u.scheme in ('https','http'):
        if re.fullmatch(r'/s/[A-Za-z0-9_-]+/?',u.path):
            return 'https://mp.weixin.qq.com'+u.path.rstrip('/')
        if u.path=='/s':
            q=parse_qs(u.query)
            if '__biz' in q and 'mid' in q:
                return 'https://mp.weixin.qq.com/s?'+urlencode({k:q[k][0] for k in ('__biz','mid','idx','sn') if k in q})
    raise ValueError('请粘贴完整的 mp.weixin.qq.com/s 文章链接。')

def clean(s):
    return re.sub(r'[\\/:*?"<>|#^\[\]\x00-\x1f]','_',s)[:75].strip(' .') or '未署名'

def vault():
    import os
    path=Path(os.environ['READER_VAULT'])
    if not path.is_dir():raise ValueError('文章目录暂不可用')
    return path

def picture(url):
    try:
        u=urlsplit(url)
        if u.scheme!='https' or not re.fullmatch(r'[a-zA-Z0-9.-]+\.(qpic\.cn|qlogo\.cn|gtimg\.com)',u.netloc):
            return None
        data=fetch(url)
        with Image.open(BytesIO(data)) as im:
            ext={'JPEG':'jpg','PNG':'png','WEBP':'webp','GIF':'gif'}[im.format]
            im.verify()
        return hashlib.sha256(data).hexdigest()[:24]+'.'+ext,data
    except Exception:
        return None

def format_text(b):
    for t in b.select('script,style,svg,noscript'): t.decompose()
    for a in b.select('a[href]'):
        if not a['href'].startswith(('https://','http://')): a.unwrap()
    for t in b.select('section'):
        t.name='div'
    for t in b.select('p'):
        s=t.get_text(strip=True)
        bold=t.find(['strong','b'])
        if s=='（滑动浏览）': t.decompose()
        elif s and len(s)<45 and bold and bold.get_text(strip=True)==s and not t.img:
            t.name='h2'
            bold.unwrap()
    body=MarkdownConverter(heading_style='ATX',escape_underscores=False).convert_soup(b)
    body=re.sub(r'\n(?:[ \t]*\n)+','\n\n',body.strip())
    body=re.sub(r'(?m)^\*\*(!\[\[.+?\]\])\*\*$',r'\1',body)
    parts=re.split(r'(?m)^## (?:注释|注释与参考文献|尾注) *$',body,maxsplit=1)
    if len(parts)==2:
        main,notes=parts
        ids=re.findall(r'(?m)^\[(\d+)\]',notes)
        if ids and len(set(ids))==len(ids) and set(ids)==set(re.findall(r'\[(\d+)\]',main)):
            body=re.sub(r'\[(\d+)\]',r'[^\1]',main)+re.sub(r'(?m)^\[(\d+)\] *',r'[^\1]: ',notes).lstrip()
    return body

def save(root,url,raw):
    soup=BeautifulSoup(raw,'html.parser')
    b=soup.select_one('#js_content')
    def field(selector):
        t=soup.select_one(selector)
        return (t.get('content') or t.get_text(strip=True)) if t else ''
    title=field('#activity-name') or field('meta[property="og:title"]')
    if not title or not b or not (b.get_text(strip=True) or b.img):
        raise ValueError('微信未返回文章正文，可能需要验证或文章已下架。没有新建笔记。')
    account=field('#js_name') or '未知公众号'
    stamp=re.search(r"""var (?:ct|create_time)\s*=\s*['"](\d{10})['"]""",raw)
    date=dt.datetime.fromtimestamp(int(stamp[1]),dt.timezone(dt.timedelta(hours=8))).date().isoformat() if stamp else ''
    folder=root/'读书/微信公众号'/clean(account)
    key=hashlib.sha256(url.encode()).hexdigest()[:10]
    for note in folder.glob('*.md'):
        if 'source: '+json.dumps(url) in note.read_text()[:4096].splitlines():
            return note,'已收藏，保留原笔记'
    note=folder/((date+' ' if date else '')+clean(title)+'.md')
    if note.exists(): note=note.with_name(note.stem+' '+key+'.md')
    meta={'title':title,'公众号':account,'微信署名':field('meta[name="author"]'),'published':date,'source':url,'收藏日期':dt.date.today().isoformat(),'tags':['微信公众号']}
    byline=re.search(r'(?m)^([一-龥·]{2,12})\s*[/／]\s*文$',b.get_text('\n',strip=True))
    translator=re.search(r'([一-龥]{2,4})选题并翻译',b.get_text())
    if byline: meta['作者']=byline[1]
    if translator and '博士' in b.get_text().split('选题并翻译')[0][-6:]:
        meta['译者']=b.get_text().split('选题并翻译')[0].rsplit('博士',1)[1]
    links=['[微信原文]('+url+')']
    source=re.search(r"""var msg_source_url\s*=\s*['"](https?://[^'"]+)""",raw)
    if source:
        link=html.unescape(source[1])
        meta['原文链接']=link
        links.append('[阅读原文]('+quote(link,safe=':/?=&%#')+')')
    imgs=b.select('img')
    urls=[(i.get('data-src') or i.get('src') or '').replace('http://','https://',1) for i in imgs]
    with ThreadPoolExecutor(4) as pool:
        pics=dict(zip(dict.fromkeys(urls),pool.map(picture,dict.fromkeys(urls))))
    missed=0
    for img,src in zip(imgs,urls):
        if pics[src]:
            name,data=pics[src]
            path=root/'附件/微信公众号'/name
            path.parent.mkdir(parents=True,exist_ok=True)
            try:
                with path.open('xb') as f: f.write(data)
            except FileExistsError: pass
            if path.read_bytes()!=data: raise ValueError('附件校验失败 '+name)
            ref='![[附件/微信公众号/'+name+']]'
        else:
            missed+=1
            ref='[图片未下载，见微信原文]('+url+')'
        img.replace_with('\n\n'+ref+'\n\n')
    body=format_text(b)
    if not body: raise ValueError('正文为空，未写入。')
    header='---\n'+''.join(k+': '+json.dumps(v,ensure_ascii=False)+'\n' for k,v in meta.items() if v)+'---\n\n'
    content=header+'# '+title+'\n\n'+' · '.join(filter(None,[account,date]+links))+'\n\n'+body+'\n'
    folder.mkdir(parents=True,exist_ok=True)
    with note.open('x') as f: f.write(content)
    if note.read_text()!=content: raise ValueError('笔记回读异常')
    return note,f'已收藏，{len(imgs)-missed}/{len(imgs)} 处图片已保存'+('，其余请看微信原文' if missed else '')
