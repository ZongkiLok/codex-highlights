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
let syncDir=baseDir.appendingPathComponent("MobileSync")
let configURL=syncDir.appendingPathComponent("paths.json")
func driveSettings() -> [String:String] {
  guard !test, let bytes=try? Data(contentsOf:configURL),
    let env=try? object(bytes) as? [String:String] else {return [:]}
  return env.filter { ["READER_OUT","READER_VAULT"].contains($0.key) }
}
func pythonPath() -> URL {
  let venv=baseDir.appendingPathComponent("reader-env/bin/python3")
  return exists(venv) ? venv : URL(fileURLWithPath:"/usr/bin/python3")
}
func vaultLocation() throws -> URL {
  if test { return root.appendingPathComponent("vault") }
  if let path=driveSettings()["READER_VAULT"] {
    let url=URL(fileURLWithPath:path)
    guard exists(url) else {throw Failure("文章目录未挂载")}
    return url
  }
  let local=baseDir.appendingPathComponent("Articles")
  try mkdir(local)
  return local
}
func articleID(_ id: String) -> Bool {
  id.range(of: "^wx-[a-f0-9]{64}$", options: .regularExpression) != nil && id.utf8.count == 67
}
func articleData(_ action: String, _ value: String = "") throws -> Obj {
  guard let script = Bundle.main.url(forResource: "articles", withExtension: "py") else {
    throw Failure("文章组件缺失")
  }
  let p = Process()
  let pipe = Pipe()
  p.executableURL = pythonPath()
  var env=ProcessInfo.processInfo.environment
  env["READER_VAULT"]=try vaultLocation().path
  p.environment=env
  p.arguments = ["-B", script.path, action, value]
  p.standardOutput = pipe
  p.standardError = FileHandle.nullDevice
  try p.run()
  let bytes = pipe.fileHandleForReading.readDataToEndOfFile()
  p.waitUntilExit()
  guard p.terminationStatus == 0 else {
    throw Failure("文章组件启动失败，请检查 Python、beautifulsoup4、markdownify 和 Pillow")
  }
  let d = try object(bytes)
  if let error = d["error"] as? String { throw Failure(error) }
  return d
}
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
    guard let id = x["id"] as? String, id == "demo" || valid(id) || articleID(id),
      let uid = x["uid"] as? String,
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
  let s = (try? String(contentsOf: codex.appendingPathComponent("session_index.jsonl"), encoding: .utf8)) ?? ""
  var seen = Set<String>()
  var list = [[String: String]]()
  for l in s.split(separator: "\n").reversed() {
    if let o = try? object(Data(l.utf8)), let id = o["id"] as? String, valid(id),
      seen.insert(id).inserted, let title = o["thread_name"] as? String
    {
      list.append(["id": id, "title": title])
    }
  }
  if profile=="默认", let bytes=try? Data(contentsOf:syncDir.appendingPathComponent("imports/list.json")),
     let added=try? JSONSerialization.jsonObject(with:bytes) as? [[String:String]] {
    list=added.filter { valid($0["id"] ?? "") && !seen.contains($0["id"] ?? "") } + list
  }
  return list
}
// Read compressed segments in memory. Never rewrite the Codex logs.
func segmentData(_ file: URL) throws -> Data {
  if file.pathExtension != "zst" {return try Data(contentsOf:file,options:.mappedIfSafe)}
  let task=Process(), pipe=Pipe()
  task.executableURL=pythonPath()
  task.arguments=["-B","-c","import sys, shutil, zstandard; shutil.copyfileobj(zstandard.open(sys.argv[1], 'rb'), sys.stdout.buffer)",file.path]
  task.standardOutput=pipe
  task.standardError=FileHandle.nullDevice
  try task.run()
  let content=pipe.fileHandleForReading.readDataToEndOfFile()
  task.waitUntilExit()
  guard task.terminationStatus==0 else {throw Failure("无法读取压缩会话，请检查 zstandard 依赖和文件完整性")}
  return content
}

