"""Build genuine unsigned device Mach-O from Shore.m, no Apple SDK. Needs Zig 0.14.1 (or compatible) and Python 3.
This creates no fake certificate or mobileprovision file and never pretends to be App Store distributable.
"""
from pathlib import Path
import argparse,hashlib,json,os,plistlib,re,shutil,struct,subprocess,tempfile,zipfile
from urllib.parse import urlsplit
from verify_ipa import verify
ROOT=Path(__file__).resolve().parent
def symbols(o):
    b=o.read_bytes();p=32
    for _ in range(struct.unpack_from('<I',b,16)[0]):
        cmd,n=struct.unpack_from('<II',b,p)
        if cmd==2:off,num,st,_=struct.unpack_from('<IIII',b,p+8)
        p+=n
    out=set()
    for i in range(num):
        a,t,_,_,_=struct.unpack_from('<IBBHQ',b,off+16*i)
        if (t&14)==0 and t&1:out.add(b[st+a:b.index(0,st+a)].decode())
    return out
def dylib(sym):
    if sym in ['___CFConstantStringClassReference']:return 'CoreFoundation'
    if sym.startswith(('_SecItem','_kSec')):return 'Security'
    if sym.startswith(('_objc_','__objc_','___objc_')) or sym.endswith('_$_NSObject'):return 'objc'
    if sym.startswith(('_UI','_OBJC_CLASS_$_UI','_OBJC_METACLASS_$_UI')):return 'UIKit'
    if sym.startswith(('_OBJC_CLASS_$_NS','_NS')):return 'Foundation'
    if sym in ('__NSConcreteGlobalBlock','__NSConcreteStackBlock','__Block_object_assign','__Block_object_dispose','__Unwind_Resume','___stack_chk_fail','___stack_chk_guard','_memcpy','_memset','dyld_stub_binder'):return 'System'
    raise ValueError('unexpected unresolved symbol: '+sym)
def create_stubs(out,syms):
    libs={}
    for s in syms|{'dyld_stub_binder'}:libs.setdefault(dylib(s),[]).append(s)
    for name,lst in libs.items():
        install={'System':'/usr/lib/libSystem.B.dylib','objc':'/usr/lib/libobjc.A.dylib'}.get(name,f'/System/Library/Frameworks/{name}.framework/{name}')
        (out/('lib'+name+'.tbd')).write_text("--- !tapi-tbd\ntbd-version: 4\ntargets: [ arm64-ios ]\ninstall-name: '"+install+"'\nexports:\n  - targets: [ arm64-ios ]\n    symbols: [ "+', '.join("'"+x+"'" for x in sorted(lst))+" ]\n...\n",encoding='ascii')
    return sorted(libs)
def build():
    a=argparse.ArgumentParser();a.add_argument('--zig',default=os.getenv('ZIG') or shutil.which('zig'));a.add_argument('--ld64',default=os.getenv('LD64'));a.add_argument('--out',type=Path,default=ROOT/'build/SignalShore-unsigned.ipa');p=a.parse_args()
    if not p.zig:a.error('Pass --zig PATH_TO_ZIG (official Zig 0.14.1)')
    bid=os.getenv('IOS_BUNDLE_ID','org.signalshore.client');site=os.getenv('IOS_DEFAULT_SITE','')
    if not re.fullmatch(r'[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+',bid):a.error('invalid bundle id')
    if site:
        u=urlsplit(site)
        if u.scheme!='https' or not u.hostname or u.username or u.password or u.query or u.fragment or u.path not in ('','/'):a.error('IOS_DEFAULT_SITE must be an HTTPS root')
    out=p.out.resolve();out.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='shore-iphoneos-') as td:
        d=Path(td);app=d/'Payload/SignalShore.app';app.mkdir(parents=True);obj=d/'Shore.o';target=app/'SignalShore'
        cc=[p.zig,'cc','-target','aarch64-ios.15.0']
        subprocess.run(cc+['-fobjc-arc','-fblocks','-O2','-fno-objc-arc-exceptions','-DSHORE_PUBLIC_ABI=1','-c',str(ROOT/'Sources/Shore.m'),'-o',str(obj)],check=True)
        deps=create_stubs(d,symbols(obj));ld=([p.ld64]+([] if 'ld64' in Path(p.ld64).name else ['-flavor','darwin'])+['-arch','arm64','-platform_version','ios','15.0','15.0','-no_adhoc_codesign','-e','_main']) if p.ld64 else cc+['-nostdlib','-Wl,-e,_main']
        subprocess.run(ld+[str(obj),'-L'+str(d)]+['-l'+n for n in deps]+['-o',str(target)],check=True)
        pl=plistlib.loads((ROOT/'Info.plist').read_bytes());pl.update(CFBundleIdentifier=bid,CFBundleExecutable='SignalShore',MinimumOSVersion='15.0',CFBundleSupportedPlatforms=['iPhoneOS'],ShoreDefaultSite=site)
        pl['CFBundleIcons']={'CFBundlePrimaryIcon':{'CFBundleIconFiles':['Icon-60'],'UIPrerenderedIcon':True}}
        (app/'Info.plist').write_bytes(plistlib.dumps(pl,fmt=plistlib.FMT_BINARY))
        for s in [2,3]:shutil.copyfile(ROOT/'Assets.xcassets/AppIcon.appiconset'/f'Icon-60@{s}x.png',app/f'Icon-60@{s}x.png')
        tmp=d/'out.ipa'
        with zipfile.ZipFile(tmp,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=9)as z:
            for f in sorted(app.iterdir()):
                e=zipfile.ZipInfo(f.relative_to(d).as_posix(),(2024,1,1,0,0,0));e.create_system=3;e.external_attr=((0o100755 if f==target else 0o100644)<<16);e.compress_type=zipfile.ZIP_DEFLATED;z.writestr(e,f.read_bytes())
        result=verify(tmp,False,strict_symbols=True);result['build']='Zig/LLVM; same Objective-C source; local public ABI declarations, not Apple SDK';result['source_sha256']=hashlib.sha256((ROOT/'Sources/Shore.m').read_bytes()).hexdigest()
        shutil.copyfile(tmp,out)
    out.with_suffix('.ipa.sha256').write_text(result['sha256']+'  '+out.name+'\n',encoding='ascii');out.with_suffix('.verification.json').write_text(json.dumps(result,indent=2,ensure_ascii=False)+'\n',encoding='utf8')
    print(json.dumps(result,indent=2,ensure_ascii=False))
if __name__=='__main__':build()
