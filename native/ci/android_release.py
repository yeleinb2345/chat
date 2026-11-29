"""Build using an explicitly provided release identity; never store it in the checkout or artifact."""
import base64, os, pathlib, re, subprocess, sys, tempfile
root=pathlib.Path(__file__).resolve().parents[2]
def main():
    alias=os.environ.get("SIGN_ALIAS") or "shore"
    if not re.fullmatch(r"[A-Za-z0-9_.-]{1,80}",alias):raise SystemExit("Invalid signing alias")
    if not os.environ.get("SHORE_SIGN_STOREPASS") or not os.environ.get("ANDROID_KEYSTORE_BASE64"):raise SystemExit("Missing Android signing secrets")
    encoded=os.environ.pop("ANDROID_KEYSTORE_BASE64")
    try:
        key=base64.b64decode("".join(encoded.split()),validate=True)
        if not (128<len(key)<=2_000_000):raise ValueError()
    except ValueError:raise SystemExit("Invalid keystore input")
    if not os.environ.get("SHORE_SIGN_KEYPASS"):os.environ["SHORE_SIGN_KEYPASS"]=os.environ["SHORE_SIGN_STOREPASS"]
    with tempfile.TemporaryDirectory(dir=os.getenv("RUNNER_TEMP")) as d:
        f=pathlib.Path(d)/"key.bin"
        with open(os.open(f,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600),"wb") as h:h.write(key)
        return subprocess.call([sys.executable,str(root/"native/android/build.py"),"--out","dist/android","--sdk",os.environ["ANDROID_HOME"],"--jdk",os.environ["JAVA_HOME_17_X64"],"--site",os.environ["SITE"],"--keystore",str(f),"--alias",alias],cwd=root)
if __name__=="__main__":sys.exit(main())