func segments(_ id:String, under directory:URL) -> [URL] {
  guard valid(id) else {return []}
  var paths=[URL]()
  for folder in ["sessions","archived_sessions"] {
    let base=directory.appendingPathComponent(folder)
    guard let files=fm.enumerator(at:base,includingPropertiesForKeys:nil) else {continue}
    for case let u as URL in files {
      let file=u.pathExtension=="zst" ? u.deletingPathExtension() : u
      guard file.pathExtension=="jsonl", file.lastPathComponent.hasPrefix("rollout-") else {continue}
      let stem=file.deletingPathExtension().lastPathComponent
      guard let key=stem.range(of:"-"+id,options:.backwards) else {continue}
      let tail=stem[key.upperBound...]
      guard tail.isEmpty || (tail.first=="_" && valid(String(tail.dropFirst()))),
        u.resolvingSymlinksInPath().path.hasPrefix(base.resolvingSymlinksInPath().path+"/"),
        (try? u.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])).map({$0.isRegularFile==true && $0.isSymbolicLink != true})==true
      else {continue}
      paths.append(u)
    }
  }
  return paths.sorted { $0.lastPathComponent < $1.lastPathComponent }
}

func thread(_ id: String) throws -> Obj {
  guard valid(id), let name = try indexList().first(where: { $0["id"] == id })?["title"] else {
    throw Failure("索引未找到此对话，划线仍保留")
  }
  if profile=="默认", let bytes=try? Data(contentsOf:syncDir.appendingPathComponent("imports/"+id+".json")),
     let doc=try? object(bytes),doc["id"] as? String==id,doc["project"] as? String=="手机文章" {return doc}
  return try readSegments(id,name,under:codex)
}

