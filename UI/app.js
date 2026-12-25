"use strict";
const $ = (s) => document.querySelector(s),
  el = (t, s = "", c = "") => {
    const e = document.createElement(t);
    e.textContent = s;
    e.className = c;
    return e;
  };
const send = (action, data = {}) =>
  window.webkit.messageHandlers.bridge.postMessage({ action, ...data });
const colors = ["#ebc34d", "#73c996", "#7eb6ed", "#eb91af", "#b399e7"],
  defaults = [
    "黄色 · 重要观点",
    "绿色 · 方法与行动",
    "蓝色 · 知识与事实",
    "粉色 · 灵感与表达",
    "紫色 · 疑问与争议",
  ];
const css = el(
  "style",
  colors
    .map((c, i) => "::highlight(c" + i + "){background:" + c + "61}")
    .join(""),
);
document.head.append(css);
const button = (s, fn, t = s) => {
  let b = el("button", s);
  b.title = t;
  b.onclick = fn;
  return b;
};
const safe = (s) =>
  DOMPurify.sanitize(marked.parse(s, { breaks: true }), {
    ALLOWED_TAGS:
      "p h1 h2 h3 h4 h5 h6 pre code em strong del ul ol li blockquote table thead tbody tr td th br hr a sup sub details summary".split(
        " ",
      ),
    ALLOWED_ATTR: ["start"],
    ALLOW_DATA_ATTR: false,
  });
let items = [],
  cfg = {},
  cur = {},
  messages = new Map(),
  ranges = new Map(),
  statusMap = new Map(),
  view = 0,
  selected = new Set(),
  active,
  rebind,
  tabTimer,
  flashTimer,
  limit = 80,
  editing,
  dirty = false;
const page = $("#page"),
  bar = $("#bar"),
  box = $("#box"),
  form = $("#form"),
  cards = $("#cards"),
  main = $("main");
