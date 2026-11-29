"""Offline host-JVM check of the APK's real Java transport and the real PHP native v1 API."""
import argparse,http.server,os,secrets,shutil,socket,subprocess,tempfile,threading,time,urllib.request
from pathlib import Path
ANDROID=Path(__file__).resolve().parents[1];SITE=ANDROID.parents[1]
def main():
    p=argparse.ArgumentParser();p.add_argument("--jdk",type=Path,default=os.environ.get("JAVA_HOME"));a=p.parse_args();b=a.jdk/"bin";ext=".exe" if os.name=="nt" else ""
    php=[shutil.which("php")];mods=set(subprocess.check_output(php+["-m"],text=True).lower().splitlines())
    for name in ("pdo_sqlite","openssl"):
        if name not in mods:php+=["-d","extension="+(str(Path(php[0]).parent/"ext"/("php_"+name+".dll")) if os.name=="nt" else name)]
    with tempfile.TemporaryDirectory(prefix="shore-android-transport-") as t:
        d=Path(t);shutil.copytree(SITE/"app",d/"app");(d/"public").mkdir();shutil.copy2(SITE/"public/native.php",d/"public/native.php");classes=d/"classes";classes.mkdir()
        cmd=[str(b/("javac"+ext)),"-encoding","UTF-8","-d",str(classes)]+[str(ANDROID/"src/org/signalshore/studio"/(n+".java")) for n in ("Wire","ServerAddress")]+[str(ANDROID/"tests/NativeTransportCheck.java")]
        subprocess.run(cmd,check=True)
        with socket.socket() as s:s.bind(("127.0.0.1",0));port=s.getsockname()[1]
        root=f"http://127.0.0.1:{port}";env={**os.environ,"APP_DEMO":"1","APP_URL":root,"SHORE_FIXTURE_PASSWORD":secrets.token_hex(20)}
        fixture="""require $argv[1];$db=shore_db();shore_init($db);social_demo($db);ri_q($db,'INSERT INTO users(email,name,password_hash,verified,is_member,created_at) VALUES(?,?,?,1,1,?)',['android@example.org','Android 测试',password_hash(getenv('SHORE_FIXTURE_PASSWORD'),PASSWORD_DEFAULT),time()]);"""
        fixture+="""$u=$db->lastInsertId();ri_q($db,'INSERT INTO member_orders(code,user_id,cents,status,created_at) VALUES(?,?,?,?,?)',['ANDROID-FIXTURE-001',$u,2900,'paid',time()]);ri_q($db,'INSERT INTO member_orders(code,user_id,cents,status,created_at) VALUES(?,?,?,?,?)',['OTHER-FIXTURE-001',1,2900,'paid',time()]);"""
        subprocess.run(php+["-r",fixture,str(d/"app/boot.php")],env=env,check=True)
        class Redirect(http.server.BaseHTTPRequestHandler):
            def do_GET(self):self.send_response(302);self.send_header("Location",root+"/native.php?op=feed");self.end_headers()
            def log_message(self,*args):pass
        red=http.server.ThreadingHTTPServer(("127.0.0.1",0),Redirect);threading.Thread(target=red.serve_forever,daemon=True).start()
        srv=subprocess.Popen(php+["-S",f"127.0.0.1:{port}","-t",str(d/"public")],env=env,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
        try:
            for i in range(80):
                try:
                    with urllib.request.urlopen(root+"/native.php?op=capabilities",timeout=2):break
                except OSError:time.sleep(.05)
            subprocess.run([str(b/("java"+ext)),"-cp",str(classes),"org.signalshore.studio.NativeTransportCheck",root,f"http://127.0.0.1:{red.server_address[1]}"],env=env,check=True)
        finally:srv.terminate();srv.wait(timeout=8);red.shutdown();red.server_close()
if __name__=="__main__":main()
