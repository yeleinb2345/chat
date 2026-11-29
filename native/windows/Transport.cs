using System;using System.IO;using System.Net;using System.Net.Http;using System.Net.Http.Headers;using System.Text;using System.Linq;using System.Collections.Generic;using System.Text.RegularExpressions;using System.Threading.Tasks;using System.Web.Script.Serialization;
namespace Shore {
using Row=Dictionary<string,object>;
internal class Friendly:Exception{public Friendly(string m):base(m){}}
internal static class J{
 internal static Row R(params object[] v){var r=new Row();for(int i=0;i<v.Length;i+=2)r[(string)v[i]]=v[i+1];return r;}
 internal static Row Obj(this Row r,string k){object v;return r!=null&&r.TryGetValue(k,out v)&&v is Row?(Row)v:new Row();}
 internal static string S(this Row r,string k){object v;return r!=null&&r.TryGetValue(k,out v)&&v!=null?Convert.ToString(v):"";}
 internal static bool B(this Row r,string k){var s=r.S(k);return s=="1"||s.Equals("true",StringComparison.OrdinalIgnoreCase);}
 internal static long N(this Row r,string k){long n;return Int64.TryParse(r.S(k),out n)?n:0;}
 internal static IEnumerable<Row> Rows(this Row r,string k){object v;return r!=null&&r.TryGetValue(k,out v)&&v is System.Collections.IEnumerable?((System.Collections.IEnumerable)v).OfType<Row>():Enumerable.Empty<Row>();}
 internal static Uri Server(string s){Uri u;if(s==null||s.Length>240||s.IndexOfAny(new[]{'\\','?','#','@'})>=0||!Uri.TryCreate(s.Trim(),UriKind.Absolute,out u)||!String.IsNullOrEmpty(u.UserInfo)||u.AbsolutePath!="/"||u.HostNameType==UriHostNameType.Unknown)throw new Friendly("请输入服务器根地址，不带路径、查询或凭据。");bool loop=u.Host.Equals("localhost",StringComparison.OrdinalIgnoreCase)||u.Host=="127.0.0.1"||u.Host=="[::1]";if(u.Scheme!="https"&&!(u.Scheme=="http"&&loop))throw new Friendly("远程站点必须使用 HTTPS；只有本机回环可用 HTTP。");return new Uri(u.GetLeftPart(UriPartial.Authority)+"/");}
 internal static bool GlobalAddress(IPAddress ip){byte[] b=ip.GetAddressBytes();if(b.Length==4){int a=b[0],v=b[1],w=b[2];return !(a==0||a==10||a==127||a>=224||(a==100&&v>=64&&v<=127)||(a==169&&v==254)||(a==172&&v>=16&&v<=31)||(a==192&&(v==168||v==0||(v==88&&w==99)))||(a==198&&(v==18||v==19||(v==51&&w==100)))||(a==203&&v==0&&w==113));}
  return b.Length==16&&(b[0]&0xe0)==0x20&&!(b[0]==0x20&&b[1]==0x02)&&!(b[0]==0x20&&b[1]==0x01&&(b[2]<=1||(b[2]==0x0d&&b[3]==0xb8)))&&!(b[0]==0x3f&&b[1]==0xff);}
 internal static Uri CloudServer(string s){Uri u=Server(s);string h=u.DnsSafeHost.TrimEnd('.').ToLowerInvariant();IPAddress ip;if(u.Scheme!="https"||u.IsLoopback)throw new Friendly("云构建的服务器必须为可公开访问的 HTTPS 地址。");
  if(IPAddress.TryParse(h,out ip)){if(!GlobalAddress(ip))throw new Friendly("云构建不能预置本机、内网或保留地址。");}
  else if(!h.Contains(".")||new[]{"localhost","local","lan","internal","home","test","example","invalid","onion"}.Any(x=>h==x||h.EndsWith("."+x)))throw new Friendly("请填写公开 DNS 域名或公网 IP，不能使用局域网名称。");
  return u;}
 internal static async Task CheckPublicDns(Uri u){var host=u.DnsSafeHost;IPAddress raw;if(IPAddress.TryParse(host,out raw)){if(!GlobalAddress(raw))throw new Friendly("服务器不是公网地址。");return;}
  try{var lookup=Dns.GetHostAddressesAsync(host);if(lookup!=await Task.WhenAny(lookup,Task.Delay(6000)))throw new Friendly("域名查询超时，尚未提交构建。");var ips=await lookup;if(ips.Length==0||ips.Any(a=>!GlobalAddress(a)))throw new Friendly("服务器域名包含非公网地址，尚未提交。");}catch(System.Net.Sockets.SocketException){throw new Friendly("无法解析公网服务器域名，尚未提交。");}}
 internal static string Repo(string s){string v=(s??"").Trim();if(!Regex.IsMatch(v,@"\A[A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?/[A-Za-z0-9_.-]{1,100}\z")||v.Split('/')[1]=="."||v.Split('/')[1]=="..")throw new Friendly("仓库格式应为 owner/repository，不能是网址或路径。");return v;}
 internal static string Ref(string s){s=(s??"").Trim();if(!Regex.IsMatch(s,@"\A[A-Za-z0-9][A-Za-z0-9._/-]{0,127}\z")||s.Contains("..")||s.Contains("//")||s.EndsWith("/")||s.EndsWith(".")||s.EndsWith(".lock"))throw new Friendly("请输入有效分支或标签，例如 main、release/1.0。");return s;}
 internal static bool Platform(string p){return new[]{"windows","android","ios","all"}.Contains(p);}
 internal static string Safe(string s,int n){return new string((s??"").Where(c=>!Char.IsControl(c)||c=='\n'||c=='\r'||c=='\t').Take(n).ToArray());}
 internal static JavaScriptSerializer Json(){return new JavaScriptSerializer{MaxJsonLength=2000000,RecursionLimit=40};}
}
internal sealed class Wire:IDisposable{
 internal static long SentCount;readonly HttpClient client;readonly Uri origin;readonly bool git;
 internal Wire(Uri root,bool github):this(root,github,null){}
 internal Wire(Uri root,bool github,HttpMessageHandler test){origin=root;git=github;if(git&&(root.AbsoluteUri!="https://api.github.com/"))throw new Friendly("GitHub 凭据只能发送至 GitHub API。");client=new HttpClient(test??(HttpMessageHandler)Handler()){Timeout=TimeSpan.FromSeconds(22),MaxResponseContentBufferSize=2000000};}
 internal static HttpClientHandler Handler(){return new HttpClientHandler{AllowAutoRedirect=false,UseCookies=false,UseDefaultCredentials=false,AutomaticDecompression=DecompressionMethods.GZip|DecompressionMethods.Deflate};}
 internal async Task<Row> Call(string relative,string token,Row body){
   Uri uri=new Uri(origin,relative);
   if(uri.GetLeftPart(UriPartial.Authority)!=origin.GetLeftPart(UriPartial.Authority)||(git? !uri.AbsolutePath.StartsWith("/repos/",StringComparison.Ordinal):uri.AbsolutePath!="/native.php"))throw new Friendly("未向非预期地址发送请求。");
   using(var req=new HttpRequestMessage(body==null?HttpMethod.Get:HttpMethod.Post,uri)){
    req.Headers.UserAgent.ParseAdd("SignalShore-Windows/1.0");req.Headers.Accept.ParseAdd(git?"application/vnd.github+json":"application/json");if(git)req.Headers.Add("X-GitHub-Api-Version","2022-11-28");
    if(!String.IsNullOrEmpty(token)){if(token.Length>512||token.Any(Char.IsWhiteSpace)||token.Any(Char.IsControl))throw new Friendly("令牌格式无效。");req.Headers.Authorization=new AuthenticationHeaderValue("Bearer",token);}
    if(body!=null)req.Content=new StringContent(J.Json().Serialize(body),Encoding.UTF8,"application/json");
    try{System.Threading.Interlocked.Increment(ref SentCount);using(var res=await client.SendAsync(req)){int n=(int)res.StatusCode;if(n>=300&&n<400)throw new Friendly("请求被重定向；为保护凭据，已停止。");
      string str=await res.Content.ReadAsStringAsync();Row parsed=null;if(str.TrimStart().StartsWith("{"))try{parsed=J.Json().Deserialize<Row>(str);}catch(ArgumentException){}catch(InvalidOperationException){}
      if(git){if(n==404)throw new Friendly("GitHub 未找到资源：确认仓库、默认分支中的 native-build.yml 和令牌权限。");if(n==401||n==403)throw new Friendly("GitHub 拒绝授权；仅为目标仓库授予 Actions 权限，检查令牌有效期或限额。");if(!res.IsSuccessStatusCode)throw new Friendly("GitHub 请求失败（HTTP "+n+"）；检查分支、工作流输入和配额。");return parsed??new Row();}
      if(!res.IsSuccessStatusCode||parsed==null||!parsed.B("ok")){string why=parsed==null?"":J.Safe(parsed.Obj("error").S("message"),180);throw new Friendly(String.IsNullOrEmpty(why)?"站点未返回兼容的响应（HTTP "+n+"）。":why);}
      return parsed.Obj("data");
    }}catch(HttpRequestException){throw new Friendly("无法连接服务。请检查地址、网络和 HTTPS 证书。");}catch(TaskCanceledException){throw new Friendly("等待服务超时，请稍后重试。");}
   }
 }
 internal async Task<byte[]> Photo(long id,string token){
   if(git||id<=0)throw new Friendly("图片编号无效。");using(var req=new HttpRequestMessage(HttpMethod.Get,new Uri(origin,"native.php?op=media&id="+id))){
    req.Headers.UserAgent.ParseAdd("SignalShore-Windows/1.0");if(!String.IsNullOrEmpty(token))req.Headers.Authorization=new AuthenticationHeaderValue("Bearer",token);
    System.Threading.Interlocked.Increment(ref SentCount);using(var res=await client.SendAsync(req)){if(!res.IsSuccessStatusCode||res.Content.Headers.ContentType==null||res.Content.Headers.ContentType.MediaType!="image/jpeg")throw new Friendly("图片不可用。");
     byte[] b=await res.Content.ReadAsByteArrayAsync();if(!SmallJpeg(b))throw new Friendly("该图超出预览限制。");return b;}
   }
 }
 internal static bool SmallJpeg(byte[] a){if(a==null||a.Length<12||a.Length>2000000||a[0]!=255||a[1]!=216)return false;
  int i=2;while(i+4<a.Length){if(a[i++]!=255)return false;while(i<a.Length&&a[i]==255)i++;if(i+2>=a.Length)return false;int m=a[i++];if(m==217||m==218)return false;int n=a[i]*256+a[i+1];if(n<2||n>a.Length-i)return false;
   if(m==192||m==193||m==194){if(n<8)return false;int h=a[i+3]*256+a[i+4],w=a[i+5]*256+a[i+6];return w>0&&h>0&&w<=2500&&h<=2500&&w*h<=4500000;}i+=n;}return false;}
 public void Dispose(){client.Dispose();}
}
internal sealed class Site:IDisposable{
 internal readonly Uri Root;readonly Wire wire;string access="";internal Row Me=new Row();internal bool Signed{get{return access.Length>0;}}
 internal Site(Uri u){Root=u;wire=new Wire(u,false);}
 internal Task<Row> Read(string op,string query=""){return wire.Call("native.php?op="+Uri.EscapeDataString(op)+query,access,null);}
 internal Task<byte[]> Photo(long id){return wire.Photo(id,access);}
 internal async Task Login(string email,string password){var d=await wire.Call("native.php?op=login","",J.R("email",email,"password",password,"device","Windows · 频岸"));var t=d.S("token");if(t.Length<8||t.Length>512||t.Any(Char.IsWhiteSpace))throw new Friendly("登录响应无效。");access=t;Me=d.Obj("user");}
 internal async Task Logout(){try{await wire.Call("native.php?op=logout",access,J.R());}finally{Forget();}}
 internal void Forget(){access="";Me=new Row();}
 internal Task<Row> Act(Row r){if(!Signed)throw new Friendly("请先登录频岸账户。");return wire.Call("native.php?op=action",access,r);}
 public void Dispose(){Forget();wire.Dispose();}
}
internal sealed class Cloud:IDisposable{
 readonly Wire wire;internal Cloud():this(null){} internal Cloud(HttpMessageHandler test){wire=new Wire(new Uri("https://api.github.com/"),true,test);}internal const string Workflow="native-build.yml";
 internal string Root(string repo){return "/repos/"+J.Repo(repo)+"/actions/";}
 internal Task<Row> Check(string repo,string token){return wire.Call(Root(repo)+"workflows/"+Workflow,token,null);}
 internal Task<Row> Runs(string repo,string token){return wire.Call(Root(repo)+"workflows/"+Workflow+"/runs?event=workflow_dispatch&per_page=20",token,null);}
 internal static Row Payload(string rf,string platform,string server,string ios="unsigned",string android="test",bool noPreset=false){if(!(ios=="unsigned"||ios=="adhoc")||!(android=="test"||android=="release"))throw new Friendly("签名模式无效。");if(!J.Platform(platform))throw new Friendly("平台不在可用范围。");if(noPreset&&server!="")throw new Friendly("不预填与指定地址不能同时提交。");string u=noPreset?"":J.CloudServer(server).GetLeftPart(UriPartial.Authority);return J.R("ref",J.Ref(rf),"inputs",J.R("platform",platform,"server_url",u,"ios_sign",ios,"android_sign",android));}
 internal Task<Row> Dispatch(string repo,string token,Row payload,bool noPreset=false){if(String.IsNullOrWhiteSpace(token))throw new Friendly("先输入仅授权此仓库的 GitHub 令牌。");var i=payload.Obj("inputs");var safe=Payload(payload.S("ref"),i.S("platform"),i.S("server_url"),i.S("ios_sign"),i.S("android_sign"),noPreset);return wire.Call(Root(repo)+"workflows/"+Workflow+"/dispatches",token,safe);}
 internal Task<Row> Artifacts(string repo,long run,string token){if(run<=0)throw new Friendly("请先选择构建。");return wire.Call(Root(repo)+"runs/"+run+"/artifacts?per_page=100",token,null);}
 internal static string Web(string repo,long run,long artifact){if(run<=0||artifact<0)throw new Friendly("无效的构建编号。");return "https://github.com/"+J.Repo(repo)+"/actions/runs/"+run+(artifact==0?"":"/artifacts/"+artifact);}
 public void Dispose(){wire.Dispose();}
}
}