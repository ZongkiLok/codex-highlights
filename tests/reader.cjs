const { chromium } = require("playwright"),
  fs = require("fs"),
  assert = require("assert"),
  path = require("path");
(async () => {
  fs.mkdirSync("test-output", { recursive: true });
  let browser = await chromium.launch({
    executablePath: process.env.CH_BROWSER,
  });
  try {
    let p = await browser.newPage({ viewport: { width: 1230, height: 820 } });
    p.on("pageerror", (e) => console.log(e.message));
    await p.addInitScript(() => {
      window.webkit = {
        messageHandlers: {
          bridge: {
            postMessage(o) {
              if (o.action === "ready")
                setTimeout(() => {
                  receive({
                    kind: "init",
                    db: JSON.parse(localStorage.db || '{"items":[],"cfg":{}}'),
                  });
                  demo();
                }, 0);
              if (o.action === "save") localStorage.db = JSON.stringify(o.db);
              if (o.action === "export") window.out = o.files;
            },
          },
        },
      };
    });
    await p.goto(
      require("url").pathToFileURL(path.resolve("UI/index.html")).href,
    );
    await p.waitForSelector(".msg", { timeout: 3000 });
    let shot = (name) => p.screenshot({ path: "test-output/" + name + ".png" }),
      ev = (s) => p.evaluate(s);
    async function mark(sel, i = 0, end = sel) {
      let r = await ev(
        `(()=>{let a=document.querySelector('${sel}').getBoundingClientRect(),b=document.querySelector('${end}').getBoundingClientRect();return [a.left+1,a.y+a.height/2,b.right-2,b.bottom-12]})()`,
      );
      await p.mouse.move(r[0], r[1]);
      await p.mouse.down();
      await p.mouse.move(r[2], r[3], { steps: 12 });
      await p.mouse.up();
      await p.locator("#bar button").nth(i).click({ timeout: 1500 });
    }
    await mark("strong:not(.line strong)", 0);
    await mark(".msg h2", 2);
    await mark(".msg p:nth-of-type(2)", 1);
    await p.locator(".card").first().getByText("编辑").click();
    await p.fill(
      "textarea",
      "关于注意力的笔记\n**复述**能帮助我发现哪里没读懂。",
    );
    await shot("批注");
    await p.getByText("保存批注").click();
    await p.locator(".card").first().getByText("☆").click();
    await p.locator("blockquote").selectText();
    await p
      .locator("blockquote")
      .dispatchEvent("mouseup", { button: 0, clientX: 350, clientY: 400 });
    await shot("阅读窗");
    await p.locator("#bar button").nth(5).click({ timeout: 1000 });
    await p.reload();
    await p.waitForSelector(".msg");
    assert(
      await ev(
        "items.length===4&&ranges.size===4&&items.some(h=>h.star&&h.note)",
      ),
    );
    await p.locator("nav button").nth(1).click();
    await shot("全部对话");
    for (let sel of [
      "td:nth-child(2)",
      "pre code",
      ".msg p",
      ".msg h2",
      "article.user p",
    ]) {
      await p.locator(sel).first().selectText();
      await p
        .locator(sel)
        .first()
        .dispatchEvent("mouseup", { button: 0, clientX: 350, clientY: 400 });
      await p.locator("#bar button").nth(3).click({ timeout: 1500 });
    }
    await ev("exportMD(items)");
    fs.writeFileSync("test-output/练习导出.md", await ev("out[0].body"));
    console.log(await ev("items.map(h=>h.quote)"));
    let result = await ev(
      `(()=>{let m={id:'long',title:'长对话',project:'测试',messages:Array.from({length:1000},(_,i)=>({id:String(i),role:'assistant',text:'重复文字 第一处。重复文字 第二处。'+i}))};let t=performance.now();loadThread(m);let load=performance.now()-t;let x=index(messages.get('884'));let h=make(x,9,13,'重复文字');change(h,{});m.title='重命名';loadThread(m);go(h);let y=ranges.get(h.uid).getBoundingClientRect().y;let exact=ranges.get(h.uid).toString();m.messages[884].text='已改写';loadThread(m);return {load,y,exact,status:statusMap.get(h.uid)}})()`,
    );
    console.log(result);
    assert(
      result.y > 0 &&
        result.y < 820 &&
        result.exact === "重复文字" &&
        result.status.includes("变化"),
    );
    await p.setViewportSize({ width: 1010, height: 680 });
    let extended = await ev(`(()=>{
 let m={id:'t1',title:'方法与行动',project:'阅读',messages:[{id:'a',role:'assistant',text:'第一行 **中文**。\\n\\n第二段 _English_。'}]}
 loadThread(m);let n=document.querySelectorAll('.msg p'),s=getSelection(),r=new Range();r.setStart(n[0].firstChild,0);r.setEnd(n[1].lastChild,1);s.removeAllRanges();s.addRange(r);main.dispatchEvent(new MouseEvent('mouseup',{clientX:333}));bar.children[1].click()
 let h=items.at(-1),q=h.quote
 if(!q.includes('中文')||!q.includes('English')||!q.includes('\\n'))throw Error(q)
 change(h,{note:'保留',star:true,color:3});change(h,{star:false,note:'改注',color:4});$('#plus').click();go(h)
 if(!ranges.has(h.uid)||!CSS.highlights.get('c4').size||h.star)throw Error('edit')
 let orig=page.textContent;remove(h);form.querySelector('button').click();if(page.textContent!==orig||items.includes(h))throw Error('delete')
 let t=performance.now();for(let i=0;i<15;i++){loadThread({...m,id:'t'+(i%3)});$('#panel').click();$('#panel').click()}let elapsed=performance.now()-t
 let a=index(messages.get('a'));t=performance.now();for(let i=0;i<100;i++){let h=make(a,0,3,'第一行');change(h,{note:'笔记'+i})}
 let duration=performance.now()-t;view=1;$('#search').value='笔记56';if(filtered().length!==1)throw Error('search')
 $('#search').value='';exportMD(items);let all=out[0].body;if(!all.includes('方法与行动')||!all.includes('阅读练习'))throw Error('multi')
 exportMD(items,true);if(out.length<2)throw Error('vault')
 return {multi:q,elapsed,duration,count:items.length,groups:out.length}
})()`);
    console.log(extended);
  } finally {
    await browser.close();
  }
})().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
