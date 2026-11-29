package org.signalshore.studio;

import android.app.*;
import android.content.*;
import android.content.res.ColorStateList;
import android.graphics.*;
import android.graphics.drawable.*;
import android.net.Uri;
import android.os.*;
import android.text.*;
import android.util.LruCache;
import android.view.*;
import android.view.inputmethod.EditorInfo;
import android.widget.*;
import org.json.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.concurrent.*;

/** Native Android UI, without embedded browser content. Every network page is a v1 JSON read model. */
public final class MainActivity extends Activity {
    static final int BG=0xff101513,PANEL=0xff18201c,SOFT=0xff202c26,LINE=0xff314238,INK=0xffeff8f2,MUTED=0xffa3b7ab,MINT=0xffa6f3c6,DARK=0xff123925;
    final ExecutorService net=Executors.newFixedThreadPool(2);
    final ThreadPoolExecutor pics=new ThreadPoolExecutor(2,2,20,TimeUnit.SECONDS,new ArrayBlockingQueue<>(48),new ThreadPoolExecutor.DiscardPolicy());
    final LruCache<String,Bitmap> cache=new LruCache<String,Bitmap>(12*1024*1024){protected int sizeOf(String k,Bitmap b){return b.getByteCount();}};
    final ArrayDeque<Route> history=new ArrayDeque<>();
    final HashSet<String> busy=new HashSet<>();
    LinearLayout root,body,bottom,head; ScrollView scroll; TextView title,subtitle;
    ServerAddress site; Vault vault; String token=""; JSONObject user; Route current=new Route("feed",0,1,""); JSONObject visible;
    volatile int epoch=0; int openAttempt=0,authAttempt=0; boolean dead=false; String searchDraft="";
    static final class Route {final String op,q;final int id,pg;Route(String op,int id,int pg,String q){this.op=op;this.id=id;this.pg=Math.max(1,pg);this.q=q==null?"":q;}}
    static class ApiError extends Exception {final int status;ApiError(int s,String msg){super(msg);status=s;}}
    interface Result {void ok(JSONObject data);}
    @Override public void onCreate(Bundle state){super.onCreate(state);vault=new Vault(this);makeRoot();
        String saved=getPreferences(MODE_PRIVATE).getString("origin","");if(saved.isEmpty())saved=getString(R.string.initial_site);
        if(!saved.isEmpty())try{site=ServerAddress.parse(saved);token=vault.load(site);}catch(Exception ignored){}
        if(state!=null){String v=state.getString("op","feed");if(Arrays.asList("feed","following","discover","bookmarks","profile","thread","notifications","account").contains(v))current=new Route(v,state.getInt("id"),state.getInt("pg",1),state.getString("q",""));}
        load();warmUser();
    }
    @Override protected void onSaveInstanceState(Bundle b){super.onSaveInstanceState(b);b.putString("op",current.op);b.putInt("id",current.id);b.putInt("pg",current.pg);b.putString("q",current.q);}
    @Override protected void onDestroy(){dead=true;epoch++;net.shutdownNow();pics.shutdownNow();cache.evictAll();super.onDestroy();}
    @Override public void onBackPressed(){if(!history.isEmpty()){current=history.pop();load();}else if(!current.op.equals("feed"))go(new Route("feed",0,1,""),false);else super.onBackPressed();}
    int dp(float n){return Math.round(getResources().getDisplayMetrics().density*n);}
    GradientDrawable bg(int color,int border,int radius){GradientDrawable d=new GradientDrawable();d.setColor(color);d.setCornerRadius(dp(radius));if(border!=0)d.setStroke(dp(1),border);return d;}
    TextView text(String s,int sp,int color,boolean strong){TextView t=new TextView(this);t.setText(s);t.setTextSize(sp);t.setTextColor(color);t.setTypeface(Typeface.create(strong?"sans-serif-medium":"sans-serif",Typeface.NORMAL));t.setIncludeFontPadding(false);t.setGravity(Gravity.START|Gravity.CENTER_VERTICAL);return t;}
    LinearLayout box(boolean horizontal){LinearLayout l=new LinearLayout(this);l.setOrientation(horizontal?LinearLayout.HORIZONTAL:LinearLayout.VERTICAL);if(horizontal)l.setGravity(Gravity.CENTER_VERTICAL);return l;}
    void pad(View v,int l,int t,int r,int b){v.setPadding(dp(l),dp(t),dp(r),dp(b));}
    void gap(LinearLayout l,int n){Space g=new Space(this);if(l.getOrientation()==LinearLayout.HORIZONTAL)l.addView(g,dp(n),1);else l.addView(g,1,dp(n));}
    void weight(LinearLayout l,View v){l.addView(v,new LinearLayout.LayoutParams(0,-2,1));}
    TextView button(String label,boolean major,Runnable click){TextView t=text(label,14,major?DARK:MINT,true);t.setGravity(Gravity.CENTER);t.setMinHeight(dp(44));pad(t,13,6,13,6);t.setBackground(new RippleDrawable(ColorStateList.valueOf(0x4470d998),bg(major?MINT:SOFT,major?0:LINE,14),null));t.setClickable(true);t.setFocusable(true);t.setOnClickListener(v->click.run());return t;}
    LinearLayout card(){LinearLayout p=box(false);pad(p,16,15,16,15);p.setBackground(bg(PANEL,LINE,19));return p;}
    void addCard(LinearLayout p){body.addView(p,-1,-2);gap(body,10);}
    void makeRoot(){
        getWindow().setStatusBarColor(BG);getWindow().setNavigationBarColor(BG);
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE|View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN|View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
        root=box(false);root.setBackgroundColor(BG);root.setOnApplyWindowInsetsListener((v,i)->{v.setPadding(i.getSystemWindowInsetLeft(),i.getSystemWindowInsetTop(),i.getSystemWindowInsetRight(),i.getSystemWindowInsetBottom());return i.consumeSystemWindowInsets();});setContentView(root);
        head=box(true);pad(head,18,8,12,7);LinearLayout labels=box(false);subtitle=text("",11,MINT,true);subtitle.setLetterSpacing(.12f);title=text("",24,INK,true);labels.addView(subtitle);gap(labels,2);labels.addView(title);weight(head,labels);
        head.addView(button("刷新",false,this::load));gap(head,5);head.addView(button("换站",false,this::serverDialog));root.addView(head,-1,-2);
        scroll=new ScrollView(this);scroll.setFillViewport(true);body=box(false);pad(body,14,9,14,22);scroll.addView(body);root.addView(scroll,new LinearLayout.LayoutParams(-1,0,1));
        bottom=box(true);bottom.setBackgroundColor(PANEL);pad(bottom,7,5,7,5);root.addView(bottom,-1,-2);
    }
    void chrome(String h){title.setText(h);subtitle.setText(site==null?"SIGNAL SHORE  /  NATIVE":"频岸 STUDIO   ·   "+site.display);body.removeAllViews();bottom.removeAllViews();
        String[][] tabs={{"广场","feed"},{"发现","discover"},{"通知","notifications"},{"我的","account"}};
        for(String[] tab:tabs){boolean sel=current.op.equals(tab[1])||(tab[1].equals("feed")&&Arrays.asList("following","bookmarks","thread").contains(current.op));TextView t=button(tab[0],sel,()->go(new Route(tab[1],0,1,""),false));weight(bottom,t);if(!tab[1].equals("account"))gap(bottom,4);}
    }
    void go(Route r,boolean push){if(push){if(history.size()>=20)history.removeLast();history.push(current);}else history.clear();current=r;load();}
    String pageName(){switch(current.op){case "following":return "正在关注";case "bookmarks":return "我的收藏";case "discover":return "发现";case "notifications":return "互动通知";case "profile":return "个人主页";case "thread":return "动态详情";case "account":return "我的频岸";default:return "动态广场";}}
    TextView label(String s){return text(s,15,MUTED,false);}
    void hero(String top,String h,String sub,String action,Runnable cb){LinearLayout p=card();TextView tag=text(top,12,MINT,true);tag.setLetterSpacing(.1f);p.addView(tag);gap(p,13);p.addView(text(h,25,INK,true));gap(p,10);TextView d=label(sub);d.setLineSpacing(dp(3),1);p.addView(d);if(cb!=null){gap(p,18);p.addView(button(action,true,cb));}addCard(p);}
    void load(){epoch++;busy.clear();visible=null;pics.getQueue().clear();chrome(pageName());scroll.scrollTo(0,0);
        if(site==null){hero("SIGNAL SHORE  /  ANDROID","先连到你的社区","输入已部署频岸 Studio 的 HTTPS 地址。动态、互动和私信凭据均留在你选择的站点；本客户端不需要 GitHub 账号。","连接站点",this::serverDialog);return;}
        if(current.op.equals("account")&&token.isEmpty()){hero("ACCOUNT","以访客身份浏览","登录后可以发布、回复、收藏与接收站内通知。账号属于当前站点："+site.display,"登录本站",this::loginDialog);body.addView(button("在系统浏览器注册账号",false,()->external("register")));return;}
        if(Arrays.asList("notifications","following","bookmarks").contains(current.op)&&token.isEmpty()){hero("ACCOUNT","需要登录","此页面属于你的账号，不会向访客公开。","登录本站",this::loginDialog);return;}
        controls();LinearLayout wait=box(true);pad(wait,8,16,8,16);ProgressBar spinner=new ProgressBar(this);wait.addView(spinner,dp(22),dp(22));gap(wait,10);wait.addView(label("正在读取站点数据…"));body.addView(wait);
        Map<String,String> p=new LinkedHashMap<>();if(current.id>0)p.put("id",""+current.id);if(current.pg>1)p.put("pg",""+current.pg);if(!current.q.isEmpty())p.put("q",current.q);
        int e=epoch;ServerAddress at=site;String tok=token;String op=current.op;net.execute(()->{
            try{JSONObject result;try{result=query(at,tok,op,p,null);}catch(ApiError legacy){if(!op.equals("account")||legacy.status!=404)throw legacy;result=query(at,tok,"me",p,null);}
                final JSONObject d=result;runOnUiThread(()->{if(valid(e)){visible=d;display(d);}});}
            catch(Exception ex){runOnUiThread(()->{if(valid(e)){if(expired(ex,tok))return;chrome(pageName());controls();hero("CONNECTIVITY","暂时无法加载",message(ex),"重新加载",this::load);}});}
        });
    }
    boolean valid(int e){return !dead&&epoch==e;}
    void warmUser(){final ServerAddress s=site;final String t=token;if(s==null||t.isEmpty())return;net.execute(()->{try{
        JSONObject d=query(s,t,"me",Collections.emptyMap(),null);runOnUiThread(()->{if(!dead&&s==site&&t.equals(token))user=d.optJSONObject("user");});
    }catch(Exception ex){runOnUiThread(()->{if(!dead&&s==site&&t.equals(token))expired(ex,t);});}});}
    boolean expired(Exception ex,String used){if(ex instanceof ApiError&&((ApiError)ex).status==401&&!used.isEmpty()&&used.equals(token)){
        vault.remove(site);token="";user=null;cache.evictAll();toast("会话已过期，请重新登录。");load();return true;}return false;}
    String message(Exception e){if(e instanceof ApiError||e instanceof IllegalArgumentException)return e.getMessage();if(e instanceof javax.net.ssl.SSLException)return "无法验证站点的 HTTPS 证书。请检查域名、证书与设备时间。";return "无法与站点连通。请检查网络、地址和服务器版本后重试。";}
    JSONObject query(ServerAddress s,String tok,String op,Map<String,String> params,JSONObject payload)throws Exception{
        Wire.Reply r=Wire.call(s,s.api(op,params),tok,payload==null?null:payload.toString().getBytes(StandardCharsets.UTF_8),false);
        JSONObject j;try{j=new JSONObject(new String(r.bytes,StandardCharsets.UTF_8));}catch(Exception e){throw new ApiError(r.status,"站点未返回有效的 v1 JSON 响应（HTTP "+r.status+"）。");}
        if(r.status<200||r.status>=300||!j.optBoolean("ok")){JSONObject err=j.optJSONObject("error");String m=err==null?"请求未完成（HTTP "+r.status+"）。":err.optString("message","站点拒绝了请求。");throw new ApiError(r.status,m.substring(0,Math.min(m.length(),200)));}
        JSONObject d=j.optJSONObject("data");if(d==null)throw new ApiError(502,"站点返回的格式不兼容。");return d;
    }
    void controls(){
        if(Arrays.asList("feed","following","bookmarks").contains(current.op)){
            LinearLayout tabs=box(true);String[][] group={{"推荐","feed"},{"关注","following"},{"收藏","bookmarks"}};for(String[] k:group){weight(tabs,button(k[0],current.op.equals(k[1]),()->go(new Route(k[1],0,1,""),false)));gap(tabs,4);}
            weight(tabs,button("发布",false,()->composer(0)));body.addView(tabs);gap(body,10);
        }else if(current.op.equals("discover")){
            LinearLayout row=box(true);EditText input=edit("搜索正文、作者或 #话题",true);input.setText(current.q);input.setImeOptions(EditorInfo.IME_ACTION_SEARCH);weight(row,input);gap(row,7);
            Runnable search=()->{String q=input.getText().toString().trim();go(new Route("discover",0,1,q),false);};row.addView(button("搜索",true,search));input.setOnEditorActionListener((v,a,k)->{if(a==EditorInfo.IME_ACTION_SEARCH){search.run();return true;}return false;});body.addView(row);gap(body,12);
        }else if(!history.isEmpty()){body.addView(button("返回上一页",false,this::onBackPressed));gap(body,10);}
    }
    void display(JSONObject d){chrome(pageName());controls();scroll.scrollTo(0,0);
        if(current.op.equals("account")){user=d.optJSONObject("user");if(user==null){hero("ACCOUNT","无法读取账号","请再次登录获取账户信息。","登录",this::loginDialog);return;}account();return;}
        if(current.op.equals("notifications")){notices(d);pager(d);return;}
        if(current.op.equals("profile")){JSONObject u=d.optJSONObject("profile");if(u!=null)profile(u);}
        if(current.op.equals("discover")){
            JSONArray ts=d.optJSONArray("topics");if(current.q.isEmpty()&&ts!=null&&ts.length()>0){LinearLayout p=card();p.addView(text("正在讨论",16,INK,true));HorizontalScrollView h=new HorizontalScrollView(this);h.setHorizontalScrollBarEnabled(false);LinearLayout tray=box(true);for(int i=0;i<Math.min(ts.length(),6);i++){JSONObject t=ts.optJSONObject(i);if(t==null)continue;String tag=t.optString("tag");tray.addView(button("#"+tag,false,()->go(new Route("discover",0,1,"#"+tag),true)));gap(tray,5);}gap(p,8);h.addView(tray);p.addView(h);addCard(p);}
            JSONArray people=d.optJSONArray("people");if(!current.q.isEmpty()&&people!=null&&people.length()>0){LinearLayout p=card();p.addView(text("相关用户",16,INK,true));for(int i=0;i<Math.min(people.length(),4);i++){JSONObject u=people.optJSONObject(i);if(u==null)continue;int id=u.optInt("id");gap(p,5);p.addView(button(u.optString("name")+"   @"+u.optString("handle"),false,()->go(new Route("profile",id,1,""),true)));}addCard(p);}
        }
        boolean thread=current.op.equals("thread");JSONObject subject=d.optJSONObject("subject");if(thread&&subject!=null){post(subject,true);TextView heading=text("回复",16,INK,true);pad(heading,2,6,0,12);body.addView(heading);}
        JSONArray items=d.optJSONArray("posts");if(items==null||items.length()==0){hero("FEED",thread?"还没有回复":"暂时没有动态",thread?"写下第一条回应。":"换个话题看看，或发布自己的第一条动态。",thread&&subject!=null?"写回复":null,thread&&subject!=null?()->composer(subject.optInt("id")):null);}
        else for(int i=0;i<Math.min(20,items.length());i++){JSONObject x=items.optJSONObject(i);if(x!=null)post(x,false);}
        pager(d);
    }
    void profile(JSONObject u){LinearLayout p=card();p.addView(text(name(u),24,INK,true));gap(p,5);p.addView(label("@"+u.optString("handle")));String bio=u.optString("bio","");if(!bio.isEmpty()){gap(p,9);p.addView(label(bio));}gap(p,9);p.addView(label(u.optInt("followers")+" 位关注者  ·  "+u.optInt("posts")+" 条动态"));
        int uid=u.optInt("id");if(uid>0&&!(user!=null&&user.optInt("id")==uid)){gap(p,12);p.addView(button(u.optBoolean("following")?"取消关注":"关注此人",false,()->act("follow",uid,"",0,"")));}addCard(p);}
    String name(JSONObject u){return u.optString("name","频岸用户")+(yn(u,"is_blue")?"  ✓":"");}
    boolean yn(JSONObject o,String k){return o.optBoolean(k,false)||o.optInt(k,0)==1;}
    String stamp(String t){return t==null?"":t.replace('T',' ').replace("Z"," UTC");}
    void post(JSONObject x,boolean main){final int id=x.optInt("id"),author=x.optInt("user_id");LinearLayout p=card();
        String boost=x.isNull("boost_name")?"":x.optString("boost_name");if(!boost.isEmpty()){p.addView(text(boost+" 转发了这条动态",12,MINT,false));gap(p,9);}
        LinearLayout by=box(true);FrameLayout face=new FrameLayout(this);face.setBackground(bg(SOFT,LINE,13));face.setClipToOutline(true);TextView av=text(first(x.optString("name")),17,MINT,true);av.setGravity(Gravity.CENTER);face.addView(av,new FrameLayout.LayoutParams(-1,-1));String avatar=x.isNull("avatar_url")?"":x.optString("avatar_url");if(!avatar.isEmpty()){ImageView pic=new ImageView(this);pic.setScaleType(ImageView.ScaleType.CENTER_CROP);face.addView(pic,new FrameLayout.LayoutParams(-1,-1));image(avatar,pic);}by.addView(face,dp(42),dp(42));gap(by,9);LinearLayout sig=box(false);sig.addView(text(name(x),16,INK,true));gap(sig,3);sig.addView(text("@"+x.optString("handle"),12,MUTED,false));weight(by,sig);by.setOnClickListener(v->go(new Route("profile",author,1,""),true));by.setFocusable(true);by.setContentDescription("查看 "+x.optString("name")+" 的主页");p.addView(by);
        gap(p,12);TextView copy=text(x.optString("body"),main?18:16,INK,false);copy.setLineSpacing(dp(3),1);copy.setTextIsSelectable(main);if(!main)copy.setOnClickListener(v->go(new Route("thread",id,1,""),true));p.addView(copy);
        String ref=x.isNull("photo_url")?"":x.optString("photo_url");if(!ref.isEmpty()){gap(p,11);ImageView im=new ImageView(this);im.setContentDescription(x.optString("photo_alt","动态附图"));im.setAdjustViewBounds(true);im.setScaleType(ImageView.ScaleType.CENTER_CROP);im.setBackground(bg(SOFT,0,12));im.setClipToOutline(true);p.addView(im,-1,dp(170));image(ref,im);}
        JSONObject quote=x.optJSONObject("quote");if(quote!=null){gap(p,8);TextView qt=text(yn(quote,"deleted")?"引用的动态不可用":"引用 · "+quote.optString("name")+"\n"+quote.optString("body"),14,MUTED,false);pad(qt,9,8,9,8);qt.setBackground(bg(SOFT,LINE,10));p.addView(qt);int qid=quote.optInt("id");if(qid>0)qt.setOnClickListener(v->go(new Route("thread",qid,1,""),true));}
        gap(p,12);p.addView(text(stamp(x.optString("created_at")),12,MUTED,false));gap(p,9);
        LinearLayout actions=box(true);actionChip(actions,"回复 "+x.optInt("replies"),()->{if(main)composer(id);else go(new Route("thread",id,1,""),true);});actionChip(actions,(yn(x,"liked")?"已赞 ":"赞 ")+x.optInt("likes"),()->act("like",id,"",0,""));actionChip(actions,yn(x,"bookmarked")?"已收藏":"收藏",()->act("bookmark",id,"",0,""));actionChip(actions,"更多",()->more(x));p.addView(actions);addCard(p);
    }
    String first(String n){return n.isEmpty()?"岸":n.substring(0,n.offsetByCodePoints(0,1));}
    void actionChip(LinearLayout row,String s,Runnable click){TextView b=button(s,false,click);b.setTextSize(13);pad(b,2,5,2,5);weight(row,b);gap(row,3);}
    void more(JSONObject x){String[] opts={"写回复",yn(x,"reposted")?"取消转发":"转发动态","举报动态","屏蔽作者"};new AlertDialog.Builder(this).setTitle("动态操作").setItems(opts,(d,i)->{
        int id=x.optInt("id");if(i==0)composer(id);if(i==1)act("repost",id,"",0,"");if(i==2){EditText t=edit("请说明原因（3–160字）",false);new AlertDialog.Builder(this).setTitle("举报动态").setView(t).setPositiveButton("提交",(a,b)->act("report_post",id,"",0,t.getText().toString())).setNegativeButton("取消",null).show();}if(i==3)new AlertDialog.Builder(this).setMessage("屏蔽后将隐藏双方动态及私信，并解除关注。").setPositiveButton("确认屏蔽",(a,b)->act("block",x.optInt("user_id"),"",0,"")).setNegativeButton("取消",null).show();
    }).show();}
    void image(String ref,ImageView v){final int e=epoch;final ServerAddress s=site;final String t=token;final String k=s.origin+"|"+ref;Bitmap hit=cache.get(k);if(hit!=null){v.setImageBitmap(hit);return;}
        pics.execute(()->{if(!valid(e))return;try{Wire.Reply r=Wire.call(s,s.media(ref),t,null,true);if(r.status!=200||!r.type.toLowerCase(Locale.ROOT).startsWith("image/"))return;
            BitmapFactory.Options o=new BitmapFactory.Options();o.inJustDecodeBounds=true;BitmapFactory.decodeByteArray(r.bytes,0,r.bytes.length,o);if(o.outWidth<=0||o.outHeight<=0||((long)o.outWidth)*o.outHeight>16000000)return;
            o.inJustDecodeBounds=false;o.inSampleSize=1;while(Math.max(o.outWidth,o.outHeight)/o.inSampleSize>1250)o.inSampleSize*=2;Bitmap b=BitmapFactory.decodeByteArray(r.bytes,0,r.bytes.length,o);
            if(b!=null)runOnUiThread(()->{if(valid(e)){cache.put(k,b);v.setImageBitmap(b);}});
        }catch(Exception ignored){}});}
    void notices(JSONObject d){JSONArray arr=d.optJSONArray("notices");if(arr==null||arr.length()==0){hero("INBOX","还没有新通知","关注、点赞、回复和转发产生的通知会显示在这里。",null,null);return;}
        if(d.optInt("unread")>0){body.addView(button("全部标记为已读",false,()->act("read_notifications",0,"",0,"")));gap(body,10);}
        for(int i=0;i<Math.min(arr.length(),24);i++){JSONObject n=arr.optJSONObject(i);if(n==null)continue;String kind=n.optString("kind");String what=kind.equals("follow")?"关注了你":kind.equals("reply")?"回复了动态":kind.equals("repost")?"转发了动态":"赞了动态";LinearLayout p=card();
            p.addView(text((yn(n,"is_read")?"":"●  ")+n.optString("name")+" "+what,16,INK,true));gap(p,6);p.addView(label(stamp(n.optString("created_at"))));int id=n.optInt("post_id"),aid=n.optInt("actor_id");p.setOnClickListener(v->go(new Route(id>0?"thread":"profile",id>0?id:aid,1,""),true));p.setFocusable(true);addCard(p);}
    }
    void pager(JSONObject d){boolean more=yn(d,"has_more");if(current.pg>1||more){LinearLayout row=box(true);if(current.pg>1)weight(row,button("上一页",false,()->go(new Route(current.op,current.id,current.pg-1,current.q),true)));if(more){gap(row,6);weight(row,button("下一页",false,()->go(new Route(current.op,current.id,current.pg+1,current.q),true)));}body.addView(row);}}
    void account(){hero("YOUR ACCOUNT",name(user),"@"+user.optString("handle")+"\n"+user.optString("email")+" · "+(yn(user,"verified")?"邮箱已验证":"邮箱待验证"),"查看我的主页",()->go(new Route("profile",user.optInt("id"),1,""),true));
        hero("MEMBERSHIP",yn(user,"is_member")?"永久会员已开通":"普通账户","会员身份与订单状态由本站返回。收款和原图下载在系统浏览器进行；不会把 App 的会话传给浏览器。","在浏览器管理会员",()->external("member"));
        LinearLayout list=card();LinearLayout top=box(true);weight(top,text("我的订单",18,INK,true));top.addView(button("刷新订单",false,this::load));list.addView(top);JSONArray orders=visible==null?null:visible.optJSONArray("orders");
        if(orders==null||orders.length()==0){gap(list,12);list.addView(label(orders==null?"当前站点版本尚未开放原生订单，请在系统浏览器中查看。":"当前账号没有会员订单。"));}
        else for(int i=0;i<Math.min(orders.length(),30);i++){JSONObject row=orders.optJSONObject(i);if(row==null)continue;gap(list,14);View sep=new View(this);sep.setBackgroundColor(LINE);list.addView(sep,-1,dp(1));gap(list,12);
            String status=row.optString("status_label",row.optString("status",""));String amt=row.optString("amount","");TextView state=text(status+"   "+(amt.isEmpty()?"":"¥"+amt),16,INK,true);list.addView(state);gap(list,5);
            String code=row.optString("code","");TextView oid=label(code);oid.setTextIsSelectable(true);list.addView(oid);gap(list,4);
            long dt=row.optLong("created_at",0);String date=dt<=0?"":new java.text.SimpleDateFormat("yyyy-MM-dd HH:mm",Locale.getDefault()).format(new Date(dt*1000));
            list.addView(text(row.optString("channel_label","")+"   "+date,13,MUTED,false));}
        addCard(list);if(visible!=null)pager(visible);
        body.addView(button("退出当前站点",false,this::logout));}
    EditText edit(String hint,boolean single){EditText e=new EditText(this);e.setSingleLine(single);e.setTextSize(16);e.setTextColor(INK);e.setHintTextColor(MUTED);e.setHint(hint);pad(e,12,8,12,8);e.setBackground(bg(SOFT,LINE,12));return e;}
    void composer(int parent){if(!logged())return;EditText t=edit(parent>0?"写下你的回复…":"有什么值得分享？",false);t.setMinLines(4);t.setMaxLines(9);t.setGravity(Gravity.TOP);t.setFilters(new InputFilter[]{new InputFilter.LengthFilter(1000)});LinearLayout wrap=box(false);pad(wrap,18,7,18,0);wrap.addView(t);TextView count=label("0 / 500");wrap.addView(count);t.addTextChangedListener(new TextWatcher(){public void beforeTextChanged(CharSequence s,int st,int c,int a){}public void onTextChanged(CharSequence s,int st,int before,int n){count.setText(Character.codePointCount(s,0,s.length())+" / 500");}public void afterTextChanged(Editable s){}});
        AlertDialog dialog=new AlertDialog.Builder(this).setTitle(parent>0?"回复动态":"发布动态").setView(wrap).setPositiveButton("发布",null).setNegativeButton("取消",null).show();dialog.getButton(-1).setOnClickListener(v->{String b=t.getText().toString().trim();if(b.isEmpty()||b.codePointCount(0,b.length())>500){t.setError("请输入 1–500 个字符");return;}dialog.dismiss();act("post",0,b,parent,"");});}
    boolean logged(){if(site==null){serverDialog();return false;}if(token.isEmpty()){loginDialog();return false;}return true;}
    void act(String a,int id,String txt,int parent,String reason){if(!logged())return;String key=a+":"+id+":"+parent;if(!busy.add(key)){toast("正在提交，请稍候");return;}
        try{JSONObject p=new JSONObject().put("action",a);if(id>0)p.put("id",id);if(!txt.isEmpty())p.put("body",txt);if(parent>0)p.put("parent_id",parent);if(!reason.isEmpty())p.put("reason",reason);
            final int e=epoch;final ServerAddress s=site;final String t=token;net.execute(()->{try{query(s,t,"action",Collections.emptyMap(),p);
                runOnUiThread(()->{if(valid(e)){busy.remove(key);if(a.equals("block"))cache.evictAll();toast(a.equals("post")?"已发布":"已更新");if(a.equals("post"))go(new Route(parent>0?"thread":"feed",parent,1,""),parent>0);else if(a.equals("block"))go(new Route("feed",0,1,""),false);else load();}});}
                catch(Exception ex){runOnUiThread(()->{if(valid(e)){busy.remove(key);if(!expired(ex,t))toast(message(ex));}});}});
        }catch(Exception e){busy.remove(key);toast("无法提交。");}}
    void serverDialog(){final int seq=++openAttempt;EditText e=edit("https://你的站点域名",true);e.setInputType(android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_VARIATION_URI);if(site!=null)e.setText(site.origin);
        LinearLayout p=box(false);pad(p,18,6,18,4);p.addView(label("只连接你信任的服务器。会话按站点隔离；更换不会转发原站凭据。"));gap(p,12);p.addView(e);AlertDialog d=new AlertDialog.Builder(this).setTitle("连接频岸站点").setView(p).setPositiveButton("验证并连接",null).setNegativeButton("取消",null).show();
        d.getButton(-1).setOnClickListener(v->{try{ServerAddress next=ServerAddress.parse(e.getText().toString());d.getButton(-1).setEnabled(false);
            net.execute(()->{try{JSONObject j=query(next,"","capabilities",Collections.emptyMap(),null);if(j.optInt("api_version")!=1)throw new ApiError(400,"此站点不支持原生 API v1。");
                runOnUiThread(()->{if(dead||seq!=openAttempt||!d.isShowing())return;d.dismiss();authAttempt++;site=next;token=vault.load(site);user=null;history.clear();cache.evictAll();getPreferences(MODE_PRIVATE).edit().putString("origin",site.origin).apply();go(new Route("feed",0,1,""),false);warmUser();});}
                catch(Exception ex){runOnUiThread(()->{if(!dead&&d.isShowing()){d.getButton(-1).setEnabled(true);e.setError(message(ex));}});}});
          }catch(Exception ex){e.setError(message(ex));}});}
    void loginDialog(){if(site==null){serverDialog();return;}final ServerAddress s=site;final int seq=++authAttempt;
        EditText mail=edit("邮箱",true),pw=edit("密码",true);mail.setInputType(android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS);pw.setInputType(android.text.InputType.TYPE_CLASS_TEXT|android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD);pw.setSaveEnabled(false);
        LinearLayout p=box(false);pad(p,18,5,18,0);p.addView(label("登录服务器："+s.display));gap(p,10);p.addView(mail);gap(p,8);p.addView(pw);
        AlertDialog d=new AlertDialog.Builder(this).setTitle("登录你的频岸账号").setView(p).setPositiveButton("登录",null).setNegativeButton("取消",null).create();d.show();d.getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        d.getButton(-1).setOnClickListener(v->{String email=mail.getText().toString().trim();String password=pw.getText().toString();if(email.isEmpty()||password.isEmpty()){pw.setError("请输入邮箱和密码。");return;}d.getButton(-1).setEnabled(false);
            net.execute(()->{try{JSONObject pld=new JSONObject().put("email",email).put("password",password).put("device","频岸 Android");JSONObject r=query(s,"","login",Collections.emptyMap(),pld);String t=r.getString("token");JSONObject u=r.getJSONObject("user");
                runOnUiThread(()->{if(dead||seq!=authAttempt||!d.isShowing()||site!=s){revoke(s,t);return;}try{vault.save(s,t);token=t;user=u;cache.evictAll();pw.setText("");d.dismiss();toast("登录成功");load();}catch(Exception ex){revoke(s,t);d.getButton(-1).setEnabled(true);pw.setError("此设备无法安全保存会话。");}});
            }catch(Exception ex){runOnUiThread(()->{if(!dead&&d.isShowing()){d.getButton(-1).setEnabled(true);pw.setError(message(ex));}});}});
        });}
    void revoke(ServerAddress s,String t){if(dead)return;net.execute(()->{try{query(s,t,"logout",Collections.emptyMap(),new JSONObject());}catch(Exception ignored){}});}
    void logout(){new AlertDialog.Builder(this).setTitle("退出当前站点？").setMessage("将撤销此设备的站点会话。如果离线，仍会清除本机凭据。").setNegativeButton("取消",null).setPositiveButton("退出",(d,w)->{ServerAddress s=site;String t=token;
        vault.remove(s);token="";user=null;authAttempt++;cache.evictAll();go(new Route("feed",0,1,""),false);
        net.execute(()->{try{query(s,t,"logout",Collections.emptyMap(),new JSONObject());runOnUiThread(()->{if(!dead)toast("已退出。");});}catch(Exception ex){runOnUiThread(()->{if(!dead)toast("本地已退出；网络不可用，服务器令牌将在到期后失效。");});}});}).show();}
    void external(String p){try{startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(site.origin+"/?page="+p)));}catch(Exception e){toast("没有可用的系统浏览器。");}}
    void toast(String s){Toast.makeText(this,s,Toast.LENGTH_LONG).show();}
}