func readSegments(_ id:String,_ name:String,under directory:URL) throws -> Obj {
  let paths=segments(id,under:directory)
  guard !paths.isEmpty else {throw Failure("索引中有标题，但未找到本地正文或归档。划线已保留。")}
  var project = "未分组"
  var messages = [Obj]()
  var seen = Set<String>()
  var state = ""
  var times=[String]()
  var stateTime=""
  for file in paths {
    let content=try segmentData(file)
    let rows=content.split(separator:10)
    guard let first=rows.first, let meta=try? object(Data(first)), meta["type"] as? String=="session_meta",
          let header=meta["payload"] as? Obj, header["id"] as? String==id
    else {throw Failure("会话分段与索引不符，已停止读取")}
    for l in rows {
      guard
        l.prefix(220).range(of: Data("\"event_msg\"".utf8)) != nil
          || l.prefix(220).range(of: Data("\"response_item\"".utf8)) != nil
          || l.prefix(220).range(of: Data("\"session_meta\"".utf8)) != nil
      else { continue }
      guard let o = try? object(l), let a = o["payload"] as? Obj else { continue }
      if o["type"] as? String == "event_msg" {
        if let kind = a["type"] as? String,
          ["task_started", "turn_aborted", "task_complete"].contains(kind)
        {
          let t=o["timestamp"] as? String ?? ""
          if t >= stateTime {state = kind;stateTime=t}
        }
        continue
      }
      if o["type"] as? String == "session_meta" {
        guard a["id"] as? String == id else {throw Failure("会话分段标识不一致")}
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
      let visible=text.trimmingCharacters(in:.whitespacesAndNewlines)
      if visible.isEmpty
        || [
          "# AGENTS.md instructions", "<skill>", "<environment_context>", "<turn_aborted>",
          "<permissions instructions>", "<recommended_plugins", "<external_codex_apps_open",
          "<subagent_notification>", "<system-reminder>", "<collaboration_mode>",
          "<developer_instructions>", "<app-context>",
        ].contains(where: { visible.hasPrefix($0) })
      {
        continue
      }
      let mid =
        (a["id"] as? String) ?? ("local-" + hash((o["timestamp"] as? String ?? "") + r + text))
      if seen.insert(mid).inserted {
        times.append(o["timestamp"] as? String ?? "")
        messages.append(["role": r, "text": text, "id": mid])
      }
    }
  }
  messages=messages.indices.sorted { times[$0] < times[$1] }.map { messages[$0] }
  guard !messages.isEmpty else { throw Failure("未能核对消息来源，未显示") }
  return ["id": id, "title": name, "project": project, "state": state, "messages": messages]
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
  let vault = obs ? try vaultLocation() : root
  let vaultDir = vault.appendingPathComponent(
    profile == "默认" ? "Codex划线笔记" : "Codex划线笔记-" + profile)
  let base = obs ? vaultDir : root.appendingPathComponent("Exports")
  if obs && !test && !exists(vault.appendingPathComponent(".obsidian")) {
    throw Failure("请先从菜单栏选择 Obsidian 知识库")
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
    guard valid(id) || articleID(id) || id == "demo" else { throw Failure("无效对话编号") }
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
  var syncRunning = false, syncAgain = false
  var retry: Timer?
  var streamDelay: Timer?
  func sourceUpdated(){
    streamDelay?.invalidate()
    streamDelay=Timer.scheduledTimer(withTimeInterval:3,repeats:false){[weak self] _ in
      DispatchQueue.main.async {self?.scheduleSync()}
    }
  }
  var stream: FSEventStreamRef?
  func scheduleSync() {
    guard !test, profile=="默认", !UserDefaults.standard.bool(forKey:"mobilePaused"), exists(configURL) else {return}
    if retry?.isValid == true {return}
    retry=Timer.scheduledTimer(withTimeInterval:1.2,repeats:false){[weak self] _ in
      DispatchQueue.main.async {self?.syncMobile()}
    }
  }
  func watchSync(){
    if let old=stream {FSEventStreamStop(old); FSEventStreamInvalidate(old); FSEventStreamRelease(old);stream=nil}
    guard !test, let path=driveSettings()["READER_OUT"],let vault=try? vaultLocation() else {return}
    let paths=[codex.appendingPathComponent("sessions").path,codex.appendingPathComponent("archived_sessions").path,
      vault.appendingPathComponent("读书/微信公众号").path,URL(fileURLWithPath:path).deletingLastPathComponent().path]
    var context=FSEventStreamContext(version:0,info:Unmanaged.passUnretained(self).toOpaque(),retain:nil,release:nil,copyDescription:nil)
    stream=FSEventStreamCreate(nil,{ _,info,count,raw,_,_ in
      guard let info=info else {return}
      let app=Unmanaged<App>.fromOpaque(info).takeUnretainedValue()
      let events=unsafeBitCast(raw,to:NSArray.self) as? [String] ?? []
      if events.contains(where:{ p in
        let n=(p as NSString).lastPathComponent
        return (n.hasPrefix("rollout-") && (n.hasSuffix(".jsonl") || n.hasSuffix(".zst"))) ||
          (n.hasPrefix("CodexReader-") && (n.hasSuffix(".json") || n.hasSuffix(".zip"))) ||
          (p.contains("/读书/微信公众号/") && n.hasSuffix(".md"))
      }) { DispatchQueue.main.async {app.sourceUpdated()} }
    },&context,paths as CFArray,FSEventStreamEventId(kFSEventStreamEventIdSinceNow),1.5,
      FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes|kFSEventStreamCreateFlagFileEvents))
    if let stream=stream {FSEventStreamSetDispatchQueue(stream,.main);FSEventStreamStart(stream)}
  }
  @objc func chooseVault(){configure(false)}
  @objc func chooseDrive(){configure(true)}
  func configure(_ drive:Bool){
    let picker=NSOpenPanel()
    picker.canChooseDirectories=true;picker.canChooseFiles=false
    picker.message=drive ? "选择已登录 Google Drive 的「我的云端硬盘」根目录" : "选择含 .obsidian 的知识库"
    guard picker.runModal() == .OK, let url=picker.url else {return}
    do {
      var env=driveSettings()
      if drive {
        let out=url.appendingPathComponent("Codex 阅读中心").path
        if let old=env["READER_OUT"],old != out {throw Failure("已有绑定。请先备份并迁移现有阅读库，避免混用账号。")}
        let alert=NSAlert()
        alert.messageText="启用 Google Drive 同步？"
        alert.informativeText="将全部本地主对话、公众号文章、默认库划线与批注以可读文件保存至所选目录。请确认账号正确、目录未共享。手机请使用同一账号。"
        alert.addButton(withTitle:"同意并同步");alert.addButton(withTitle:"取消")
        guard alert.runModal() == .alertFirstButtonReturn else {return}
        env["READER_OUT"]=out
        env["READER_VAULT"]=try vaultLocation().path
      } else {
        guard exists(url.appendingPathComponent(".obsidian")) else {throw Failure("请选择知识库根目录")}
        if env["READER_OUT"] != nil {
          let alert=NSAlert();alert.messageText="此知识库的「读书/微信公众号」将加入现有云盘同步，是否继续？"
          alert.addButton(withTitle:"继续");alert.addButton(withTitle:"取消")
          guard alert.runModal() == .alertFirstButtonReturn else {return}
        }
        env["READER_VAULT"]=url.path
      }
      try mkdir(syncDir)
      if exists(configURL){try fm.copyItem(at:configURL,to:syncDir.appendingPathComponent(UUID().uuidString+".bak"))}
      try data(env).write(to:configURL,options:.atomic)
      if drive {UserDefaults.standard.set(false,forKey:"mobilePaused")}
      watchSync();syncMobile()
    } catch { let a=NSAlert(error:error);a.runModal() }
  }
  @objc func toggleSync() {
    let disabled = !UserDefaults.standard.bool(forKey:"mobilePaused")
    UserDefaults.standard.set(disabled,forKey:"mobilePaused")
    if !disabled { syncMobile() }
    tip(disabled ? "已暂停 Google Drive 同步" : "已开启 Google Drive 同步")
  }
  @objc func syncMobile() {
    let folder = baseDir.appendingPathComponent("MobileSync")
    let env=driveSettings()
    guard !test, profile=="默认", !UserDefaults.standard.bool(forKey:"mobilePaused"),
          env["READER_OUT"] != nil, let script=Bundle.main.url(forResource:"sync",withExtension:"py") else {return}
    if syncRunning {syncAgain=true;return}
    syncRunning = true
    let task = Process()
    task.executableURL = pythonPath()
    task.arguments = ["-B",script.path]
    task.environment = ProcessInfo.processInfo.environment.merging(env){_,new in new}
    let pipe = Pipe()
    task.standardOutput = pipe
    task.standardError = pipe
    task.terminationHandler = { p in
      let log = pipe.fileHandleForReading.readDataToEndOfFile()
      try? log.write(to:folder.appendingPathComponent("latest.log"),options:.atomic)
      DispatchQueue.main.async {
        self.syncRunning = false
        if self.syncAgain {self.syncAgain=false;self.scheduleSync()}
        if p.terminationStatus == 0 {
          self.item.button?.toolTip="已更新本机 Google Drive 文件，上传进度请查看云盘"
          if self.ready && self.safe {self.send(["kind":"checkMobile"])}
        } else {self.item.button?.toolTip = "同步未完成，请检查 Google Drive 访问权限"}
      }
    }
    do {try task.run()} catch {syncRunning=false}
  }
  func applicationDidBecomeActive(_ notification: Notification) {
    if ready && safe { send(["kind":"checkMobile"]) }
  }
  func mergeMobile() throws {
    guard profile == "默认", safe else {return}
    let folder = root.appendingPathComponent("MobileSync")
    let inbox = folder.appendingPathComponent("inbox.json")
    let receipt = folder.appendingPathComponent("ack.json")
    guard exists(inbox), let updates = try JSONSerialization.jsonObject(with:Data(contentsOf:inbox)) as? [Obj], !updates.isEmpty else {return}
    var ack: Obj = exists(receipt) ? try object(Data(contentsOf:receipt)) : [:]
    var value = try validated(object(Data(contentsOf:db)))
    var rows = value["items"] as! [Obj]
    var changed = false
    for x in updates {
      guard let uid=x["uid"] as? String, valid(uid), let t=x["updated"] as? String, t > (ack[uid] as? String ?? "") else {continue}
      ack[uid] = t
      if let i = rows.firstIndex(where: { $0["uid"] as? String == uid }) {
        guard rows[i]["id"] as? String == x["id"] as? String, (rows[i]["updated"] as? String ?? "") < t else {continue}
        rows.remove(at:i)
      }
      if x["deleted"] as? Bool != true {rows.append(x)}
      changed = true
    }
    if changed {
      value["items"] = rows
      _ = try validated(value)
      try backup()
      try store(value)
      send(["kind":"init","db":value])
      tip("已同步手机笔记")
    }
    try data(ack).write(to:receipt,options:.atomic)
    if changed {scheduleSync()}
  }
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
      ("打开阅读窗", #selector(show)), ("微信公众号", #selector(wechat)),
      ("读取当前 Codex 对话", #selector(follow)),
      ("连接 Google Drive…", #selector(chooseDrive)), ("选择 Obsidian 知识库…", #selector(chooseVault)),
      ("立即同步云盘", #selector(syncMobile)), ("暂停 / 恢复云盘同步", #selector(toggleSync)),
      ("暂停 / 恢复联动", #selector(pause)), ("辅助功能权限", #selector(authorize)), ("退出", #selector(quit)),
    ] {
      let x = menu.addItem(withTitle: title, action: a, keyEquivalent: "")
      x.target = self
    }
    let top = NSMenu()
    let app = NSMenu()
    let edit = NSMenu()
    top.addItem(withTitle: "Codex 阅读中心", action: nil, keyEquivalent: "").submenu = app
    app.addItem(withTitle: "退出 Codex 阅读中心", action: #selector(quit), keyEquivalent: "q")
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
      watchSync();syncMobile()
      Timer.scheduledTimer(timeInterval:300,target:self,selector:#selector(syncMobile),userInfo:nil,repeats:true)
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
  @objc func wechat() {
    show()
    send(["kind": "library"])
  }
  var fetching = false
  func articles(_ link: String? = nil) {
    let adding = link != nil
    if adding && fetching {
      tip("正在收藏，请稍候")
      return
    }
    if adding { fetching = true }
    let currentProfile = profile
    serial += 1
    let token = serial
    DispatchQueue.global(qos: .userInitiated).async {
      let result = Result { try articleData(adding ? "add" : "list", link ?? "") }
      DispatchQueue.main.async {
        if adding { self.fetching = false; self.scheduleSync() }
        guard currentProfile == profile else { return }
        guard self.serial == token else {
          if adding { self.tip("收藏流程结束，请刷新微信文章列表") }
          return
        }
        switch result {
        case .success(let data):
          if adding {
            self.send(["kind": "savedArticle", "data": data])
          } else {
            self.send(["kind": "articles", "list": data["list"] ?? []])
          }
        case .failure(let error):
          self.send(["kind": "articleError", "text": error.localizedDescription])
        }
      }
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
      window.title = "Codex 阅读中心 · 划线与阅读笔记"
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
  func openThread(
    _ id: String, jump: String = "", quote: String = "", color: Int = 0, refresh: Bool = false
  ) {
    serial += 1
    let token = serial
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        let d = articleID(id) ? try articleData("read", id) : try thread(id)
        DispatchQueue.main.async {
          if token == self.serial {
            self.last = id
            self.send([
              "kind": "thread", "data": d, "refresh": refresh, "jump": jump, "quote": quote,
              "color": color,
            ])
          }
        }
      } catch {
        DispatchQueue.main.async {
          if token == self.serial {
            self.send(["kind": "readError", "text": error.localizedDescription])
          }
        }
      }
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
          "Codex 阅读中心 · " + profile + (AXIsProcessTrusted() ? " · 辅助功能已允许" : " · 独立阅读")
        if !exists(db) && !test { try store(["version": 1, "items": [Obj](), "cfg": Obj()]) }
        let v: Obj =
          exists(db)
          ? try validated(object(Data(contentsOf: db)))
          : ["version": 1, "cfg": Obj(), "items": [Obj]()]
        safe = true
        send(["kind": "init", "db": v])
        try mergeMobile()
        if test, let target=ProcessInfo.processInfo.environment["CH_VERIFY_THREAD"],valid(target) {
          send(["kind":"list","list":try indexList()])
          let title=try indexList().first(where:{$0["id"]==target})?["title"] ?? ""
          web.callAsyncJavaScript("""
            let q=document.querySelector('#list')?.previousElementSibling;
              if(!q)return;
              q.value=title;q.oninput();
              const candidates=[...document.querySelectorAll('#list button')];
              const hit=candidates.filter(b=>b.textContent.endsWith(suffix));
              if(hit.length===1)hit[0].click()
          """,arguments:["title":title,"suffix":String(target.suffix(6))],in:nil,in:.page,completionHandler:nil)
          verifyReader(target,0)
        } else if test {
          if args.contains("--article-check") {
            let list = try articleData("list")["list"] as? [Obj]
            guard let id = (ProcessInfo.processInfo.environment["CH_ARTICLE"] ?? (list?.first?["id"] as? String)) else { throw Failure("无文章") }
            let d = try articleData("read", id)
            send(["kind": "thread", "data": d])
          } else {
            send(["kind": "demo"])
          }
          selfTest()
        } else if let n=args.firstIndex(of:"--thread"), n+1<args.count, valid(args[n+1]),last.isEmpty {
          openThread(args[n+1])
        } else if queue.isEmpty && last.isEmpty && !paused, let name = current()?.1,
          let cid = unique(name)
        {
          openThread(cid)
        }
        for msg in queue { send(msg) }
        queue = []
      case "mobile": try mergeMobile()
      case "articles": articles()
      case "collect":
        guard let link = o["url"] as? String, link.count < 4096 else { throw Failure("链接过长") }
        articles(link)
      case "wxSource":
        if let link = o["url"] as? String, let u = URL(string: link), u.scheme == "https",
          u.host == "mp.weixin.qq.com", u.user == nil, u.password == nil
        {
          NSWorkspace.shared.open(u)
        }
      case "list": send(["kind": "list", "list": try indexList()])
      case "follow":
        if paused { tip("联动已暂停，请在菜单栏恢复") } else { follow() }
      case "refresh": try mergeMobile(); openThread(id, refresh: true)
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
        let next=try validated(v)
        let old=(try? object(Data(contentsOf:db))["items"] as? [Obj]) ?? []
        let keep=Set((next["items"] as! [Obj]).compactMap{$0["uid"] as? String})
        let removed=old.compactMap{$0["uid"] as? String}.filter{!keep.contains($0)}
        if !removed.isEmpty && profile=="默认" && !test {
          try mkdir(syncDir)
          let receipt=syncDir.appendingPathComponent("ack.json")
          var ack:Obj=exists(receipt) ? try object(Data(contentsOf:receipt)) : [:]
          let iso=ISO8601DateFormatter()
          iso.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
          for key in removed {ack[key]=iso.string(from:Date())}
          try data(ack).write(to:receipt,options:.atomic)
        }
        try store(next)
        if !removed.isEmpty || !((old as NSArray).isEqual(to:next["items"] as! [Obj])) {scheduleSync()}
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
            scheduleSync()
            safe = true
            send(["kind": "init", "db": v])
          }
        }
      case "export":
        if let files = o["files"] as? [[String: String]] {
          let url = try export(files, o["vault"] as? Bool ?? false)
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
  func verifyReader(_ target:String,_ phase:Int,attempt:Int=0) {
    DispatchQueue.main.asyncAfter(deadline:.now()+0.5) {
      self.web.callAsyncJavaScript("""
      if(cur.id!==target || document.querySelector('#refresh').disabled)return null;
      const marks=items.filter(x=>x.id===target);
      const metrics=[messages.size,page.querySelectorAll('article').length,marks.length,
        marks.filter(x=>ranges.has(x.uid)).length,marks.filter(x=>ranges.get(x.uid)?.toString()===x.raw).length];
      if(!phase)document.querySelector('#refresh').click();
      return metrics;
      """,arguments:["target":target,"phase":phase],in:nil,in:.page) { result in
        if case .success(let values as [Int])=result {
          try? data(["counts":values]).write(to:root.appendingPathComponent("check-"+String(phase)+".json"))
          if phase==0 {self.verifyReader(target,1)} else {NSApp.terminate(nil)}
        } else if attempt<22 {self.verifyReader(target,phase,attempt:attempt+1)}
        else {NSApp.terminate(nil)}
      }
    }
  }
  func selfTest() {
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
      let script =
        args.contains("--article-check")
        ? """
        (()=>{if(!items.length){
        let n=[...document.querySelectorAll('.msg p')].find(p=>p.textContent.length>28)
        getSelection().selectAllChildren(n)
        n.dispatchEvent(new MouseEvent('mouseup',{bubbles:true,clientX:300}))
        bar.children[1].click()
        change(items[0],{note:"本机隔离测试",star:true})
        }
        go(items[0])
        return JSON.stringify([items.length,ranges.size,items[0].star,items[0].color,items[0].note==="本机隔离测试",document.images.length,[...document.images].every(i=>i.naturalWidth>0),document.querySelectorAll(".foot").length,markdown(items,cur.title).includes("微信原文")])})()
        """
        : exists(db)
          ? "JSON.stringify([items.length,ranges.size,items[0].note,items[0].star])"
          : """
          (()=>{const node=document.querySelector('.msg strong');getSelection().selectAllChildren(node);node.dispatchEvent(new MouseEvent('mouseup',{bubbles:true,clientX:300}));bar.children[2].click();change(items[0],{note:'测试',star:true});go(items[0]);return JSON.stringify([items.length,ranges.size,items[0].quote,CSS.highlights.get('c2').size])})()
          """
      self.web.evaluateJavaScript(script) { v, e in
        let log = "\(String(describing:v)) \(String(describing:e))"
        try? log.write(to: root.appendingPathComponent("result"), atomically: true, encoding: .utf8)
        if args.contains("--article-check") {
          NSApp.terminate(nil)
          return
        }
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
  if test {app.appearance=NSAppearance(named:args.contains("--dark") ? .darkAqua : .aqua)}
  let delegate = App()
  app.setActivationPolicy(.accessory)
  app.delegate = delegate
  app.run()
}
