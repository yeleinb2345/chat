"""Build a real native Android APK with the stock SDK. No Gradle/Maven network resolution."""
import argparse,hashlib,json,os,re,secrets,shutil,subprocess,tempfile,urllib.parse,zipfile
from pathlib import Path
from xml.etree import ElementTree as ET

ROOT=Path(__file__).resolve().parent
WIN=os.name=="nt"
def exe(base,name):return base/(name+(".exe" if WIN else ""))
def sha(p):
    h=hashlib.sha256()
    with Path(p).open("rb") as f:
        for b in iter(lambda:f.read(1048576),b""):h.update(b)
    return h.hexdigest()
def canonical_site(site):
    if not site:return ""
    u=urllib.parse.urlsplit(site.strip())
    if not u.hostname or u.username is not None or u.password is not None or u.path not in ("","/") or u.query or u.fragment or "\\" in site or any(c.isspace() for c in site):
        raise ValueError("Use only a HTTPS site origin (no path, query or credentials).")
    if u.scheme!="https" and not (u.scheme=="http" and u.hostname in ("localhost","127.0.0.1")):raise ValueError("Cleartext sites are limited to loopback.")
    if not re.fullmatch(r"[a-zA-Z0-9.:-]+",u.hostname) or u.hostname.endswith("."):raise ValueError("Use an ASCII hostname (IDNA / punycode if needed).")
    port=u.port
    if port==0:raise ValueError("Invalid port")
    return u.scheme+"://"+("["+u.hostname+"]" if ":" in u.hostname else u.hostname)+(":"+str(port) if port and (u.scheme,port) not in (("https",443),("http",80)) else "")
def run(cmd,env=None,quiet=False):
    p=subprocess.run([str(x) for x in cmd],env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,encoding="utf-8",errors="replace")
    if p.returncode:raise RuntimeError("Build step failed: "+Path(str(cmd[0])).name+"\n"+p.stdout)
    if not quiet and p.stdout.strip():print(p.stdout.rstrip())
    return p.stdout
def zip_tree(root,to):
    with zipfile.ZipFile(to,"w",compression=zipfile.ZIP_DEFLATED) as z:
        for p in sorted(root.rglob("*.class")):
            zi=zipfile.ZipInfo(p.relative_to(root).as_posix(),(2020,1,1,0,0,0));zi.compress_type=zipfile.ZIP_DEFLATED;z.writestr(zi,p.read_bytes())
