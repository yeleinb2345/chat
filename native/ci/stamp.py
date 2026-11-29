"""Add SHA-256 + immutable commit identity for one explicitly named completed native file."""
import argparse, hashlib, json, os, pathlib, re, sys, zipfile
def main():
    a=argparse.ArgumentParser();a.add_argument("artifact",type=pathlib.Path);a.add_argument("--sign",required=True);o=a.parse_args();p=o.artifact
    if not p.is_file() or p.is_symlink() or p.stat().st_size<4096:sys.exit("Missing artifact")
    if p.suffix==".exe":
        with p.open("rb") as f:
            assert f.read(2)==b"MZ";f.seek(60);off=int.from_bytes(f.read(4),"little");f.seek(off);assert f.read(4)==b"PE\0\0"
    elif p.suffix in (".ipa",".apk"):
        with zipfile.ZipFile(p) as z:
            assert z.testzip() is None
            if p.suffix==".apk":assert {"AndroidManifest.xml","classes.dex","resources.arsc"}<=set(z.namelist())
            else:assert any(re.match(r"^Payload/[^/]+\.app/Info\.plist$",n) for n in z.namelist())
    else:sys.exit("Unexpected artifact type")
    with p.open("rb") as f:
        h=hashlib.sha256()
        for chunk in iter(lambda:f.read(1<<20),b""):h.update(chunk)
    record={"file":p.name,"bytes":p.stat().st_size,"sha256":h.hexdigest(),"source_commit":os.getenv("GITHUB_SHA"),"signing":o.sign,"server":os.getenv("SITE")}
    p.with_suffix(p.suffix+".json").write_text(json.dumps(record,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
    print(record["file"],record["sha256"])
if __name__=="__main__":main()
