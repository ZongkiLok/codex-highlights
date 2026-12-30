let folder = root.appendingPathComponent("fixture")
let active = folder.appendingPathComponent("sessions")
let archive = folder.appendingPathComponent("archived_sessions")
try mkdir(active)
try mkdir(archive)
let id = UUID().uuidString
let base = active.appendingPathComponent("rollout-01-"+id+".jsonl")
let segment = archive.appendingPathComponent("rollout-02-"+id+"_"+UUID().uuidString+".jsonl")
func row(_ obj:Obj) throws -> String { String(decoding:try data(obj),as:UTF8.self)+"\n" }
let header = try row(["type":"session_meta","payload":["id":id]])
func message(_ n:Int) throws -> String {
  try row(["type":"response_item","timestamp":String(n),"payload":["type":"message","role":"user","id":String(n),"content":[["type":"input_text","text":"测试"]]]])
}
try (header+message(2)).write(to:base,atomically:true,encoding:.utf8)
try (header+message(1)+message(2)).write(to:segment,atomically:true,encoding:.utf8)
let doc = try readSegments(id,"test",under:folder)
assert((doc["messages"] as! [Obj]).map{$0["id"] as! String} == ["1","2"])
try row(["type":"session_meta","payload":["id":UUID().uuidString]]).write(to:segment,atomically:true,encoding:.utf8)
do { _=try readSegments(id,"test",under:folder);fatalError("wrong ID accepted") } catch is Failure {}
print("segment ordering, deduplication, identity check OK")
