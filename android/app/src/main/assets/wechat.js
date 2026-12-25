function isWx(x) {
  return x?.id?.startsWith("wx-");
}
function authorLabel(h) {
  return isWx(h) ? h.author || h.project : h.role === "user" ? "我" : "Codex";
}
function wxLibrary() {
  if (box.open) return;
  modal("微信公众号");
  box.classList.add("shelf");
  let url = el("input"),
    submit = button("收藏并阅读", () => {
      if (
        !/^https?:\/\/mp\.weixin\.qq\.com\/s[/?]/.test(url.value.trim()) ||
        url.value.length > 4000
      ) {
        $("#wxStatus").textContent = "请粘贴完整的微信文章链接";
        return;
      }
      submit.disabled = true;
      $("#wxStatus").textContent = "正在保存文章和图片…";
      send("collect", { url: url.value.trim() });
    });
  submit.id = "wxAdd";
  url.type = "url";
  url.placeholder = "粘贴 mp.weixin.qq.com 文章链接";
  url.onkeydown = (e) => {
    if (e.key === "Enter") submit.click();
  };
  const line = el("div", "", "line"),
    status = el("small", "正在读取本地文章…"),
    search = el("input"),
    list = el("div");
  status.id = "wxStatus";
  search.id = "wxQuery";
  search.type = "search";
  search.placeholder = "搜索标题、作者或公众号";
  list.id = "wxList";
  line.append(url, submit);
  form.append(line, status, el("p", "我的文章", "shelfLabel"), search, list);
  send("articles");
}
function wxList(list) {
  const q = $("#wxQuery"),
    target = $("#wxList");
  if (!q || !box.open) return;
  $("#wxStatus").textContent =
    "收藏到 本地资料库 / 读书 / 微信公众号 · 云盘可能同步";
  q.oninput = () => {
    const results = list.filter((m) =>
      [m.title, m.project, m.author, m.translator]
        .join(" ")
        .toLowerCase()
        .includes(q.value.trim().toLowerCase()),
    );
    target.replaceChildren();
    if (!results.length)
      target.append(
        el(
          "p",
          q.value
            ? "没有匹配的文章"
            : "粘贴第一篇文章的链接，或用原来的 command 收藏。",
          "meta",
        ),
      );
    for (const m of results) {
      let b = button(
        "",
        () => {
          box.close();
          tip("正在打开文章…");
          send("open", { id: m.id });
        },
        m.title,
      );
      b.append(
        el("small", [m.project, m.date].filter(Boolean).join("  ·  ")),
        el("b", m.title),
        el(
          "small",
          [
            m.author,
            m.translator ? m.translator + " 译" : "",
            items.filter((h) => h.id === m.id).length + " 条划线",
          ]
            .filter(Boolean)
            .join("  ·  "),
        ),
      );
      target.append(b);
    }
  };
  q.oninput();
}
function wxBody(d, m, data) {
  const tokens = [];
  let body = m.text.replace(
    /!\[\[附件\/微信公众号\/([a-f0-9]{24}\.(?:jpg|png|gif|webp))\]\]|\[\^(\d+)\](:)?/g,
    (_, file, n, end) => {
      tokens.push({ file, n, end });
      return "⟪WX" + tokens.length + "⟫";
    },
  );
  d.innerHTML = safe(body);
  const nodes = [],
    walk = document.createTreeWalker(d, NodeFilter.SHOW_TEXT);
  while (walk.nextNode())
    if (walk.currentNode.data.includes("⟪WX")) nodes.push(walk.currentNode);
  for (const node of nodes) {
    const f = document.createDocumentFragment();
    for (const s of node.data.split(/(⟪WX\d+⟫)/)) {
      let t = tokens[Number(/^⟪WX(\d+)⟫$/.exec(s)?.[1]) - 1];
      if (!t) {
        f.append(s);
        continue;
      }
      if (t.file) {
        let img = el("img");
        img.alt = "文章插图";
        let src = data.images[t.file];
        if (src) {
          img.src = src;
          f.append(img);
        } else f.append(el("small", "图片暂不可用，请查看微信原文"));
      } else {
        const ref = t.end ? "note" : "ref",
          dest = t.end ? "ref" : "note";
        const b = button(
          "[" + t.n + "]",
          () => $("#" + dest + t.n)?.scrollIntoView({ block: "center" }),
          t.end ? "返回正文" : "查看脚注",
        );
        b.id = ref + t.n;
        b.className = "foot";
        f.append(b);
      }
    }
    node.replaceWith(f);
  }
}