def main():
    ap=argparse.ArgumentParser(description=__doc__);ap.add_argument("--out",required=True,type=Path)
    ap.add_argument("--sdk",default=os.environ.get("ANDROID_SDK_ROOT") or os.environ.get("ANDROID_HOME") or (str(Path(os.environ.get("LOCALAPPDATA",""))/"Android/Sdk") if WIN else ""))
    ap.add_argument("--jdk",default=os.environ.get("JAVA_HOME") or "");ap.add_argument("--site",default="");ap.add_argument("--name",default="频岸 Studio")
    ap.add_argument("--keystore",type=Path,help="Explicit owned release keystore. Otherwise use a fresh independent test signer.")
    ap.add_argument("--alias",default="shore");a=ap.parse_args();a.out=a.out.resolve();a.out.mkdir(parents=True,exist_ok=True)
    jdk=Path(a.jdk).resolve() if a.jdk else (Path(shutil.which("javac")).resolve().parents[1] if shutil.which("javac") else Path(""))
    jb=jdk/"bin";java,javac,keytool=(exe(jb,k) for k in ("java","javac","keytool"))
    if not javac.is_file():ap.error("Supply --jdk or JAVA_HOME pointing to JDK 17+.")
    version=run([java,"-version"],quiet=True);m=re.search(r'version "(\d+)',version)
    if not m or int(m[1])<17:ap.error("JDK 17+ required; do not use an old system JRE.")
    sdk=Path(a.sdk).resolve();bt=sdk/"build-tools/35.0.0";platform=sdk/"platforms/android-35/android.jar"
    if not all(x.is_file() for x in (platform,exe(bt,"aapt2"),exe(bt,"zipalign"),bt/"lib/d8.jar",bt/"lib/apksigner.jar")):ap.error("Install platforms;android-35 and build-tools;35.0.0 using Android SDK Manager.")
    site=canonical_site(a.site)
    if not 1<=len(a.name.strip())<=40 or any(ord(c)<32 or c in "\\'@?%" for c in a.name):ap.error("Use a plain app display name (1–40 characters).")
    with tempfile.TemporaryDirectory(prefix="shore-native-android-") as temp:
        tmp=Path(temp);res=tmp/"res";shutil.copytree(ROOT/"res",res);val=res/"values/values.xml";tree=ET.parse(val)
        tree.find(".//string[@name='initial_site']").text=site;tree.find(".//string[@name='app_name']").text=a.name.strip();tree.write(val,"utf-8",xml_declaration=True)
        gen=tmp/"generated";classes=tmp/"classes";dex=tmp/"dex"
        for p in (gen,classes,dex):p.mkdir()
        run([exe(bt,"aapt2"),"compile","--dir",res,"-o",tmp/"compiled.zip"])
        resapk=tmp/"unsigned.apk"
        run([exe(bt,"aapt2"),"link","-I",platform,"--manifest",ROOT/"AndroidManifest.xml","--java",gen,"--min-sdk-version","26","--target-sdk-version","35","-o",resapk,tmp/"compiled.zip"])
        run([javac,"-encoding","UTF-8","-source","8","-target","8","-bootclasspath",os.pathsep.join(map(str,(platform,bt/"core-lambda-stubs.jar"))),"-d",classes,*sorted((ROOT/"src").rglob("*.java")),*sorted(gen.rglob("*.java"))])
        jar=tmp/"native.jar";zip_tree(classes,jar)
        run([java,"-cp",bt/"lib/d8.jar","com.android.tools.r8.D8","--release","--min-api","26","--lib",platform,"--output",dex,jar])
        with zipfile.ZipFile(resapk,"a") as z:
            info=zipfile.ZipInfo("classes.dex",(2020,1,1,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED;z.writestr(info,(dex/"classes.dex").read_bytes())
        aligned=tmp/"aligned.apk";run([exe(bt,"zipalign"),"-f","4",resapk,aligned])
        env=dict(os.environ);ks=a.keystore
        if ks:
            ks=ks.expanduser().resolve()
            if not ks.is_file() or not env.get("SHORE_SIGN_STOREPASS"):ap.error("Explicit keystore and SHORE_SIGN_STOREPASS are required for a private release signing identity.")
            env.setdefault("SHORE_SIGN_KEYPASS",env["SHORE_SIGN_STOREPASS"])
        else:
            ks=tmp/"ephemeral-test.p12";pw=secrets.token_urlsafe(36);env.update(SHORE_SIGN_STOREPASS=pw,SHORE_SIGN_KEYPASS=pw)
            run([keytool,"-genkeypair","-storetype","PKCS12","-keystore",ks,"-storepass:env","SHORE_SIGN_STOREPASS","-keypass:env","SHORE_SIGN_KEYPASS","-alias",a.alias,"-keyalg","RSA","-keysize","3072","-sigalg","SHA256withRSA","-validity","3650","-dname","CN=Signal Shore Test Signing, OU=Local native build"],env,quiet=True)
        signer=[java,"-jar",bt/"lib/apksigner.jar"];final=tmp/"signed.apk"
        run(signer+["sign","--ks",ks,"--ks-key-alias",a.alias,"--ks-pass","env:SHORE_SIGN_STOREPASS","--key-pass","env:SHORE_SIGN_KEYPASS","--v1-signing-enabled","false","--v2-signing-enabled","true","--v3-signing-enabled","true","--v4-signing-enabled","false","--out",final,aligned],env)
        report=run(signer+["verify","--min-sdk-version","26","--verbose","--print-certs",final],quiet=True)
        run([exe(bt,"zipalign"),"-c","4",final]);dump=run([exe(bt,"aapt2"),"dump","badging",final],quiet=True)
        fingerprint=re.search(r"certificate SHA-256 digest: ([A-Fa-f0-9]+)",report)
        if not fingerprint or not all(x in dump for x in ("org.signalshore.studio","targetSdkVersion:'35'","MainActivity")) or not re.search(r"(?im)^(?:minSdkVersion|sdkVersion):'26'",dump):raise RuntimeError("Package verification failed:\n"+report[:1100]+"\n"+dump[:1200])
        with zipfile.ZipFile(final) as z:
            data=z.read("classes.dex")
            if not data.startswith(b"dex\n") or b"Landroid/webkit/WebView;" in data:raise RuntimeError("Unexpected runtime payload")
            if any(n.endswith((".p12",".jks",".html",".pem",".keystore")) for n in z.namelist()):raise RuntimeError("Unexpected embedded file")
        dest=a.out/"SignalShore-Android.apk";shutil.copyfile(final,dest)
        proof={"artifact":dest.name,"package":"org.signalshore.studio","version":"1.0.1","min_sdk":26,"target_sdk":35,"site_preset":site or None,"native_activity":"org.signalshore.studio.MainActivity","uses_webview":False,"bytes":dest.stat().st_size,"sha256":sha(dest),"signer_certificate_sha256":fingerprint[1],"signing_kind":"provided" if a.keystore else "ephemeral-test","signature_verification":report.strip().splitlines(),"aligned_4":True,"build_tools":"35.0.0","java":version.splitlines()[0]}
        (a.out/"verification.json").write_text(json.dumps(proof,indent=2,ensure_ascii=False)+"\n","utf-8")
        print(str(dest));print("SHA-256",proof["sha256"]);print("Signer SHA-256",fingerprint[1])
if __name__=="__main__":main()
