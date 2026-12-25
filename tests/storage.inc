if test && args.contains("--check") {
 try mkdir(root)
 let sample=try String(contentsOf:URL(fileURLWithPath:args.last!),encoding:.utf8)
 let files=[["id":"demo","project":"练习","title":"中文","body":sample]]
 let url=try export(files,false)
 let again=try export(files,false)
 assert(url==again)
 let article=[["id":"wx-"+String(repeating:"a",count:64),"project":"测试号","title":"微信测试","body":"# 测试文章\n\n[微信原文](https://mp.weixin.qq.com/s/example)"]]
 let wxdir=try export(article,true)
 let wxfile=wxdir.appendingPathComponent("测试号/"+article[0]["id"]!+".md")
 let wxtext=try String(contentsOf:wxfile,encoding:.utf8)
 assert(wxtext.contains("微信原文"))
 print("article export OK")
 let dir=try export(files,true)
 let out=dir.appendingPathComponent("练习/demo.md")
 var old=try String(contentsOf:out,encoding:.utf8)
 old+="手写行";try old.write(to:out,atomically:true,encoding:.utf8)
 var f=files;f[0]["body"]=sample+"\n更新"
 _=try export(f,true);_=try export(f,true)
 let after=try String(contentsOf:out,encoding:.utf8)
 assert(after.hasSuffix("手写行") && after.components(separatedBy:"更新").count==2)
 try ("个人改动"+after).write(to:out,atomically:true,encoding:.utf8)
 do{_=try export(files,true);fatalError("overwrote edits")}catch{print("edit protected")}
 let base:Obj=["version":1,"cfg":["size":16],"items":[Obj]()]
 try store(base);try backup()
 let saved=try fm.contentsOfDirectory(at:backups,includingPropertiesForKeys:nil).first!
 try store(["version":1,"cfg":["size":20],"items":[Obj]()])
 try store(validated(object(Data(contentsOf:saved))))
 let restored=try Data(contentsOf:db),expected=try data(base)
 assert(restored==expected)
 do{try store(["version":2,"items":[Obj]()]);fatalError("version")}catch{print("version rejected")}
 print("backup restore passed")
 print("manual, repeat, vault, suffix OK")
 exit(0)
}