function tip(t) {
  $("#tip").textContent = t;
  $("#tip").hidden = false;
  clearTimeout(tabTimer);
  tabTimer = setTimeout(() => ($("#tip").hidden = true), 4200);
}
function save() {
  send("save", { db: { version: 1, items, cfg } });
}
function init(db) {
  items = db.items;
  cfg = { names: [...defaults], color: 0, width: 346, size: 17, ...db.cfg };
  apply();
  draw();
  if (!cur.id) welcome();
}
function welcome() {
  page.replaceChildren(
    el("small", "CODEX　/　阅读中心"),
    el("h1", "划线与阅读笔记"),
    el(
      "p",
      "打开 Codex 对话或微信公众号文章，拖选文字即可标记。你的笔记独立保存在这台 Mac 上。",
    ),
    button("选择对话  →", choose),
    button("微信公众号  →", wxLibrary),
    button("试用练习页", demo),
  );
}
function apply() {
  document.documentElement.style.setProperty("--w", cfg.width + "px");
  document.documentElement.style.setProperty("--size", cfg.size + "px");
  $("aside").hidden = !!cfg.hidden;
  let f = $("#filter"),
    i = f.selectedIndex;
  f.replaceChildren(
    ...["全部颜色", ...cfg.names, "下划线"].map((x) => el("option", x)),
  );
  f.selectedIndex = Math.max(0, i);
}
function modal(t) {
  $("#heading").textContent = t;
  form.replaceChildren();
  bar.hidden = true;
  if (!box.open) box.showModal();
}
function choose() {
  send("list");
}
function chooser(list) {
  modal("对话与手机文章");
  let q = el("input"),
    d = el("div");
  d.id = "list";
  q.placeholder = "按标题筛选";
  form.append(q, d);
  q.oninput = () => {
    d.replaceChildren(
      ...list
        .filter((x) => x.title.toLowerCase().includes(q.value.toLowerCase()))
        .slice(0, 120)
        .map((x) =>
          button((x.mobile?"手机 · ":"")+x.title + "　· " + x.id.slice(-6), () => {
            box.close();
            send("open", { id: x.id });
          }),
        ),
    );
  };
  q.oninput();
  q.focus();
}
function demo() {
  loadThread({
    id: "demo",
    title: "阅读练习 · 如何理解注意力",
    project: "练习",
    messages: [
      {
        id: "ask",
        role: "user",
        text: "为什么读完一页书，有时却想不起刚才读了什么？",
      },
      {
        id: "answer",
        role: "assistant",
        text: '## 注意力与记忆\n我们很容易把**看过**当成理解。读完一段，合上书，试着用自己的话复述它。\n\n如果一句话让你停下来，可以先记下它，再写一句你自己的疑问。\n\n> 阅读时留下的疑问，往往是下一次阅读的起点。\n\n| 动作 | 例子 |\n|---|---|\n| 提取 | Recall |\n| 联系 | 对照旧笔记 |\n\n~~~js\nconst note = "中文 & English";\n~~~',
      },
    ],
  });
}
let refreshTimeout;
function endRefresh() {
  clearTimeout(refreshTimeout);
  $("#refresh").disabled = false;
  $("#refresh").textContent = "刷新";
}
function revealLatest() {
  const last = page.lastElementChild;
  if (last)
    main.scrollTop +=
      last.getBoundingClientRect().top - main.getBoundingClientRect().top - 18;
}
function loadThread(data, jump, quote, color, refresh = false) {
  endRefresh();
  if (refresh && data.id !== cur.id) return;
  if (box.open) {
    tip("请先关闭编辑窗");
    return;
  }
  const same = cur.id === data.id;
  const tail = page.lastElementChild;
  const bottom =
    !tail ||
    tail.getBoundingClientRect().bottom <=
      main.getBoundingClientRect().bottom + 64;
  const count = messages.size;
  let old = same ? main.scrollTop : 0;
  const firstNew = data.messages.findIndex((m) => !messages.has(m.id));
  const changed =
    !same ||
    count !== data.messages.length ||
    data.messages.some((m, i) => {
      const prev = messages.get(m.id);
      return (
        !prev ||
        prev.pos !== i ||
        prev.source !== m.text ||
        prev.role !== m.role
      );
    });
  const delta = data.messages.length - count;
  let feedback =
    delta > 0
      ? "新增 " + delta + " 条消息"
      : changed
        ? "对话内容已更新"
        : "本地已是最新";
  if (data.state === "turn_aborted") feedback += " · 上一轮已中止";
  else if (data.state === "task_started") feedback += " · 等待回复写入";
  if (
    refresh &&
    !changed &&
    !isWx(data) &&
    data.title === cur.title &&
    data.project === cur.project
  ) {
    draw();
    tip(feedback);
    return;
  }
  cur = { id: data.id, title: data.title, project: data.project };
  const wx = isWx(data);
  if (!same && !jump) view = 0;
  if (wx)
    Object.assign(cur, {
      url: data.url,
      author: data.author,
      translator: data.translator,
      date: data.date,
    });
  $("#wx").classList.toggle("on", wx);
  $("#source").hidden = data.project === "手机文章";
  $("#source").textContent = wx ? "微信原文 ↗" : "打开 Codex ↗";
  $("nav button").textContent = wx || data.project === "手机文章" ? "当前文章" : "当前对话";
  $("#latest").textContent = wx ? "到文末" : "到最新";
  $("#title").textContent = data.title;
  $("#tip").hidden = true;
  messages.clear();
  bar.hidden = true;
  page.replaceChildren();
  for (let [pos, m] of data.messages.entries()) {
    let a = el("article", "", m.role),
      d = el("div");
    d.className = "msg";
    if (wx) {
      wxBody(d, m, data);
      a.append(
        el("small", "微信公众号　 /　" + data.project),
        el("h1", data.title),
        el(
          "div",
          [
            data.author,
            data.translator ? data.translator + " 译" : "",
            data.date,
          ]
            .filter(Boolean)
            .join("　·　"),
          "meta",
        ),
        d,
      );
    } else {
      d.innerHTML = safe(m.text);
      a.append(el("small", m.role === "user" ? "我" : "Codex"), d);
    }
    page.append(a);
    messages.set(m.id, { d, pos, role: m.role, id: m.id, source: m.text });
  }
  for (let h of items)
    if (h.id === cur.id) {
      h.title = cur.title;
      h.project = cur.project;
    }
  main.scrollTop = old;
  draw();
  if (refresh) {
    if (bottom && firstNew >= 0) {
      const target = page.children[firstNew];
      main.scrollTop +=
        target.getBoundingClientRect().top -
        main.getBoundingClientRect().top -
        18;
    } else if (bottom && changed) main.scrollTop = main.scrollHeight;
    else if (!bottom && delta > 0) feedback += " · 点击「到最新」查看";
    tip(feedback);
  }
  if (jump && wx)
    Promise.allSettled(
      [...page.querySelectorAll("img")].map((i) => i.decode()),
    ).then(() => {
      if (cur.id === jump.id) go(jump);
    });
  else if (jump) go(jump);
  if (quote) capture(quote, color);
}
function index(m) {
  if (m.nodes) return m;
  let w = document.createTreeWalker(m.d, NodeFilter.SHOW_TEXT),
    n;
  m.nodes = [];
  m.text = "";
  while ((n = w.nextNode()))
    if (n.length) {
      m.nodes.push({ n, start: m.text.length });
      m.text += n.data;
    }
  return m;
}
function range(m, start, end) {
  let a = m.nodes.find((x) => x.start + x.n.length > start),
    b = m.nodes.find((x) => x.start + x.n.length >= end);
  if (!a || !b) return;
  let r = new Range();
  r.setStart(a.n, start - a.start);
  r.setEnd(b.n, end - b.start);
  return r;
}
function anchor(m, a, b) {
  let raw = m.text.slice(a, b);
  return {
    ...cur,
    mid: m.id,
    pos: m.pos,
    role: m.role,
    start: a,
    raw,
    before: m.text.slice(Math.max(0, a - 48), a),
    after: m.text.slice(b, b + 48),
    length: m.text.length,
  };
}
function locate(h) {
  let m = messages.get(h.mid);
  if (!m || m.role !== h.role) return "原文暂未加载或已移除";
  index(m);
  if (
    h.raw &&
    h.start >= 0 &&
    m.text.slice(h.start, h.start + h.raw.length) === h.raw &&
    (m.hash ??= fingerprint(m.text)) === h.fingerprint
  ) {
    ranges.set(h.uid, range(m, h.start, h.start + h.raw.length));
    return "已定位";
  }
  let all = [],
    match = [];
  if (!h.raw) return "无法定位";
  for (
    let i = m.text.indexOf(h.raw);
    i >= 0;
    i = m.text.indexOf(h.raw, i + 1)
  ) {
    all.push(i);
    let b = i + h.raw.length;
    if (
      (h.before ? m.text.slice(0, i).endsWith(h.before) : i === 0) &&
      (h.after ? m.text.startsWith(h.after, b) : b === m.text.length)
    )
      match.push(i);
  }
  let i =
    match.length === 1
      ? match[0]
      : match.includes(h.start) && h.fingerprint === fingerprint(m.text)
        ? h.start
        : -1;
  if (i < 0) return all.length > 1 ? "存在多个候选位置" : "原文可能发生变化";
  ranges.set(h.uid, range(m, i, i + h.raw.length));
  return "已定位";
}
function fingerprint(s) {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++)
    h = Math.imul(h ^ s.charCodeAt(i), 16777619);
  return s.length + "-" + (h >>> 0);
}
function draw() {
  ranges.clear();
  statusMap.clear();
  CSS.highlights.clear();
  let groups = Array.from({ length: 6 }, () => new Highlight());
  for (let h of items)
    if (h.id === cur.id) {
      statusMap.set(h.uid, locate(h));
      let r = ranges.get(h.uid);
      if (r) groups[h.color].add(r);
    }
  groups.forEach((g, i) => CSS.highlights.set(i === 5 ? "under" : "c" + i, g));
  render();
}
function go(h) {
  if (h.id !== cur.id) {
    if (h.id === "demo") {
      demo();
      go(h);
    } else send("open", { id: h.id, jump: h.uid });
    return;
  }
  let r = ranges.get(h.uid);
  if (!r) return tip(statusMap.get(h.uid) || "无法定位");
  let rect = r.getBoundingClientRect();
  main.scrollTop +=
    rect.top - main.getBoundingClientRect().top - main.clientHeight * 0.32;
  r.startContainer.parentElement
    .closest("td,th")
    ?.scrollIntoView({ block: "nearest", inline: "center" });
  CSS.highlights.set("focusline", new Highlight(r));
  clearTimeout(flashTimer);
  flashTimer = setTimeout(() => CSS.highlights.delete("focusline"), 1350);
}
function place(x, y, bottom) {
  bar.hidden = false;
  let w = bar.offsetWidth,
    h = bar.offsetHeight;
  bar.style.left = Math.max(5, Math.min(innerWidth - w - 5, x - w / 2)) + "px";
  bar.style.top =
    Math.max(
      4,
      y > h + 9 ? y - h - 7 : Math.min(innerHeight - h - 4, bottom + 7),
    ) + "px";
}
function change(h, patch) {
  Object.assign(h, patch, { updated: new Date().toISOString() });
  if (!items.includes(h)) items.push(h);
  save();
  bar.hidden = true;
  getSelection().removeAllRanges();
  draw();
}
function remove(h) {
  modal("删除这条划线及批注？");
  form.append(
    el("p", h.quote.slice(0, 150)),
    button("确认删除", () => {
      items = items.filter((x) => x !== h);
      selected.delete(h.uid);
      box.close();
      save();
      draw();
    }),
  );
}
function toolbar(h, x, y, b) {
  active = h;
  bar.replaceChildren();
  colors.forEach((color, i) => {
    let btn = button("", () => change(h, { color: i }), cfg.names[i]),
      dot = el("span", "", "dot");
    dot.style.background = color;
    btn.append(dot);
    bar.append(btn);
  });
  bar.append(
    button("U̲", () => change(h, { color: 5 }), "下划线"),
    button("✎", () => edit(h), "批注"),
    button(h.star ? "★" : "☆", () => change(h, { star: !h.star }), "收藏"),
    button("⧉", () => copy(h), "复制"),
  );
  if (items.includes(h)) bar.append(button("×", () => remove(h), "删除"));
  place(x, y, b);
}
function copy(h) {
  send("copy", { text: h.quote });
  bar.hidden = true;
}
function make(m, a, b, quote) {
  let r = range(m, a, b);
  return {
    ...anchor(m, a, b),
    fingerprint: fingerprint(m.text),
    uid: crypto.randomUUID(),
    quote,
    code: !!r.startContainer.parentElement.closest("pre"),
    color: cfg.color,
    note: "",
    tags: "",
    star: false,
    created: new Date().toISOString(),
  };
}
function capture(q, color) {
  let matches = [];
  for (let m of messages.values()) {
    index(m);
    let i = m.text.indexOf(q);
    if (i >= 0) {
      matches.push([m, i]);
      if (m.text.indexOf(q, i + 1) >= 0) matches.push(null);
    }
  }
  if (matches.length !== 1)
    return tip("原文不唯一或格式有变化，请在阅读窗重新选字");
  let [m, i] = matches[0],
    h = make(m, i, i + q.length, q);
  let target =
    items.find(
      (x) =>
        x.id === h.id &&
        x.mid === h.mid &&
        x.start === h.start &&
        x.raw === h.raw,
    ) || h;
  change(target, { color: color ?? cfg.color });
  go(target);
}
main.onmouseup = (e) => {
  if (e.button !== 0) return;
  let s = getSelection();
  if (!s.rangeCount || s.isCollapsed) {
    for (let [id, r] of ranges)
      if (
        [...r.getClientRects()].some(
          (a) =>
            e.clientX >= a.left &&
            e.clientX <= a.right &&
            e.clientY >= a.top &&
            e.clientY <= a.bottom,
        )
      )
        return toolbar(
          items.find((h) => h.uid === id),
          e.clientX,
          e.clientY,
          e.clientY + 12,
        );
    bar.hidden = true;
    return;
  }
  let r = s.getRangeAt(0),
    m = [...messages.values()].find(
      (m) => m.d.contains(r.startContainer) && m.d.contains(r.endContainer),
    );
  if (!m) return tip("请在同一条消息中选字");
  index(m);
  let p = new Range();
  p.selectNodeContents(m.d);
  p.setEnd(r.startContainer, r.startOffset);
  let a = p.toString().length,
    b = a + r.toString().length;
  if (!r.toString().trim()) return;
  let h = make(m, a, b, s.toString());
  if (rebind) {
    if (h.raw !== rebind.raw) return tip("请选中与已保存划线完全一致的文字");
    let old = rebind;
    rebind = null;
    return change(old, { ...anchor(m, a, b), fingerprint: h.fingerprint });
  }
  let existing = items.find(
    (t) => t.id === h.id && t.mid === h.mid && t.start === a && t.raw === h.raw,
  );
  if (cfg.quick && !existing) return change(h, {});
  let f = r.getBoundingClientRect();
  toolbar(existing || h, e.clientX, f.top, f.bottom);
};
bar.onmousedown = (e) => e.preventDefault();
document.addEventListener("mousedown", (e) => {
  if (!bar.contains(e.target)) bar.hidden = true;
});
main.onscroll = () => (bar.hidden = true);
function edit(h) {
  modal("我的批注");
  let t = el("textarea"),
    g = el("input");
  t.value = h.note;
  g.value = h.tags;
  t.placeholder = "写下你的想法，支持 Markdown";
  g.placeholder = "标签，用空格或逗号分隔";
  form.append(
    el("div", h.quote, "quote fold"),
    t,
    g,
    button("保存批注", () => {
      change(h, {
        note: t.value,
        tags: g.value,
        noteTime: new Date().toISOString(),
      });
      box.close();
    }),
    button("修改颜色与样式", (e) => {
      box.close();
      toolbar(h, e.clientX, e.clientY, e.clientY + 10);
    }),
  );
  if (items.includes(h))
    form.append(
      button("重新关联 · 关闭后重新选择相同原文", () => {
        box.close();
        rebind = h;
        tip("请选择相同原文，Esc 取消");
      }),
    );
  t.focus();
}
const day = (s) => new Date(s).toLocaleDateString("sv-SE"),
  time = (s) => day(s) + " " + new Date(s).toTimeString().slice(0, 5);
