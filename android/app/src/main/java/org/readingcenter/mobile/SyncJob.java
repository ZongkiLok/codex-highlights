package org.readingcenter.mobile;
import android.app.job.*;
import android.content.*;
import android.net.Uri;
import java.io.*;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.zip.*;
import org.json.*;
public class SyncJob extends JobService {
 static final ExecutorService Q=Executors.newSingleThreadExecutor();
 static final ExecutorService NET=Executors.newSingleThreadExecutor();
 public boolean onStartJob(JobParameters p){NET.execute(()->{try{new Store(this).sync(false);jobFinished(p,false);}catch(Exception e){jobFinished(p,true);}});return true;}
 public boolean onStopJob(JobParameters p){return true;}
}
class Store {
 final SharedPreferences p;final ContentResolver cr;final File dir,book;
 final Context context;final String owner;final SharedPreferences account;
 static SharedPreferences account(Context c){return c.getSharedPreferences("google-login",0);}
 Store(Context c){
  context=c.getApplicationContext();account=account(c);owner=account.getString("owner","");
  String suffix=owner.isEmpty()?"":"-"+owner;
  p=c.getSharedPreferences("reader"+suffix,0);cr=c.getContentResolver();
  dir=owner.isEmpty()?c.getFilesDir():new File(c.getFilesDir(),"account"+suffix);
  if(!dir.exists())dir.mkdirs();book=new File(dir,"book.zip");
 }
 boolean active(){return !owner.isEmpty()&&owner.equals(account.getString("owner",""));}
 void sync(boolean force)throws Exception{
  if(!active()||p.getBoolean("paused",false))return;
  try{
   Drive cloud=Drive.silent(context,account.getString("name",""));
   if(!owner.equals(cloud.owner()))throw new IOException("账号校验失败");
   if(active())cloud.transfer(this);
  }catch(Exception e){p.edit().putString("status",reason(e)).apply();throw e;}
 }
 static String reason(Exception e){
  String msg=String.valueOf(e.getMessage());
  if(msg.startsWith("Drive HTTP ")||msg.matches("^[一-龥].{0,42}$"))return msg;
  if(e instanceof java.util.zip.ZipException)return "阅读库正在更新，稍后自动重试";
  return "同步暂未完成，请检查网络或重新登录";
 }
 static String text(InputStream in,int limit)throws Exception{
  try(InputStream s=in;ByteArrayOutputStream out=new ByteArrayOutputStream()){
   byte[] b=new byte[65536];int n;
   while((n=s.read(b))!=-1){if(out.size()+n>limit)throw new IOException();out.write(b,0,n);}
   return out.toString("UTF-8");
  }
 }
 JSONObject entry(File f,String name)throws Exception{
  try(ZipFile z=new ZipFile(f)){return new JSONObject(text(z.getInputStream(z.getEntry(name+".json")),96<<20));}
 }
 JSONObject changes()throws Exception{return new JSONObject(p.getString("changes","{}"));}
 JSONObject documents()throws Exception{return new JSONObject(p.getString("documents","{}"));}
 JSONObject open(String id)throws Exception{
  JSONObject d=documents().optJSONObject(id);
  return d!=null?d:entry(book,"items/"+id);
 }
 JSONObject index()throws Exception{
  JSONObject o=book.exists()?entry(book,"index"):new JSONObject().put("items",new JSONArray()).put("list",new JSONArray());
  JSONArray list=o.getJSONArray("list");Set<String> seen=new HashSet<>();
  for(int i=0;i<list.length();i++)seen.add(list.getJSONObject(i).getString("id"));
  JSONObject docs=documents();
  for(Iterator<String> it=docs.keys();it.hasNext();){
   String id=it.next();if(seen.add(id))list.put(new JSONObject(docs.getJSONObject(id),new String[]{"id","title","project","date"}));
  }
  return o.put("changes",changes()).put("cfg",new JSONObject(p.getString("cfg","{}"))).put("cloud",active()).put("linked",active()&&p.contains("synced")).put("status",p.getString("status","")).put("last",p.getLong("synced",0)).put("paused",p.getBoolean("paused",false)).put("pending",p.getBoolean("dirty",false));
 }
 void install(InputStream source,String revision)throws Exception{
  File tmp=new File(dir,"download.tmp");
  try(InputStream in=source;FileOutputStream out=new FileOutputStream(tmp)){
   byte[] b=new byte[65536];int n;long size=0;
   while((n=in.read(b))!=-1){if((size+=n)>512L<<20)throw new IOException();out.write(b,0,n);}
   out.getFD().sync();
  }
  JSONObject idx=entry(tmp,"index");String id=idx.getString("library");
  if(!"reader1".equals(idx.getString("format"))||!Rules.paired(id,p.getString("id",id)))throw new IOException();
  JSONArray rows=idx.getJSONArray("list");idx.getJSONArray("items");
  try(ZipFile z=new ZipFile(tmp)){
   for(int i=0;i<rows.length();i++){
    String k=rows.getJSONObject(i).getString("id");
    if(!Rules.valid(k))throw new IOException();
    ZipEntry e=z.getEntry("items/"+k+".json");CRC32 sum=new CRC32();
    if(e==null||e.getSize()<1||e.getSize()>(96<<20))throw new IOException();
    try(InputStream s=z.getInputStream(e)){byte[] b=new byte[32768];int n;while((n=s.read(b))!=-1)sum.update(b,0,n);}
    if(sum.getValue()!=e.getCrc())throw new IOException();
   }
  }
  Files.move(tmp.toPath(),book.toPath(),StandardCopyOption.ATOMIC_MOVE,StandardCopyOption.REPLACE_EXISTING);
  if(!p.edit().putString("revision",revision).putString("id",id).putLong("last",System.currentTimeMillis()).commit())throw new IOException();
 }
}
