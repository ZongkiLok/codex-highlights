package org.readingcenter.mobile;
import android.accounts.Account;
import android.content.*;
import android.net.Uri;
import com.google.android.gms.auth.api.identity.*;
import com.google.android.gms.common.api.Scope;
import com.google.android.gms.tasks.Tasks;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.concurrent.TimeUnit;
import org.json.*;

final class Drive {
 static final String SCOPE="https://www.googleapis.com/auth/drive.file";
 static AuthorizationRequest request(String email){
  return AuthorizationRequest.builder().setAccount(new Account(email,"com.google"))
   .setRequestedScopes(Collections.singletonList(new Scope(SCOPE))).build();
 }
 static Drive silent(Context c,String email)throws Exception{
  AuthorizationResult r=Tasks.await(Identity.getAuthorizationClient(c).authorize(request(email)),35,TimeUnit.SECONDS);
  if(r.hasResolution())throw new IOException("需要重新授权，请点设置中的重新登录");
  return new Drive(r);
 }
 private final String access;
 Drive(AuthorizationResult result)throws IOException{
  if(!result.getGrantedScopes().contains(SCOPE)||result.getAccessToken()==null)throw new IOException("尚未授权阅读中心文件");
  access=result.getAccessToken();
 }
 static final String HOST="https://www.googleapis.com";
 static final String FIELDS="id,name,version,size,ownedByMe,shared,appProperties,parents,mimeType";
 private InputStream call(String path,byte[] body,String type,boolean update)throws IOException{
  HttpURLConnection h=(HttpURLConnection)new URL(HOST+path).openConnection();
  h.setConnectTimeout(16000);h.setReadTimeout(70000);h.setInstanceFollowRedirects(false);
  h.setUseCaches(false);h.setRequestProperty("Authorization","Bearer "+access);
  if(body!=null){
   h.setDoOutput(true);h.setRequestMethod("POST");
   if(update)h.setRequestProperty("X-HTTP-Method-Override","PATCH");
   h.setRequestProperty("Content-Type",type);h.setFixedLengthStreamingMode(body.length);
   try(OutputStream out=h.getOutputStream()){out.write(body);}
  }
  int status=h.getResponseCode();
  if(status<200||status>299){h.disconnect();throw new IOException("Drive HTTP "+status);}
  return new FilterInputStream(h.getInputStream()){
   public void close()throws IOException{try{super.close();}finally{h.disconnect();}}
  };
 }
 JSONObject get(String path)throws Exception{return new JSONObject(Store.text(call("/drive/v3/"+path,null,null,false),32<<20));}
 String owner()throws Exception{
  String id=get("about?fields=user(permissionId)").getJSONObject("user").getString("permissionId");
  if(!id.matches("[a-zA-Z0-9_-]{1,120}"))throw new IOException("账号校验失败");return id;
 }
 private JSONObject create(String folder,String kind,String name,String data)throws Exception{
  String mime=kind.equals("book")?"application/zip":"application/json";
  JSONObject meta=new JSONObject().put("name",name).put("mimeType",mime).put("appProperties",new JSONObject().put("reader104",kind));
  meta.put("parents",new JSONArray().put(folder));
  String boundary="rc"+UUID.randomUUID().toString().replace("-","");
  String raw="--"+boundary+"\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n"+meta+"\r\n--"+boundary+"\r\nContent-Type: "+mime+"\r\n\r\n"+data+"\r\n--"+boundary+"--\r\n";
  return new JSONObject(Store.text(call("/upload/drive/v3/files?uploadType=multipart&fields="+FIELDS,raw.getBytes(StandardCharsets.UTF_8),"multipart/related; boundary="+boundary,false),65536));
 }
 static String fileId(JSONObject f)throws Exception{
  String id=f.getString("id");
  if(!id.matches("[a-zA-Z0-9_-]+")||!f.getBoolean("ownedByMe")||f.optBoolean("shared",true))throw new IOException("文件已共享或归属异常，已停用传输");
  return id;
 }
 private JSONObject metadata(String path,JSONObject data,boolean patch)throws Exception{
  String args=path.contains("?")?"&":"?";
  return new JSONObject(Store.text(call("/drive/v3/files"+path+args+"fields="+FIELDS,
   data.toString().getBytes(StandardCharsets.UTF_8),"application/json",patch),65536));
 }
 private void move(JSONObject file,String parent)throws Exception{
  JSONArray parents=file.getJSONArray("parents");
  if(parents.length()!=1||!parents.getString(0).matches("[A-Za-z0-9_-]+"))throw new IOException("请检查阅读库位置");
  if(!parent.equals(parents.getString(0))){
   JSONObject moved=metadata("/"+fileId(file)+"?addParents="+parent+"&removeParents="+parents.getString(0),new JSONObject(),true);
   if(!fileId(file).equals(fileId(moved))||!parent.equals(moved.getJSONArray("parents").getString(0)))throw new IOException("阅读库移动未完成");
  }
 }
 static boolean merge(JSONObject dest,JSONObject source,boolean docs)throws Exception{
  boolean changed=false;
  for(Iterator<String> it=source.keys();it.hasNext();){
   String k=it.next();JSONObject x=source.getJSONObject(k);
   if(docs&&(!Rules.valid(k)||!x.getString("id").equals(k)||!"手机文章".equals(x.getString("project"))))throw new IOException("文章格式异常");
   if(!dest.has(k)||(!docs&&Rules.newer(x.getString("updated"),dest.getJSONObject(k).getString("updated")))){
    dest.put(k,x);changed=true;
   }
  }
  return changed;
 }
 void transfer(Store s)throws Exception{
  String q="trashed = false and 'me' in owners and (appProperties has { key='reader104' and value='book' } or appProperties has { key='reader104' and value='notes' } or appProperties has { key='reader104' and value='folder' })";
  JSONObject page=get("files?spaces=drive&q="+Uri.encode(q)+"&fields=nextPageToken,files("+FIELDS+")");
  if(page.has("nextPageToken"))throw new IOException("存在多份阅读库");
  JSONArray files=page.getJSONArray("files");Map<String,JSONObject> found=new HashMap<>();
  for(int i=0;i<files.length();i++){
   JSONObject f=files.getJSONObject(i);fileId(f);
   if(found.put(f.getJSONObject("appProperties").getString("reader104"),f)!=null)throw new IOException("存在重复阅读库，请检查云盘");
  }
  JSONObject book=found.get("book"),notes=found.get("notes"),folder=found.get("folder");
  if(!s.active()||s.p.getBoolean("paused",false))return;
  if(book==null&&(notes!=null||s.p.contains("cloudBook")))throw new IOException("请在云盘恢复原阅读库");
  if(notes==null&&s.p.contains("cloudNotes"))throw new IOException("请在云盘恢复手机笔记文件");
  String mime="application/vnd.google-apps.folder",label="Codex 阅读中心同步";
  if(folder==null)folder=metadata("",new JSONObject().put("name",label).put("mimeType",mime).put("appProperties",new JSONObject().put("reader104","folder")),false);
  String parent=fileId(folder);
  if(!label.equals(folder.getString("name"))||!mime.equals(folder.getString("mimeType")))throw new IOException("请恢复同步文件夹名称");
  if(book==null){
   String key=UUID.randomUUID().toString().replace("-","");
   book=create(parent,"book","CodexReader-"+key+".zip","reader104:"+key);
  }
  String id=fileId(book),name=book.getString("name");
  if(!Rules.mobileName(name)||!id.equals(s.p.getString("cloudBook",id)))throw new IOException("云端阅读库已改变");
  String initial=name.substring(12,44),journalName=name.substring(0,name.length()-4)+".json";
  if(notes!=null&&(!notes.getString("name").equals(journalName)||!fileId(notes).equals(s.p.getString("cloudNotes",fileId(notes)))))throw new IOException("笔记文件不匹配");
  move(book,parent);
  s.p.edit().putString("cloudBook",id).apply();
  boolean downloadPending=false;
  String version=book.getString("version");
  if(book.optLong("size",0)>=100&&(!s.book.isFile()||!version.equals(s.p.getString("revision","")))){
   try{s.install(call("/drive/v3/files/"+id+"?alt=media",null,null,false),version);}
   catch(java.util.zip.ZipException e){
    // A desktop write can briefly expose an incomplete ZIP. Keep the last good snapshot.
    if(!s.book.isFile()||!s.p.contains("id"))throw e;
    downloadPending=true;
   }
  }
  String library=s.p.getString("id",initial);
  if(notes==null)notes=create(parent,"notes",journalName,new JSONObject().put("format","reader1").put("library",library).put("changes",new JSONObject()).toString());
  String nid=fileId(notes);move(notes,parent);
  s.p.edit().putString("cloudNotes",nid).apply();
  String noteVersion=notes.getString("version");
  if(!downloadPending&&noteVersion.equals(s.p.getString("noteVersion",""))&&!s.p.getBoolean("dirty",false)&&library.equals(s.p.getString("linkedLibrary",""))){
   s.p.edit().putString("status","").putLong("synced",System.currentTimeMillis()).apply();return;
  }
  JSONObject j=get("files/"+nid+"?alt=media");
  String prior=j.getString("library");
  if(!"reader1".equals(j.getString("format"))||(!Rules.paired(library,prior)&&!initial.equals(prior)))throw new IOException("阅读库与批注不匹配");
  JSONObject remote=j.getJSONObject("changes"),docs=j.optJSONObject("documents");
  if(docs==null)docs=new JSONObject();
  boolean write=merge(remote,s.changes(),false);
  write|=merge(docs,s.documents(),true);
  if(write||!prior.equals(library)){
   j.put("library",library).put("documents",docs);
   byte[] bytes=j.toString().getBytes(StandardCharsets.UTF_8);
   if(bytes.length>32<<20)throw new IOException("批注超出同步容量");
   if(!s.active()||s.p.getBoolean("paused",false))return;
   Store.text(call("/upload/drive/v3/files/"+nid+"?uploadType=media",bytes,"application/json",true),1<<20);
   if(!j.toString().equals(get("files/"+nid+"?alt=media").toString()))throw new IOException("笔记回读不一致");
   noteVersion="";
  }
  synchronized(s.p){
   boolean more=merge(remote,s.changes(),false)|merge(docs,s.documents(),true);
   if(!s.p.edit().putString("changes",remote.toString()).putString("documents",docs.toString()).putString("linkedLibrary",library)
    .putString("noteVersion",noteVersion).putBoolean("dirty",more).putString("status",downloadPending?"笔记已上传，正文稍后重试":"").putLong("synced",System.currentTimeMillis()).commit())throw new IOException("保存失败");
  }
 }
}