const byPos = (a, b) =>
  a.id.localeCompare(b.id) || a.pos - b.pos || a.start - b.start;
function filtered() {
  let f = $("#filter").selectedIndex - 1,
    q = $("#search").value.toLowerCase();
  return items
    .filter(
      (h) =>
        [h.id === cur.id, true, h.star, h.note][view] &&
        (f < 0 || h.color === f) &&
        [
          h.quote,
          h.note,
          h.tags,
          h.title,
          h.project,
          h.author,
          h.translator,
          isWx(h) ? "微信公众号" : "Codex",
        ]
          .join(" ")
          .toLowerCase()
          .includes(q) &&
        h.tags.includes($("#tag").value) &&
        h.project.includes($("#project").value) &&
        h.title.includes($("#thread").value) &&
        (!$("#date").value || day(h.created) === $("#date").value) &&
        (!$("#stars").checked || h.star) &&
        (!$("#notes").checked || h.note),
    )
    .sort(
      [
        byPos,
        (a, b) => b.created.localeCompare(a.created),
        (a, b) => a.created.localeCompare(b.created),
      ][$("#order").selectedIndex],
    );
}
function render() {
  let list = filtered(),
    scroll = cards.scrollTop;
  cards.replaceChildren();
  $("#count").textContent = list.length;
  document.querySelectorAll("nav button").forEach((b, i) => {
    b.classList.toggle("on", i === view);
    b.onclick = () => {
      view = i;
      cards.scrollTop = 0;
      render();
    };
  });
  if (!list.length)
    cards.append(
      el(
        "p",
        items.length ? "没有符合条件的划线" : "拖选正文，点一个颜色。",
        "meta",
      ),
    );
  let groups = new Map();
  for (let h of list.slice(0, limit)) {
    let parent = cards;
    if (view) {
      if (!groups.has(h.id)) {
        let d = el("details");
        d.open = true;
        d.append(
          el(
            "summary",
            h.project +
              " / " +
              h.title +
              "  (" +
              list.filter((t) => t.id === h.id).length +
              ")",
          ),
          button(isWx(h) ? "导出该文章全部划线" : "导出该对话全部划线", () =>
            exportMD(items.filter((x) => x.id === h.id)),
          ),
        );
        cards.append(d);
        groups.set(h.id, d);
      }
      parent = groups.get(h.id);
    }
    let c = el("div", "", "card"),
      q = el("div", h.quote, "quote fold"),
      check = el("input"),
      top = el("div", "", "line");
    check.type = "checkbox";
    check.checked = selected.has(h.uid);
    check.onchange = () =>
      check.checked ? selected.add(h.uid) : selected.delete(h.uid);
    q.style.setProperty("--c", colors[h.color] || "#d89342");
    q.onclick = () => go(h);
    top.append(
      check,
      el("small", authorLabel(h) + " · " + time(h.created)),
      button(h.star ? "★" : "☆", () => change(h, { star: !h.star })),
      button("复制", () => copy(h)),
    );
    c.append(top, q);
    if (h.quote.length > 55 || h.quote.split("\n").length > 3)
      c.append(button("展开 / 收起", () => q.classList.toggle("fold")));
    if (h.note) {
      let n = el("div", "", "note");
      n.innerHTML = safe(h.note);
      c.append(el("small", "我的批注"), n);
    }
    c.append(
      el(
        "small",
        [h.tags, statusMap.get(h.uid) || "切换后定位"]
          .filter(Boolean)
          .join(" · "),
      ),
      el("br"),
      button("定位 ↗", () => go(h)),
      button("编辑", () => edit(h)),
      button("删除", () => remove(h)),
    );
    parent.append(c);
  }
  if (list.length > limit)
    cards.append(
      button("加载更多", () => {
        limit += 80;
        render();
      }),
    );
  cards.scrollTop = scroll;
}
function markdown(rows, title) {
  const hasWx = rows.some(isWx),
    onlyWx = rows.every(isWx);
  let a = [...rows].sort(byPos),
    lines = [
      "---",
      "title: " + JSON.stringify(title),
      "source: " +
        (onlyWx ? "微信公众号" : hasWx ? "Codex 与微信公众号" : "Codex"),
      ...(onlyWx && a.every((h) => h.id === a[0].id)
        ? [
            "url: " + JSON.stringify(a[0].url),
            "author: " + JSON.stringify(a[0].author || ""),
            "translator: " + JSON.stringify(a[0].translator || ""),
            "published: " + JSON.stringify(a[0].date || ""),
          ]
        : []),
      "project: " + JSON.stringify([...new Set(a.map((x) => x.project))]),
      hasWx ? "type: 阅读划线" : "type: 对话划线",
      "created: " + day(a.map((x) => x.created).sort()[0]),
      "updated: " + day(new Date()),
      "highlights: " + a.length,
      onlyWx
        ? "tags: [微信公众号, 划线笔记]"
        : hasWx
          ? "tags: [Codex, 微信公众号, 划线笔记]"
          : "tags: [Codex, 划线笔记]",
      "---",
      "",
      "# " + title,
      "",
    ];
  let prev = "";
  for (let [i, h] of a.entries()) {
    if (h.id !== prev) {
      lines.push("## " + h.project + " / " + h.title, "");
      prev = h.id;
    }
    let quote = h.quote;
    if (h.code) {
      let fence = "~".repeat(
        Math.max(3, ...[...quote.matchAll(/~+/g)].map((m) => m[0].length + 1)),
      );
      quote = fence + "\n" + quote + "\n" + fence;
    } else if (cfg.equal && !quote.includes("\n")) quote = "==" + quote + "==";
    lines.push(
      "<!-- highlight:" + h.uid + " -->",
      "### " +
        String(i + 1).padStart(2, "0") +
        "｜" +
        (cfg.names[h.color] || "下划线"),
      "",
      quote
        .split("\n")
        .map((s) => "> " + s)
        .join("\n"),
      "",
    );
    if (h.note) lines.push("**我的批注**", "", h.note, "");
    lines.push(
      [time(h.created), authorLabel(h), h.tags].filter(Boolean).join(" · "),
      "",
      isWx(h)
        ? "[微信原文](" + h.url + ")"
        : h.project === "手机文章" ? "手机文章 · " + h.id
        : h.id === "demo"
          ? "本机练习"
          : "[返回原始对话](codex://threads/" + h.id + ")",
      "",
      "---",
      "",
    );
  }
  return lines.join("\n");
}
function exportMD(rows, vault = false) {
  if (!rows.length) return tip("这个范围没有划线");
  let a = [];
  if (vault) {
    for (let id of new Set(rows.map((x) => x.id))) {
      let group = rows.filter((x) => x.id === id),
        h = group[0];
      a.push({
        id,
        title: h.title,
        project: h.project,
        body: markdown(group, h.title),
      });
    }
  } else {
    let title = rows.every((h) => h.id === rows[0].id)
      ? rows[0].title
      : "划线汇总";
    a.push({ id: "notes", title, body: markdown(rows, title) });
  }
  send("export", { files: a, vault });
  box.close();
}
$("#export").onclick = () => {
  modal("导出 Markdown");
  for (let [label, rows] of [
    [isWx(cur) ? "当前文章" : "当前对话", items.filter((h) => h.id === cur.id)],
    ["全部", items],
    ["微信公众号", items.filter(isWx)],
    ["Codex 对话", items.filter((h) => !isWx(h))],
    ["筛选结果", filtered()],
    ["勾选", items.filter((h) => selected.has(h.uid))],
    ["收藏", items.filter((h) => h.star)],
    ["批注", items.filter((h) => h.note)],
  ]) {
    let b = button(label + "　" + rows.length, () => exportMD(rows));
    b.disabled = !rows.length;
    form.append(b);
  }
  form.append(
    button("手动更新 Obsidian · 所有笔记", () => exportMD(items, true)),
    el(
      "small",
      "按项目或公众号写入 Codex划线笔记。仅点击时写入，可能同步到云端。",
    ),
  );
  for (let p of new Set(items.map((h) => h.project)))
    form.append(
      button("项目 · " + p, () =>
        exportMD(items.filter((h) => h.project === p)),
      ),
    );
};
$("#prefs").onclick = () => {
  modal("阅读设置");
  cfg.names.forEach((name, i) => {
    let line = el("div", "", "line"),
      input = el("input"),
      d = button(
        i === cfg.color ? "✓" : "○",
        () => {
          cfg.color = i;
          save();
          $("#prefs").click();
        },
        "设为默认",
      );
    d.style.color = colors[i];
    input.value = name;
    input.onchange = () => {
      cfg.names[i] = input.value.trim() || defaults[i];
      apply();
      save();
    };
    line.append(d, input);
    form.append(line);
  });
  for (let [k, l] of [
    ["quick", "快速划线"],
    ["equal", "导出单行时加 ==高亮=="],
  ])
    form.append(
      button((cfg[k] ? "✓ " : "○ ") + l, () => {
        cfg[k] = !cfg[k];
        save();
        $("#prefs").click();
      }),
    );
  form.append(
    button("恢复颜色默认值", () => {
      cfg.names = [...defaults];
      cfg.color = 0;
      apply();
      save();
      box.close();
    }),
    button("设置阅读窗快捷键", setKeys),
    button("切换本地笔记库", () => {
      box.close();
      send("library");
    }),
    button("备份本地笔记", () => send("backup")),
    button("从备份恢复", () => send("restore")),
    button("打开数据目录", () => send("folder")),
    button("Codex 辅助功能授权", () => send("ax")),
    button("练习页", () => {
      box.close();
      demo();
    }),
  );
};
$("#grip").onpointerdown = (e) => {
  let g = e.target;
  g.setPointerCapture(e.pointerId);
  g.onpointermove = (e) => {
    cfg.width = Math.min(640, Math.max(284, innerWidth - e.clientX));
    document.documentElement.style.setProperty("--w", cfg.width + "px");
  };
  g.onpointerup = () => {
    g.onpointermove = null;
    save();
  };
};
$("#panel").onclick = () => {
  cfg.hidden = !cfg.hidden;
  apply();
  save();
};
for (let [i, n] of [
  ["minus", -1],
  ["plus", 1],
])
  $("#" + i).onclick = () => {
    cfg.size = Math.min(32, Math.max(12, cfg.size + n));
    apply();
    save();
  };
