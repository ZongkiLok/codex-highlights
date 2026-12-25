package org.readingcenter.mobile;
import android.annotation.SuppressLint;
import android.app.*;
import android.accounts.AccountManager;
import com.google.android.gms.auth.api.identity.*;
import com.google.android.gms.common.*;
import com.google.android.gms.common.api.ApiException;
import android.app.job.*;
import android.content.*;
import android.os.*;
import android.net.Uri;
import android.webkit.*;
import android.view.*;
import org.json.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
public class MainActivity extends Activity {
 WebView web; Store store;String export;
 final Handler timer=new Handler(Looper.getMainLooper());
 final Runnable push=this::sync;
 final Runnable poll=new Runnable(){public void run(){sync();timer.postDelayed(this,60000);}};
 final java.util.concurrent.atomic.AtomicBoolean running=new java.util.concurrent.atomic.AtomicBoolean();
 volatile boolean again;
 void changed(){
  if(store.active()&&!store.p.getBoolean("paused",false)){
   JobScheduler jobs=getSystemService(JobScheduler.class);
   if(jobs.getPendingJob(102)==null)
    jobs.schedule(new JobInfo.Builder(102,new ComponentName(this,SyncJob.class)).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setMinimumLatency(15000).setPersisted(true).build());
  }
  js("pending=true");timer.removeCallbacks(push);timer.postDelayed(push,650);
 }
 void theme(){
  boolean dark=(getResources().getConfiguration().uiMode&48)==32;
  int bg=dark?0xff202022:0xffffffff;
  web.setBackgroundColor(bg);
  getWindow().getDecorView().setSystemUiVisibility(dark?0:View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR|View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
  getWindow().setStatusBarColor(bg);getWindow().setNavigationBarColor(bg);
  js("document.documentElement.style.colorScheme='"+(dark?"dark":"light")+"'");
 }
 @Override public void onConfigurationChanged(android.content.res.Configuration c){super.onConfigurationChanged(c);theme();}
 @Override @SuppressLint({"SetJavaScriptEnabled","AddJavascriptInterface"})
 public void onCreate(Bundle b){
  super.onCreate(b);if(b!=null)requested=b.getString("requested");store=new Store(this);
  web=new WebView(this);setContentView(web);
  web.setOnApplyWindowInsetsListener((v,i)->{v.setPadding(i.getSystemWindowInsetLeft(),i.getSystemWindowInsetTop(),i.getSystemWindowInsetRight(),i.getSystemWindowInsetBottom());return i;});
  WebSettings s=web.getSettings();s.setAllowFileAccess(false);s.setAllowContentAccess(false);s.setBlockNetworkLoads(true);s.setJavaScriptEnabled(true);
  web.setWebViewClient(new WebViewClient(){
   public void onPageFinished(WebView v,String url){theme();}
   public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){return true;}
  });
  web.addJavascriptInterface(new Object(){
   @JavascriptInterface public void send(String json){SyncJob.Q.execute(()->handle(json));}
  },"Reader");
  web.loadUrl("file:///android_asset/index.html");
 }
 String requested;
 void schedule(){
  JobScheduler jobs=getSystemService(JobScheduler.class);
  if(!store.active()||store.p.getBoolean("paused",false)){jobs.cancel(101);jobs.cancel(102);return;}
  if(jobs.getPendingJob(101)==null)jobs.schedule(new JobInfo.Builder(101,new ComponentName(this,SyncJob.class)).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setPersisted(true).setPeriodic(900000L).build());
 }
 void js(String code){runOnUiThread(()->{if(!isDestroyed()&&!isFinishing())web.evaluateJavascript(code,null);});}
 void fail(){js("tip('操作未完成，请检查网络或存储空间')");}
 void show()throws Exception{js("library("+store.index()+")");}
 void sync(){
  if(!store.active()||store.p.getBoolean("paused",false))return;
  if(!running.compareAndSet(false,true)){again=true;return;}
  SyncJob.NET.execute(()->{
   try{store.sync(false);}catch(Exception ignored){}
   SyncJob.Q.execute(()->{
    running.set(false);
    if(store.active()&&!store.p.getBoolean("dirty",false))getSystemService(JobScheduler.class).cancel(102);
    if(store.active())try{show();}catch(Exception e){fail();}
    if(again){again=false;sync();}
   });
  });
 }
 void problem(String message){js("driveProblem("+JSONObject.quote(message)+")");}
 void login(){
  int code=GoogleApiAvailability.getInstance().isGooglePlayServicesAvailable(this);
  if(code!=ConnectionResult.SUCCESS){
   problem("Google Play 服务不可用（"+code+"）。请先安装、启用或更新 Google Play 服务。");return;
  }
  try{startActivityForResult(AccountManager.newChooseAccountIntent(null,null,new String[]{"com.google"},null,null,null,null),10);}
  catch(ActivityNotFoundException e){problem("系统无法打开 Google 账号选择器");}
 }
 void authFailure(Exception e){
  if(e instanceof ApiException)problem("Google 授权失败（"+((ApiException)e).getStatusCode()+"），请使用测试账号并检查 Google Play 服务。");
  else problem("授权未完成，请重试。");
 }
 void authorized(AuthorizationResult result){
  if(result.hasResolution()){
   try{startIntentSenderForResult(result.getPendingIntent().getIntentSender(),11,null,0,0,0);}
   catch(Exception e){authFailure(e);}return;
  }
  final String name=requested;
  if(name==null){problem("请重新选择账号");return;}
  js("tip('正在验证 Google Drive…')");
  SyncJob.Q.execute(()->{
   try{
    Drive cloud=new Drive(result);String owner=cloud.owner();
    if(!Store.account(this).edit().putString("owner",owner).putString("name",name).commit())throw new IOException();
    runOnUiThread(()->{if(!isDestroyed())recreate();});
   }catch(Exception e){problem(Store.reason(e));}
  });
 }
 @Override protected void onSaveInstanceState(Bundle b){super.onSaveInstanceState(b);b.putString("requested",requested);}
 void handle(String json){
  try{
   JSONObject o=new JSONObject(json);String a=o.getString("action");
   switch(a){
    case "reload":show();break;
    case "ready":show();schedule();if(store.active())sync();break;
    case "sync":sync();break;
    case "pause":store.p.edit().putBoolean("paused",!store.p.getBoolean("paused",false)).apply();schedule();show();sync();break;
    case "offline":
     if(!store.active())runOnUiThread(()->{
      try{startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*").addCategory(Intent.CATEGORY_OPENABLE),4);}catch(ActivityNotFoundException e){fail();}
     });break;
    case "login":runOnUiThread(this::login);break;
    case "logout":
     getSystemService(JobScheduler.class).cancel(101);getSystemService(JobScheduler.class).cancel(102);
     if(!store.account.edit().clear().commit())throw new IOException();
     runOnUiThread(this::recreate);break;
    case "revoke":runOnUiThread(()->{try{startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse("https://myaccount.google.com/connections")));}catch(ActivityNotFoundException e){fail();}});break;
    case "open":
     String id=o.getString("id");if(!Rules.valid(id))return;
     JSONObject row=store.open(id);
     js("receive({kind:'thread',data:"+row+",jump:"+JSONObject.quote(o.optString("jump"))+"})");break;
    case "save":
     if(!store.p.edit().putString("cfg",o.getJSONObject("db").getJSONObject("cfg").toString()).commit())fail();break;
    case "add":{
     String title=o.getString("title").trim(),body=o.getString("text");
     if(title.isEmpty()||body.trim().isEmpty()||body.length()>500000||title.length()>160)throw new IOException();
     String key=java.util.UUID.randomUUID().toString(),now=java.time.Instant.now().toString();
     JSONObject msg=new JSONObject().put("id",key).put("role","user").put("text",body).put("time",now);
     JSONObject doc=new JSONObject().put("id",key).put("title",title).put("project","手机文章").put("date",now.substring(0,10)).put("messages",new JSONArray().put(msg));
     synchronized(store.p){
      String docs=store.documents().put(key,doc).toString();
      if(docs.getBytes(StandardCharsets.UTF_8).length>24<<20)throw new IOException();
      if(!store.p.edit().putString("documents",docs).putBoolean("dirty",true).commit())throw new IOException();
     }
     changed();js("if(box.open)box.close()");show();js("receive({kind:'thread',data:"+doc+"})");break;
    }
    case "mark":
     JSONObject x=o.getJSONObject("item");if(!Rules.valid(x.getString("id")))return;
     synchronized(store.p){JSONObject changes=store.changes().put(x.getString("uid"),x);
     if(!store.p.edit().putString("changes",changes.toString()).putBoolean("dirty",true).commit())fail();
     else changed();}break;
    case "copy":runOnUiThread(()->getSystemService(ClipboardManager.class).setPrimaryClip(ClipData.newPlainText("阅读",o.optString("text"))));break;
    case "export":
     export=o.getJSONArray("files").getJSONObject(0).getString("body");
     runOnUiThread(()->startActivityForResult(new Intent(Intent.ACTION_CREATE_DOCUMENT).setType("text/markdown").putExtra(Intent.EXTRA_TITLE,"阅读笔记.md"),3));break;
   }
  }catch(Exception e){fail();}
 }
 @Override protected void onActivityResult(int req,int result,Intent data){
  super.onActivityResult(req,result,data);
  if(req==10||req==11){
   if(result!=RESULT_OK||data==null){problem("已取消登录，原有笔记保持不变");return;}
   try{
    AuthorizationClient client=Identity.getAuthorizationClient(this);
    if(req==11){authorized(client.getAuthorizationResultFromIntent(data));return;}
    requested=data.getStringExtra(AccountManager.KEY_ACCOUNT_NAME);
    if(requested==null){problem("请选择 Google 账号");return;}
    client.authorize(Drive.request(requested)).addOnSuccessListener(this,this::authorized).addOnFailureListener(this,this::authFailure);
   }catch(Exception e){authFailure(e);}return;
  }
  if((req!=3&&req!=4)||result!=RESULT_OK||data==null||data.getData()==null)return;
  Uri u=data.getData();if(!"content".equals(u.getScheme()))return;
  SyncJob.Q.execute(()->{
   try{
    if(req==4&&!store.active()){store.install(store.cr.openInputStream(u),"offline");show();js("tip('仅导入离线副本，未连接云盘')");return;}
    if(req==3){if(export==null)return;try(OutputStream out=store.cr.openOutputStream(u,"wt")){out.write(export.getBytes(StandardCharsets.UTF_8));}js("tip('Markdown 已保存')");return;}

   }catch(Exception e){fail();}
  });
 }
 boolean resumed;
 @Override protected void onResume(){
  super.onResume();if(resumed)sync();resumed=true;
  timer.removeCallbacks(poll);timer.postDelayed(poll,60000);
 }
 @Override protected void onStop(){
  super.onStop();timer.removeCallbacks(poll);timer.removeCallbacks(push);
  SyncJob.Q.execute(()->{if(store.p.getBoolean("dirty",false))sync();});
 }
 @Override public void onBackPressed(){web.evaluateJavascript("back()",v->{if("false".equals(v))finish();});}
}
