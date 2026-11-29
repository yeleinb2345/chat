"""Install the exact APK on an explicitly chosen *disposable emulator*, test via native UI, audit real PHP reads/writes.

No real site, account, money, or device credential is used. Never wipes a device. If a copy already exists, use a fresh AVD.
"""
import argparse, hashlib, json, os, re, secrets, shutil, socket, sqlite3, subprocess, tempfile, time, urllib.request
from pathlib import Path
from xml.etree import ElementTree as ET

ANDROID = Path(__file__).resolve().parents[1]
SITE = ANDROID.parents[1]
PKG = "org.signalshore.studio"

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--adb",default="adb");p.add_argument("--serial",required=True);p.add_argument("--apk",required=True,type=Path);p.add_argument("--out",required=True,type=Path)
    a=p.parse_args()
    if not re.fullmatch(r"emulator-\d+",a.serial):p.error("Refusing to operate on a personal device: supply a dedicated emulator serial.")
    out=a.out.resolve();out.mkdir(parents=True,exist_ok=True)
    checks=[];evidence={"apk_sha256":hashlib.sha256(a.apk.read_bytes()).hexdigest(),"checks":checks}
    def adb(*args,raw=False):
        b=subprocess.check_output([a.adb,"-s",a.serial,*list(map(str,args))],stderr=subprocess.PIPE,timeout=60)
        return b if raw else b.decode("utf-8","replace").strip()
    def ok(name):checks.append(name);print("PASS",name,flush=True)
    if adb("shell","getprop","ro.kernel.qemu")!="1":raise RuntimeError("Device is not a disposable Android emulator.")
    if ("package:"+PKG) in adb("shell","pm","list","packages",PKG).splitlines():raise RuntimeError("Use an empty AVD with no existing installation of this package.")
    if adb("shell","getprop","sys.boot_completed")!="1":raise RuntimeError("Wait for emulator boot completion.")
    evidence.update(android_release=adb("shell","getprop","ro.build.version.release"),api=adb("shell","getprop","ro.build.version.sdk"),abi=adb("shell","getprop","ro.product.cpu.abi"),serial=a.serial)
    if "Success" not in adb("install",a.apk.resolve()):raise RuntimeError("APK installation failed.")
    ok("exact APK installed");evidence["installed_path"]=adb("shell","pm","path",PKG)
    def tree():
        adb("shell","uiautomator","dump","/sdcard/shore-smoke.xml")
        data=adb("shell","cat","/sdcard/shore-smoke.xml",raw=True);return list(ET.fromstring(data).iter("node"))
    def find(txt=None,idx=None,within=False,scroll=False):
        last=[];swipes=0
        for _ in range(8):
            last=tree()
            rows=[r for r in last if r.get("package")==PKG and ((r.get("class")=="android.widget.EditText") if idx is not None else (txt in r.get("text","") if within else r.get("text")==txt))]
            ix=idx or 0
            if len(rows)>ix:return rows[ix]
            if scroll and swipes<4:
                w,h=map(int,re.search(r"(\d+)x(\d+)",adb("shell","wm","size")).groups())
                adb("shell","input","swipe",w//2,int(h*.76),w//2,int(h*.32),400);swipes+=1
            time.sleep(.3)
        raise AssertionError(f"Did not find {txt if idx is None else 'input #'+str(idx)}; visible: "+str([r.get("text") for r in last if r.get("text") and r.get("password")!="true"])[:900])
    def touch(n):
        l,t,r,b=map(int,re.findall(r"\d+",n.get("bounds")));adb("shell","input","tap",(l+r)//2,(t+b)//2)
    def tap(s,**kw):touch(find(s,**kw));time.sleep(.2)
    def fill(idx,value):touch(find(idx=idx));adb("shell","input","text",value)
    def shot(name):
        f=out/(name+".png");f.write_bytes(adb("exec-out","screencap","-p",raw=True))
        if f.read_bytes()[:8]!=b"\x89PNG\r\n\x1a\n":raise RuntimeError("Missing device screenshot")
    php=[shutil.which("php")]
    if php[0] is None:raise RuntimeError("PHP CLI not found.")
    mods=set(subprocess.check_output(php+["-m"],text=True).lower().splitlines())
    for name in ("pdo_sqlite","openssl"):
        if name not in mods:php+=["-d","extension="+(str(Path(php[0]).parent/"ext"/("php_"+name+".dll")) if os.name=="nt" else name)]
    with tempfile.TemporaryDirectory(prefix="shore-emulator-site-") as temp:
        d=Path(temp);shutil.copytree(SITE/"app",d/"app");(d/"public").mkdir();shutil.copy2(SITE/"public/native.php",d/"public/native.php")
        with socket.socket() as sock:sock.bind(("127.0.0.1",0));port=sock.getsockname()[1]
        origin=f"http://127.0.0.1:{port}";pw=secrets.token_hex(12);env={**os.environ,"APP_DEMO":"1","APP_URL":origin,"SHORE_FIXTURE_PASSWORD":pw}
        fixture="""require $argv[1];$d=shore_db();shore_init($d);social_demo($d);ri_q($d,'INSERT INTO users(email,name,password_hash,verified,is_member,created_at) VALUES(?,?,?,1,1,?)',['android@example.org','Android QA',password_hash(getenv('SHORE_FIXTURE_PASSWORD'),PASSWORD_DEFAULT),time()]);$u=$d->lastInsertId();ri_q($d,'INSERT INTO member_orders(code,user_id,cents,status,created_at) VALUES(?,?,?,?,?)',['ANDROID-UI-001',$u,2900,'paid',time()]);"""
        subprocess.run(php+["-r",fixture,str(d/"app/boot.php")],check=True,env=env)
        srv=subprocess.Popen(php+["-S",f"127.0.0.1:{port}","-t",str(d/"public")],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
        try:
            for _ in range(60):
                try:
                    with urllib.request.urlopen(origin+"/native.php?op=capabilities",timeout=2):break
                except OSError:time.sleep(.1)
            adb("reverse","tcp:"+str(port),"tcp:"+str(port));adb("shell","input","keyevent","KEYCODE_WAKEUP");adb("shell","wm","dismiss-keyguard")
            adb("shell","am","start","-n",PKG+"/.MainActivity")
            find("先连到你的社区");shot("01-first-launch");ok("first launch: no site preset")
            tap("连接站点");fill(0,origin);tap("验证并连接");find("浪尖下面的富士山",within=True);shot("02-feed");ok("server capability check and native live timeline")
            tap("我的");tap("登录本站");fill(0,"android@example.org");fill(1,pw);tap("登录")
            find("永久会员已开通");find("ANDROID-UI-001",scroll=True);shot("03-orders");tap("刷新订单");find("ANDROID-UI-001",scroll=True);ok("native login, Android Keystore and own paid order refresh")
            tap("广场");tap("发布");fill(0,"ShoreDeviceCheck");tap("发布");find("ShoreDeviceCheck");ok("publish to disposable PHP site")
            tap("ShoreDeviceCheck");find("动态详情");tap("赞 0");find("已赞 1");tap("收藏");find("已收藏");ok("open thread, like, and bookmark")
            tap("回复 0");fill(0,"ShoreDeviceReply");tap("发布");find("ShoreDeviceReply",scroll=True);ok("native reply in thread")
            tap("广场");tap("收藏");find("ShoreDeviceCheck");ok("bookmarks timeline")
            tap("发现");fill(0,"ShoreDeviceCheck");tap("搜索");find("ShoreDeviceCheck");ok("native search")
            tap("通知");find("互动通知");ok("notifications")
            tap("我的");tap("退出当前站点",scroll=True);find("以访客身份浏览");ok("logout returns to guest")
        finally:
            adb("reverse","--remove","tcp:"+str(port));srv.terminate();srv.wait(timeout=8)
            (out/"device-smoke.json").write_text(json.dumps(evidence,ensure_ascii=False,indent=2)+"\n","utf-8")
if __name__=="__main__":main()
