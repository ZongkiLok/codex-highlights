import Cocoa
import CryptoKit
import WebKit

typealias Obj = [String: Any]
let fm = FileManager.default
let home = fm.homeDirectoryForCurrentUser
let args = CommandLine.arguments
let test = args.contains("--test")
let baseDir =
  test
  ? URL(fileURLWithPath: ProcessInfo.processInfo.environment["CH_TEST"]!)
  : home.appendingPathComponent("Library/Application Support/Codex Highlights")
var profile = "默认"
var root: URL {
  profile == "默认"
    ? baseDir : baseDir.appendingPathComponent("Libraries").appendingPathComponent(profile)
}
var db: URL { root.appendingPathComponent("notes-v1.json") }
var backups: URL { root.appendingPathComponent("Backups") }
var vault = root.appendingPathComponent("vault")
let codex = home.appendingPathComponent(".codex")
func mkdir(_ d: URL) throws {
  try fm.createDirectory(
    at: d, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
}
func exists(_ u: URL) -> Bool { fm.fileExists(atPath: u.path) }
func data(_ o: Any) throws -> Data {
  try JSONSerialization.data(withJSONObject: o, options: [.sortedKeys])
}
func object(_ d: Data) throws -> Obj {
  guard let o = try JSONSerialization.jsonObject(with: d) as? Obj else { throw Failure("格式无法识别") }
  return o
}
struct Failure: LocalizedError {
  let errorDescription: String?
  init(_ s: String) { errorDescription = s }
}
func valid(_ s: String) -> Bool { UUID(uuidString: s) != nil }
func hash(_ s: String) -> String {
  SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
}
func validated(_ o: Obj) throws -> Obj {
  guard o["version"] as? Int == 1, let items = o["items"] as? [Obj], let cfg = o["cfg"] as? Obj,
    cfg["names"] == nil || (cfg["names"] as? [String])?.count == 5
  else { throw Failure("格式或版本不兼容，未写入") }
  var seen = Set<String>()
  for x in items {
    guard let id = x["id"] as? String, id == "demo" || valid(id), let uid = x["uid"] as? String,
      valid(uid), seen.insert(uid).inserted, let color = x["color"] as? Int,
      (0...5).contains(color), x["start"] is Int, x["pos"] is Int,
      [
        "raw", "before", "after", "quote", "note", "tags", "mid", "title", "role", "project",
        "created",
      ].allSatisfy({ x[$0] is String })
    else { throw Failure("记录不完整，拒绝覆盖") }
  }
  return o
}
func backup() throws {
  try mkdir(backups)
  if exists(db) {
    try fm.copyItem(
      at: db,
      to: backups.appendingPathComponent(
        "notes-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(5)).json"))
  }
}
func store(_ value: Obj) throws {
  let v = try validated(value)
  let d = try data(v)
  try d.write(to: db, options: .atomic)
  guard try Data(contentsOf: db) == d else { throw Failure("保存回读不一致") }
}
func indexList() throws -> [[String: String]] {
  let s = try String(
    contentsOf: codex.appendingPathComponent("session_index.jsonl"), encoding: .utf8)
  var seen = Set<String>()
  var list = [[String: String]]()
  for l in s.split(separator: "\n").reversed() {
    if let o = try? object(Data(l.utf8)), let id = o["id"] as? String, valid(id),
      seen.insert(id).inserted, let title = o["thread_name"] as? String
    {
      list.append(["id": id, "title": title])
    }
  }
  return list
}
func thread(_ id: String) throws -> Obj {
  guard valid(id), let name = try indexList().first(where: { $0["id"] == id })?["title"] else {
    throw Failure("索引未找到此对话，划线仍保留")
  }
  let base = codex.appendingPathComponent("sessions")
  guard let files = fm.enumerator(at: base, includingPropertiesForKeys: nil) else {
    throw Failure("无法读取本地会话目录")
  }
  var path: URL?
  for case let u as URL in files where u.lastPathComponent.hasSuffix("-" + id + ".jsonl") {
    path = u
    break
  }
  guard let u = path, u.resolvingSymlinksInPath().path.hasPrefix(base.path + "/") else {
    throw Failure("本地会话暂不可用")
  }
  let content = try Data(contentsOf: u, options: .mappedIfSafe)
  var project = "未分组"
  var messages = [Obj]()
  var seen = Set<String>()
  var matched = false
  for l in content.split(separator: 10) {
    guard
      l.prefix(220).range(of: Data("\"response_item\"".utf8)) != nil
        || l.prefix(220).range(of: Data("\"session_meta\"".utf8)) != nil
    else { continue }
    guard let o = try? object(l), let a = o["payload"] as? Obj else { continue }
    if o["type"] as? String == "session_meta" {
      matched = a["id"] as? String == id
      if let p = a["cwd"] as? String, !p.contains("/Documents/Codex/20") {
        project = URL(fileURLWithPath: p).lastPathComponent
      }
      continue
    }
    guard o["type"] as? String == "response_item", a["type"] as? String == "message",
      let r = a["role"] as? String, ["user", "assistant"].contains(r),
      let parts = a["content"] as? [Obj]
    else { continue }
    let text = parts.compactMap { $0["text"] as? String }.joined(separator: "\n")
    if text.isEmpty
      || [
        "# AGENTS.md instructions", "<skill>", "<environment_context>", "<turn_aborted>",
        "<permissions instructions>",
      ].contains(where: { text.hasPrefix($0) })
    {
      continue
    }
    let mid =
      (a["id"] as? String) ?? ("local-" + hash((o["timestamp"] as? String ?? "") + r + text))
    if seen.insert(mid).inserted { messages.append(["role": r, "text": text, "id": mid]) }
  }
  guard matched, !messages.isEmpty else { throw Failure("未能核对消息来源，未显示") }
  return ["id": id, "title": name, "project": project, "messages": messages]
}
func slug(_ s: String) -> String {
  let r = String(
    s.components(
      separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|[]#^").union(.controlCharacters)
    ).joined(separator: "-").prefix(54))
  return r.isEmpty || r.hasPrefix(".") ? "未分组" : r
}
func managed(_ url: URL, _ body: String) throws {
  guard !((try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? false) else {
    throw Failure("跳过符号链接")
  }
  let marker = "<!-- CH-v1 "
  let end = "<!-- /CH-v1 -->"
  let block = body + "\n" + marker + hash(body) + " -->\n" + end
  var suffix = "\n\n"
  if exists(url) {
    let old = try String(contentsOf: url, encoding: .utf8)
    guard let b = old.range(of: "\n" + marker, options: .backwards),
      let e = old.range(of: end, options: .backwards), b.upperBound < e.lowerBound,
      String(old[b.upperBound..<e.lowerBound]) == hash(String(old[..<b.lowerBound])) + " -->\n"
    else { throw Failure("检测到手动改动，已保留旧文件：" + url.lastPathComponent) }
    suffix = String(old[e.upperBound...])
    if block + suffix == old { return }
  }
  let next = block + suffix
  try next.write(to: url, atomically: true, encoding: .utf8)
  guard try String(contentsOf: url, encoding: .utf8) == next else { throw Failure("导出回读失败") }
}
func export(_ files: [[String: String]], _ obs: Bool) throws -> URL {
  let vaultDir = vault.appendingPathComponent(
    profile == "默认" ? "Codex划线笔记" : "Codex划线笔记-" + profile)
  let base = obs ? vaultDir : root.appendingPathComponent("Exports")
  if obs && !test && !exists(vault.appendingPathComponent(".obsidian")) {
    throw Failure("请选择包含 .obsidian 的知识库根目录")
  }
  try mkdir(base)
  guard
    base.resolvingSymlinksInPath().deletingLastPathComponent().standardizedFileURL.path
      == (obs ? vault : root).resolvingSymlinksInPath().standardizedFileURL.path
  else { throw Failure("导出目录指向其他位置") }
  var links = [String]()
  for f in files {
    guard let body = f["body"], let id = f["id"], let title = f["title"] else {
      throw Failure("导出信息不完整")
    }
    if !obs {
      let url = base.appendingPathComponent(slug(title) + "-" + hash(body).prefix(14) + ".md")
      if !exists(url) { try Data(body.utf8).write(to: url, options: .withoutOverwriting) }
      guard try String(contentsOf: url, encoding: .utf8) == body else {
        throw Failure("同名文件已被修改，保留原文件")
      }
      return url
    }
    guard valid(id) || id == "demo" else { throw Failure("无效对话编号") }
    let project = slug(f["project"] ?? "未分组")
    let dir = base.appendingPathComponent(project)
    try mkdir(dir)
    guard dir.resolvingSymlinksInPath().path.hasPrefix(base.resolvingSymlinksInPath().path + "/")
    else { throw Failure("项目路径异常") }
    try managed(dir.appendingPathComponent(id + ".md"), body)
    links.append(
      "- [\(slug(title))](\(project.addingPercentEncoding(withAllowedCharacters:.urlPathAllowed) ?? project)/\(id).md)"
    )
  }
  if obs {
    try managed(
      base.appendingPathComponent("00-全部划线索引.md"),
      "# 全部划线\n\n" + links.sorted().joined(separator: "\n"))
  }
  return base
}
func ax(_ e: AXUIElement, _ k: String) -> AnyObject? {
  var v: CFTypeRef?
  AXUIElementCopyAttributeValue(e, k as CFString, &v)
  return v
}
func webArea(_ e: AXUIElement, _ depth: Int = 0) -> AXUIElement? {
  if depth > 15 { return nil }
  if ax(e, "AXRole") as? String == "AXWebArea" { return e }
  for c in ax(e, "AXChildren") as? [AXUIElement] ?? [] {
    if let w = webArea(c, depth + 1) { return w }
  }
  return nil
}
func selected(_ w: AXUIElement) -> String? {
  if let s = ax(w, "AXSelectedText") as? String, !s.isEmpty { return s }
  if let marker = ax(w, "AXSelectedTextMarkerRange") {
    var value: CFTypeRef?
    if AXUIElementCopyParameterizedAttributeValue(
      w, "AXStringForTextMarkerRange" as CFString, marker, &value) == .success
    {
      return value as? String
    }
  }
  return nil
}
func host() -> NSRunningApplication? {
  NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.codex").first
}
func current() -> (AXUIElement, String)? {
  guard AXIsProcessTrusted(), let app = host(),
    let v = ax(AXUIElementCreateApplication(app.processIdentifier), "AXFocusedWindow")
  else { return nil }
  let w = v as! AXUIElement
  guard let name = ax(w, "AXTitle") as? String else { return nil }
  return (w, name)
}
func unique(_ title: String) -> String? {
  guard let a = try? indexList().filter({ $0["title"] == title }), a.count == 1 else { return nil }
  return a[0]["id"]
}
@MainActor
final class App: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
  var window: NSWindow!, web: WKWebView!, item: NSStatusItem!, monitor: Any?, panel: NSPanel?
  var pending: (String, String)?, paused = false, safe = false, ready = false, last = "", serial = 0
  func applicationDidFinishLaunching(_ notification: Notification) {
    if !test
      && NSRunningApplication.runningApplications(withBundleIdentifier: "local.codex.highlights")
        .count > 1
    {
      NSApp.terminate(nil)
      return
    }
    if !test {
      profile = UserDefaults.standard.string(forKey: "library") ?? "默认"
      paused = UserDefaults.standard.bool(forKey: "paused")
    }
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    item.button?.image = NSImage(
      systemSymbolName: "highlighter", accessibilityDescription: "Codex 划线")
    let menu = NSMenu()
    item.menu = menu
    for (title, a) in [
      ("打开阅读窗", #selector(show)), ("读取当前 Codex 对话", #selector(follow)),
      ("暂停 / 恢复联动", #selector(pause)), ("辅助功能权限", #selector(authorize)), ("退出", #selector(quit)),
    ] {
      let x = menu.addItem(withTitle: title, action: a, keyEquivalent: "")
      x.target = self
    }
    let top = NSMenu()
    let app = NSMenu()
    let edit = NSMenu()
    top.addItem(withTitle: "Codex Highlights", action: nil, keyEquivalent: "").submenu = app
    app.addItem(withTitle: "退出 Codex Highlights", action: #selector(quit), keyEquivalent: "q")
      .target = self
    app.addItem(
      withTitle: "关闭阅读窗", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    top.addItem(withTitle: "编辑", action: nil, keyEquivalent: "").submenu = edit
    for (s, k, a) in [
      ("复制", "c", "copy:"), ("粘贴", "v", "paste:"), ("剪切", "x", "cut:"), ("全选", "a", "selectAll:"),
      ("撤销", "z", "undo:"),
    ] { edit.addItem(withTitle: s, action: NSSelectorFromString(a), keyEquivalent: k) }
    NSApp.mainMenu = top
    if !test {
      if paused {
        item.button?.image = NSImage(
          systemSymbolName: "pause.circle", accessibilityDescription: "已暂停")
      }
      let nc = NSWorkspace.shared.notificationCenter
      for n in [
        NSWorkspace.didActivateApplicationNotification,
        NSWorkspace.didTerminateApplicationNotification,
        NSWorkspace.didLaunchApplicationNotification,
      ] { nc.addObserver(self, selector: #selector(activity), name: n, object: nil) }
      activity()
    }
    if !args.contains("--quiet") { show() }
  }
  @objc func activity() {
    if let m = monitor {
      NSEvent.removeMonitor(m)
      monitor = nil
    }
    panel?.orderOut(nil)
    pending = nil
    guard !paused, host()?.isActive == true, AXIsProcessTrusted() else { return }
    monitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp) { [weak self] _ in
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { self?.selection() }
    }
  }
  func selection() {
    guard host()?.isActive == true, !paused, let (win, title) = current(), let w = webArea(win),
      let text = selected(w), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      let id = unique(title)
    else {
      panel?.orderOut(nil)
      return
    }
    if let h = host(),
      let f = ax(AXUIElementCreateApplication(h.processIdentifier), "AXFocusedUIElement"),
      let role = ax(f as! AXUIElement, "AXRole") as? String,
      ["AXTextArea", "AXTextField"].contains(role)
    {
      return
    }
    pending = (id, text)
    let p = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 196, height: 40),
      styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
    p.level = .floating
    p.isOpaque = false
    p.backgroundColor = .clear
    p.hasShadow = true
    let v = NSVisualEffectView(frame: p.contentView!.bounds)
    v.wantsLayer = true
    v.layer?.cornerRadius = 11
    v.layer?.masksToBounds = true
    p.contentView = v
    for (i, c) in [NSColor.systemYellow, .systemGreen, .systemBlue, .systemPink, .systemPurple]
      .enumerated()
    {
      let b = NSButton(title: "●", target: self, action: #selector(highlight(_:)))
      b.frame = NSRect(x: 6 + i * 31, y: 4, width: 30, height: 32)
      b.tag = i
      b.font = .systemFont(ofSize: 21)
      b.isBordered = false
      b.contentTintColor = c
      v.addSubview(b)
    }
    let close = NSButton(title: "×", target: self, action: #selector(dismiss))
    close.frame = NSRect(x: 162, y: 4, width: 28, height: 30)
    close.isBordered = false
    v.addSubview(close)
    let m = NSEvent.mouseLocation
    let s =
      NSScreen.screens.first { $0.frame.contains(m) }?.visibleFrame ?? NSScreen.main!.visibleFrame
    p.setFrameOrigin(
      NSPoint(
        x: max(s.minX, min(s.maxX - 196, m.x - 98)), y: m.y + 60 > s.maxY ? m.y - 55 : m.y + 14))
    panel?.orderOut(nil)
    panel = p
    p.orderFrontRegardless()
  }
  @objc func dismiss() {
    panel?.orderOut(nil)
    pending = nil
  }
  @objc func highlight(_ b: NSButton) {
    guard let (id, q) = pending else { return }
    dismiss()
    show()
    openThread(id, quote: q, color: b.tag)
  }
  @objc func authorize() {
    if !AXIsProcessTrusted() {
      _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
      NSWorkspace.shared.open(
        URL(
          string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    } else {
      activity()
      tip("辅助功能已授权")
    }
  }
  @objc func follow() {
    let id = current().flatMap { unique($0.1) }
    show()
    if let id = id { openThread(id) } else { send(["kind": "choose"]) }
  }
  @objc func quit() { NSApp.terminate(nil) }
  @objc func pause() {
    paused.toggle()
    UserDefaults.standard.set(paused, forKey: "paused")
    activity()
    item.button?.image = NSImage(
      systemSymbolName: paused ? "pause.circle" : "highlighter",
      accessibilityDescription: "Codex 划线")
  }
  var queue = [Obj]()
  @objc func show() {
    if window == nil {
      let config = WKWebViewConfiguration()
      config.websiteDataStore = .nonPersistent()
      config.userContentController.add(self, name: "bridge")
      web = WKWebView(frame: .zero, configuration: config)
      web.navigationDelegate = self
      window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1150, height: 760),
        styleMask: [.titled, .resizable, .closable, .miniaturizable], backing: .buffered,
        defer: false)
      window.title = "Codex Highlights · 划线与阅读笔记"
      window.isReleasedWhenClosed = false
      window.contentView = web
      window.minSize = NSSize(width: 740, height: 420)
      window.center()
      window.setFrameAutosaveName(test ? "Test" : "Reader")
      let ui = Bundle.main.resourceURL!.appendingPathComponent("UI")
      web.loadFileURL(ui.appendingPathComponent("index.html"), allowingReadAccessTo: ui)
    }
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }
  func webView(
    _ w: WKWebView, decidePolicyFor action: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    decisionHandler(
      action.request.url?.isFileURL == true && action.request.url?.lastPathComponent == "index.html"
        ? .allow : .cancel)
  }
  func send(_ msg: Obj) {
    guard ready else {
      queue.append(msg)
      return
    }
    web.callAsyncJavaScript("window.receive(o)", arguments: ["o": msg], in: nil, in: .page) {
      result in
      if case .failure(let error) = result { NSLog("Reader: %@", error.localizedDescription) }
    }
  }
  func tip(_ s: String) { send(["kind": "tip", "text": s]) }
  func openThread(_ id: String, jump: String = "", quote: String = "", color: Int = 0) {
    serial += 1
    let token = serial
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        let d = try thread(id)
        DispatchQueue.main.async {
          if token == self.serial {
            self.last = id
            self.send(["kind": "thread", "data": d, "jump": jump, "quote": quote, "color": color])
          }
        }
      } catch { DispatchQueue.main.async { self.tip(error.localizedDescription) } }
    }
  }
  func userContentController(_ u: WKUserContentController, didReceive message: WKScriptMessage) {
    guard message.frameInfo.isMainFrame, let o = message.body as? Obj,
      let a = o["action"] as? String
    else { return }
    let id = o["id"] as? String ?? ""
    do {
      switch a {
      case "ready":
        ready = true
        try mkdir(root)
        try mkdir(root.appendingPathComponent("Exports"))
        try mkdir(backups)
        window.title =
          "Codex Highlights · " + profile + (AXIsProcessTrusted() ? " · 辅助功能已允许" : " · 独立阅读")
        if !exists(db) && !test { try store(["version": 1, "items": [Obj](), "cfg": Obj()]) }
        let v: Obj =
          exists(db)
          ? try validated(object(Data(contentsOf: db)))
          : ["version": 1, "cfg": Obj(), "items": [Obj]()]
        safe = true
        send(["kind": "init", "db": v])
        if test {
          send(["kind": "demo"])
          selfTest()
        } else if queue.isEmpty && last.isEmpty && !paused, let name = current()?.1,
          let cid = unique(name)
        {
          openThread(cid)
        }
        for msg in queue { send(msg) }
        queue = []
      case "list": send(["kind": "list", "list": try indexList()])
      case "open": openThread(id, jump: o["jump"] as? String ?? "")
      case "source": if valid(id) { NSWorkspace.shared.open(URL(string: "codex://threads/" + id)!) }
      case "copy":
        if let text = o["text"] as? String {
          NSPasteboard.general.clearContents()
          NSPasteboard.general.setString(text, forType: .string)
          tip("已复制")
        }
      case "save":
        guard safe, let v = o["db"] as? Obj else { throw Failure("数据未载入，停止写入") }
        try store(v)
      case "library":
        let p = NSAlert()
        p.messageText = "切换本地笔记库"
        p.informativeText = "当前为「" + profile + "」。输入名称以打开或创建。切换 Codex 账户时请手动切换。"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 26))
        field.stringValue = profile
        p.accessoryView = field
        p.addButton(withTitle: "切换")
        p.addButton(withTitle: "取消")
        if p.runModal() == .alertFirstButtonReturn {
          let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
          guard !name.isEmpty, name == slug(name), name.count <= 32 else {
            throw Failure("请输入不含路径符号的简短名称")
          }
          if name != profile {
            let old = profile
            profile = name
            do {
              try mkdir(root)
              if exists(db) { _ = try validated(object(Data(contentsOf: db))) }
            } catch {
              profile = old
              throw error
            }
            UserDefaults.standard.set(name, forKey: "library")
            serial += 1
            last = ""
            ready = false
            safe = false
            queue = []
            web.reload()
          }
        }
      case "folder": NSWorkspace.shared.open(root)
      case "backup":
        try backup()
        NSWorkspace.shared.open(backups)
      case "restore":
        let p = NSOpenPanel()
        p.directoryURL = backups
        p.allowedContentTypes = [.json]
        if p.runModal() == .OK, let f = p.url {
          let v = try validated(object(Data(contentsOf: f)))
          let alert = NSAlert()
          alert.messageText = "先备份现有笔记，再替换为所选版本？"
          alert.addButton(withTitle: "恢复")
          alert.addButton(withTitle: "取消")
          if alert.runModal() == .alertFirstButtonReturn {
            try backup()
            try store(v)
            safe = true
            send(["kind": "init", "db": v])
          }
        }
      case "export":
        if let files = o["files"] as? [[String: String]] {
          let toVault = o["vault"] as? Bool ?? false
          if toVault && !test {
            let picker = NSOpenPanel()
            picker.canChooseDirectories = true
            picker.canChooseFiles = false
            picker.prompt = "导出到此知识库"
            picker.message = "选择包含 .obsidian 的知识库根目录。将写入当前笔记库的全部划线。"
            guard picker.runModal() == .OK, let folder = picker.url else { return }
            vault = folder
          }
          let url = try export(files, toVault)
          NSWorkspace.shared.activateFileViewerSelecting([url])
          tip("已导出并回读")
        }
      case "ax": authorize()
      default: break
      }
    } catch {
      let alert = NSAlert(error: error)
      alert.runModal()
    }
  }
  func selfTest() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
      let script =
        exists(db)
        ? "JSON.stringify([items.length,ranges.size,items[0].note,items[0].star])"
        : """
        (()=>{const node=document.querySelector('.msg strong');getSelection().selectAllChildren(node);node.dispatchEvent(new MouseEvent('mouseup',{bubbles:true,clientX:300}));bar.children[2].click();change(items[0],{note:'测试',star:true});go(items[0]);return JSON.stringify([items.length,ranges.size,items[0].quote,CSS.highlights.get('c2').size])})()
        """
      self.web.evaluateJavaScript(script) { v, e in
        let log = "\(String(describing:v)) \(String(describing:e))"
        try? log.write(to: root.appendingPathComponent("result"), atomically: true, encoding: .utf8)
        self.web.takeSnapshot(with: nil) { im, _ in
          if let d = im?.tiffRepresentation {
            try? NSBitmapImageRep(data: d)?.representation(using: .png, properties: [:])?.write(
              to: root.appendingPathComponent("native.png"))
          }
          NSApp.terminate(nil)
        }
      }
    }
  }
}
MainActor.assumeIsolated {
  let app = NSApplication.shared
  let delegate = App()
  app.setActivationPolicy(.accessory)
  app.delegate = delegate
  app.run()
}
