using System;using System.IO;using System.Net;using System.Drawing;using System.Windows.Forms;using System.Threading.Tasks;using System.Linq;using System.Reflection;
[assembly:AssemblyTitle("频岸 · Signal Shore")][assembly:AssemblyProduct("Signal Shore Native")][assembly:AssemblyVersion("1.0.0.0")][assembly:AssemblyFileVersion("1.0.0.0")]
namespace Shore{
internal static class Program{
 static string Config{get{return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"SignalShore","server.txt");}}
 internal static void SaveServer(Uri u){Directory.CreateDirectory(Path.GetDirectoryName(Config));File.WriteAllText(Config,u.GetLeftPart(UriPartial.Authority));}
 static string LoadServer(){try{if(File.Exists(Config)&&new FileInfo(Config).Length<400)return J.Server(File.ReadAllText(Config)).GetLeftPart(UriPartial.Authority);}catch{}return DefaultServer.Value;}
 static Button FindButton(Control root,string text){foreach(Control c in root.Controls){var b=c as Button;if(b!=null&&b.Text==text)return b;var inner=FindButton(c,text);if(inner!=null)return inner;}return null;}
 static void Check(bool b){if(!b)throw new Exception("self-test");}
 static void Reject(Action f){bool ok=false;try{f();}catch(Friendly){ok=true;}Check(ok);}
 [STAThread] static int Main(string[] args){ServicePointManager.SecurityProtocol=SecurityProtocolType.Tls12;Application.EnableVisualStyles();Application.SetCompatibleTextRenderingDefault(false);
  try{if(args.Length==1&&args[0]=="--smoke-blank"){Check(DefaultServer.Value=="");using(var w=new MainWindow(DefaultServer.Value,true)){w.ShowInTaskbar=false;w.StartPosition=FormStartPosition.Manual;w.Location=new Point(-20000,-20000);w.Show();Application.DoEvents();Check(w.WaitingForSite&&w.site==null&&w.Posts.Items.Count==0&&w.CloudBox!=null&&Wire.SentCount==0);FindButton(w,"云端打包").PerformClick();Application.DoEvents();Check(w.CloudBox.Visible&&Wire.SentCount==0&&w.site==null);w.Close();}return 0;}
   if(args.Length==2&&args[0]=="--smoke-preset"){Check(J.Server(DefaultServer.Value)==J.Server(args[1]));using(var w=new MainWindow(DefaultServer.Value,false)){Check(w.site!=null&&w.site.Root==J.Server(args[1])&&Wire.SentCount==0);}return 0;}
   if(args.Length==1&&args[0]=="--smoke-ui"){
    Check(Cloud.Web("studio/example",7,9)=="https://github.com/studio/example/actions/runs/7/artifacts/9");Reject(()=>Cloud.Web("evil.example/a/b",9,2));Reject(()=>Cloud.Payload("main","free","https://example.org"));Reject(()=>J.Server("http://outside.invalid"));Reject(()=>J.Server("https://example.org/collect"));Reject(()=>J.Server("https://a@b.invalid"));Reject(()=>J.Ref("../x"));Reject(()=>new Wire(new Uri("https://example.org/"),true));
    var p=Cloud.Payload("feature/test","android","https://example.org");Check(p.Count==2&&p.Obj("inputs").Count==4&&p.Obj("inputs").S("server_url")=="https://example.org");using(var w=new MainWindow("http://127.0.0.1:8800",false)){w.ShowInTaskbar=false;w.StartPosition=FormStartPosition.Manual;w.Location=new Point(-20000,-20000);w.Show();Application.DoEvents();Check(w.IsHandleCreated&&w.Posts.IsHandleCreated&&w.CloudBox!=null&&w.Details.Multiline);w.Close();}return 0;}
   if(args.Length==2&&args[0]=="--probe"){using(var s=new Site(J.Server(args[1]))){return Probe(s).GetAwaiter().GetResult();}}
   if(args.Length!=0)return 64;Application.Run(new MainWindow(LoadServer()));return 0;
  }catch(Exception){return 3;}}
 static async Task<int> Probe(Site s){var c=await s.Read("capabilities");Check(c.N("api_version")==1);var d=await s.Read("feed","&pg=1");Check(d.ContainsKey("posts"));return 0;}
}
}