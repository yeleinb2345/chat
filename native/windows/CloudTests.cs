// Isolated scripted transport: no DNS resolution, network traffic, repository or real token.
using System;using System.Net;using System.Net.Http;using System.Threading;using System.Threading.Tasks;using System.Collections.Generic;using System.Linq;using System.Text;
namespace Shore{
internal static class CloudTests{
 class Message{internal string method,url,body,auth;}
 class Mock:HttpMessageHandler{
  internal List<Message> Logs=new List<Message>();internal int Status=200;internal string Json="{}";
  protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage m,CancellationToken ct){Logs.Add(new Message{method=m.Method.Method,url=m.RequestUri.AbsoluteUri,auth=m.Headers.Authorization==null?"":m.Headers.Authorization.ToString(),body=m.Content==null?"":await m.Content.ReadAsStringAsync()});var r=new HttpResponseMessage((HttpStatusCode)Status){Content=new StringContent(Json,Encoding.UTF8,"application/json")};if(Status>=300&&Status<400)r.Headers.Location=new Uri("https://elsewhere.invalid/not-allowed");return r;}
 }
 static void Check(bool b,string n){if(!b)throw new Exception("cloud: "+n);Console.WriteLine("PASS cloud "+n);}
 static async Task<bool> Fails(Func<Task> f){try{await f();return false;}catch(Friendly){return true;}}
 static bool No(Action f){try{f();return false;}catch(Friendly){return true;}}
 internal static async Task Run(){
  const string repo="example/shore",placeholder="test-only-not-a-real-token";var m=new Mock();using(var g=new Cloud(m)){
   m.Json="{\"path\":\".github/workflows/native-build.yml\",\"state\":\"active\"}";var wf=await g.Check(repo,placeholder);Check(wf.S("state")=="active","workflow check response");
   m.Status=204;m.Json="";var payload=Cloud.Payload("main","all","https://example.org","adhoc","release");payload["ignored_secret"]="never-sent";payload.Obj("inputs")["bogus"]="never-sent";
   await g.Dispatch(repo,placeholder,payload);m.Status=200;m.Json="{\"workflow_runs\":[{\"id\":314,\"status\":\"completed\"}]}";Check((await g.Runs(repo,placeholder)).Rows("workflow_runs").Single().N("id")==314,"runs decoded");
   m.Json="{\"artifacts\":[{\"id\":21,\"expired\":false}]}";Check((await g.Artifacts(repo,314,placeholder)).Rows("artifacts").Single().N("id")==21,"artifacts decoded");
   string root="https://api.github.com/repos/example/shore/actions/";var exact=new[]{"workflows/native-build.yml","workflows/native-build.yml/dispatches","workflows/native-build.yml/runs?event=workflow_dispatch&per_page=20","runs/314/artifacts?per_page=100"};
   Check(m.Logs.Count==4&&m.Logs.Select((x,i)=>x.url==root+exact[i]&&x.method==(i==1?"POST":"GET")&&x.auth=="Bearer "+placeholder).All(x=>x),"four exact methods, targets and credential domain");
   var sent=J.Json().Deserialize<Dictionary<string,object>>(m.Logs[1].body);var ins=sent.Obj("inputs");Check(sent.Count==2&&sent.S("ref")=="main"&&ins.Count==4&&ins.S("platform")=="all"&&ins.S("server_url")=="https://example.org"&&ins.S("ios_sign")=="adhoc"&&ins.S("android_sign")=="release"&&!m.Logs[1].body.Contains(placeholder)&&!m.Logs[1].body.Contains("never-sent"),"allowlisted inputs; no credentials or extra fields in workflow");
   m.Status=302;m.Json="";int before=m.Logs.Count;Check(await Fails(()=>g.Runs(repo,placeholder))&&m.Logs.Count==before+1&&m.Logs.Last().url.StartsWith(root),"redirect rejected; no follow-up to external host");
   foreach(int status in new[]{401,403,404,422,503}){m.Status=status;Check(await Fails(()=>g.Check(repo,placeholder)),"reports HTTP "+status);}
   before=m.Logs.Count;Check(await Fails(()=>g.Dispatch(repo,"",payload))&&m.Logs.Count==before,"empty token: dispatch not sent");
   var bad=J.R("ref","main","inputs",J.R("platform","windows","server_url","","ios_sign","unsigned","android_sign","test"));Check(await Fails(()=>g.Dispatch(repo,placeholder,bad))&&m.Logs.Count==before,"empty server: dispatch not sent");
   m.Status=204;m.Json="";var explicitBlank=Cloud.Payload("main","all","","adhoc","release",true);await g.Dispatch(repo,placeholder,explicitBlank,true);var env=J.Json().Deserialize<Dictionary<string,object>>(m.Logs.Last().body);var fields=env.Obj("inputs");Check(fields.Count==4&&fields.ContainsKey("server_url")&&fields.S("server_url")==""&&fields.S("ios_sign")=="adhoc"&&fields.S("android_sign")=="release"&&m.Logs.Last().method=="POST","explicit no-preset dispatch sends empty server_url and no secrets");
   Check(No(()=>Cloud.Payload("main","all","", "unsigned","test",false))&&No(()=>Cloud.Payload("main","all","http://not-public.example","unsigned","test",false))&&No(()=>Cloud.Payload("main","all","https://example.org","unsigned","test",true)),"blank requires explicit opt-in; invalid input never silently blanked");
   before=m.Logs.Count;Check(await Fails(()=>g.Dispatch(repo,"",explicitBlank,true))&&m.Logs.Count==before,"explicit blank still requires GitHub token");
   Check(new[]{"http://127.0.0.1:8800","http://example.org","https://localhost","https://10.0.1.2","https://169.254.1.1","https://[::1]","https://[fc00::1]","https://192.168.50.2","https://printer.local","https://host","https://example.org/secret"}.All(x=>No(()=>J.CloudServer(x))),"public HTTPS checks reject local/private/invalid roots");
   Check(No(()=>Cloud.Payload("main","ios","https://example.org","developer-secret","test"))&&No(()=>Cloud.Payload("main","android","https://example.org","unsigned","private-key")),"signed modes allowlisted");
   Check(Cloud.Web(repo,314,21)=="https://github.com/example/shore/actions/runs/314/artifacts/21"&&No(()=>Cloud.Web("attacker.invalid/a/b",1,2)),"hardcoded official artifact link");
  }
  using(var h=Wire.Handler())Check(!h.AllowAutoRedirect&&!h.UseCookies&&!h.UseDefaultCredentials,"production HTTP handler has no redirects, shared cookies or default credentials");
  var m2=new Mock();m2.Json="{\"ok\":true,\"data\":{\"posts\":[]}}";using(var w=new Wire(J.Server("https://community.example.org"),false,m2)){await w.Call("native.php?op=feed","site-fixture",null);Check(m2.Logs.Single().auth=="Bearer site-fixture"&&m2.Logs.Single().url=="https://community.example.org/native.php?op=feed","separate site authorization");Check(await Fails(()=>w.Call("https://api.github.com/repos/example/shore","site-fixture",null))&&m2.Logs.Count==1,"cross-origin rejected before sending");}
 }
}}