$("#wx").onclick = wxLibrary;
box.addEventListener("close", () => box.classList.remove("shelf"));
$("#pick").onclick = choose;
$("#source").onclick = () => {
  if (isWx(cur)) return send("wxSource", { url: cur.url });
  if (cur.id && cur.id !== "demo") send("source", { id: cur.id });
};
$("#latest").onclick = () => {
  if (isWx(cur)) main.scrollTop = main.scrollHeight;
  else revealLatest();
};
$("#follow").onclick = () => send("follow");
$("#refresh").onclick = () => {
  if (cur.id === "demo") {
    demo();
    tip("练习页已刷新");
    return;
  }
  if (!cur.id) return choose();
  $("#refresh").disabled = true;
  $("#refresh").textContent = "读取中…";
  refreshTimeout = setTimeout(() => {
    endRefresh();
    tip("读取时间较长，可重新刷新");
  }, 15000);
  send("refresh", { id: cur.id });
};
$("#more").onclick = () => ($("#filters").hidden = !$("#filters").hidden);
$("#close").onclick = () => box.close();
document.querySelectorAll("section input,section select").forEach(
  (e) =>
    (e.oninput = () => {
      limit = 80;
      render();
    }),
);
document.onkeydown = (e) => {
  if (e.key === "Escape") {
    rebind = null;
    bar.hidden = true;
  }
};
window.receive = (o) => {
  switch (o.kind) {
    case "checkMobile": if (!box.open && bar.hidden) send("mobile"); break;
    case "library":
      wxLibrary();
      break;
    case "articles":
      wxList(o.list);
      break;
    case "savedArticle":
      if (!box.open || !$("#wxStatus")) {
        tip("文章已收藏，可从微信公众号打开");
        break;
      }
      box.close();
      loadThread(o.data);
      tip("已打开收藏 · " + o.data.project);
      break;
    case "articleError":
      if (box.open && $("#wxStatus")) {
        $("#wxStatus").textContent = o.text;
        $("#wxAdd").disabled = false;
      } else tip(o.text);
      break;
    case "init":
      init(o.db);
      break;
    case "list":
      chooser(o.list);
      break;
    case "readError":
      endRefresh();
      tip(o.text);
      break;
    case "thread":
      loadThread(
        o.data,
        items.find((h) => h.uid === o.jump),
        o.quote,
        o.color,
        o.refresh,
      );
      break;
    case "demo":
      demo();
      break;
    case "tip":
      tip(o.text);
      break;
    case "choose":
      choose();
      break;
  }
};
let keys = [
  "默认颜色",
  "添加批注",
  "显示或收起笔记",
  "上一条",
  "下一条",
  "搜索全部",
  "导出当前对话",
];
function setKeys() {
  modal("阅读窗快捷键");
  form.append(
    el("p", "仅在本窗口有效。组合键为 ⌘ ⇧ 加一个字母，留空表示停用。"),
  );
  let fields = keys.map((k, i) => {
    let f = el("input");
    f.maxLength = 1;
    f.value = cfg.keys?.[i] || "";
    form.append(el("small", k), f);
    return f;
  });
  form.append(
    button("保存", () => {
      let ks = fields.map((f) => f.value.toUpperCase()),
        a = ks.filter(Boolean);
      if (
        a.some((x) => !/^[A-Z]$/.test(x) || "CVZXAFQWH".includes(x)) ||
        new Set(a).size !== a.length
      ) {
        $("#heading").textContent = "保留键或重复，请换一个字母";
        return;
      }
      cfg.keys = ks;
      save();
      box.close();
    }),
  );
}
let lastGo = "";
document.addEventListener("keydown", (e) => {
  if (
    box.open ||
    !cfg.keys ||
    !e.metaKey ||
    !e.shiftKey ||
    e.altKey ||
    e.ctrlKey ||
    e.repeat ||
    e.target.matches("input,textarea")
  )
    return;
  let i = cfg.keys.indexOf(e.key.toUpperCase());
  if (i < 0) return;
  e.preventDefault();
  if (i === 0 || i === 1) {
    if (bar.hidden) return tip("请先选择文字");
    return i ? edit(active) : change(active, { color: cfg.color });
  }
  if (i === 2) return $("#panel").click();
  if (i === 5) {
    if ($("aside").hidden) $("#panel").click();
    view = 1;
    render();
    return $("#search").focus();
  }
  if (i === 6) return exportMD(items.filter((h) => h.id === cur.id));
  let a = items.filter((h) => ranges.has(h.uid)).sort(byPos);
  if (!a.length) return;
  let j = a.findIndex((h) => h.uid === lastGo);
  if (j < 0) j = i === 3 ? 0 : -1;
  let h = a[(j + (i === 3 ? -1 : 1) + a.length) % a.length];
  lastGo = h.uid;
  go(h);
});
send("ready");
