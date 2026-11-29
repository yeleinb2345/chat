"""Verify real arm64 iPhoneOS executable structure/entry point/frameworks, without pretending that it ran."""
import argparse,hashlib,json,plistlib,struct,zipfile
from pathlib import Path
if not __debug__:raise SystemExit('Verification must run without Python -O/PYTHONOPTIMIZE')
def u32(b,o):return struct.unpack_from('<I',b,o)[0]
def macho(b,strict_symbols=False):
    assert len(b)>4096 and b[:4]==b'\xcf\xfa\xed\xfe','not a thin little-endian Mach-O64'
    assert u32(b,4)==0x0100000c and u32(b,12)==2,'not an arm64 executable'
    pos=32;libs=[];sections={};entry=None;platform=None;codesig=False
    for _ in range(u32(b,16)):
        cmd,n=struct.unpack_from('<II',b,pos);assert n>=8 and pos+n<=len(b),'invalid Mach-O load command'
        if cmd in (12,0x80000018,0x8000001f):
            off=u32(b,pos+8);libs.append(b[pos+off:pos+n].split(b'\0')[0].decode())
        if cmd==0x32:platform=u32(b,pos+8);minimum=u32(b,pos+12)
        if cmd==0x80000028:entry=struct.unpack_from('<Q',b,pos+8)[0]
        if cmd==0x1d:codesig=True
        if cmd==0x19:
            for i in range(u32(b,pos+64)):
                s=pos+72+i*80;key=b[s:s+16].split(b'\0')[0].decode();addr,size=struct.unpack_from('<QQ',b,s+32);sections[key]=(u32(b,s+48),size)
        pos+=n
    assert platform==2,'must target iPhoneOS, not simulator or macOS'
    textoff,textsize=sections['__text'];assert isinstance(entry,int) and textoff<=entry<textoff+textsize
    assert sections.get('__objc_classlist',(0,0))[1]>=24,'no native application classes'
    assert all(any(x.endswith('/'+k+'.framework/'+k) for x in libs) for k in ['UIKit','Foundation','Security']),libs
    assert all(x.startswith(('/usr/lib/','/System/Library/Frameworks/')) for x in libs),'non-system library dependency'
    # A release may strip local names or compress imports. Only the reproducible cross build
    # requires these extra markers. They cannot prove functionality or replace code-signature checks.
    markers=('_UIApplicationMain','_SecItemAdd','_SecItemCopyMatching','_SecItemDelete','SSScene','SSAPI','SSScreen')
    found=[s for s in markers if s.encode() in b]
    if strict_symbols: assert len(found)==len(markers),'missing optional symbol evidence on strict cross-build check'
    return {'symbol_evidence':found,'architecture':'arm64','platform':'iPhoneOS (LC_BUILD_VERSION=2)','minimum_ios':f'{minimum>>16}.{minimum>>8&255}','entry_file_offset':entry,'executable_text_bytes':textsize,'dylibs':libs,'code_signature_command':codesig}
def verify(file,signed,strict_symbols=False):
    with zipfile.ZipFile(file)as z:
        assert z.testzip() is None and not any('..' in Path(n).parts or n.startswith('/') for n in z.namelist())
        dirs=[n for n in z.namelist() if n.startswith('Payload/') and n.count('/')==2 and n.endswith('.app/Info.plist')];assert len(dirs)==1
        root=dirs[0].rsplit('/',1)[0]+'/';info=plistlib.loads(z.read(dirs[0]));assert 'iPhoneOS' in info['CFBundleSupportedPlatforms'] and info.get('CFBundlePackageType')=='APPL'
        assert info['UIApplicationSceneManifest']['UISceneConfigurations']['UIWindowSceneSessionRoleApplication'][0]['UISceneDelegateClassName']=='SSScene'
        assert 'UILaunchScreen' in info and info.get('LSRequiresIPhoneOS') and 1 in info.get('UIDeviceFamily',[]),'missing iPhone launch metadata'
        assert root+'Assets.car' in z.namelist() or any(n.startswith(root+'Icon-60@') and n.endswith('.png') and z.read(n).startswith(b'\x89PNG\r\n\x1a\n') for n in z.namelist()),'missing iPhone icon resources'
        name=info['CFBundleExecutable'];assert name and '/' not in name and '\\' not in name,'invalid executable name'
        exe=root+name;assert z.getinfo(exe).external_attr>>16 & 0o111,'not executable in ZIP metadata'
        result=macho(z.read(exe),strict_symbols);embedded=(root+'embedded.mobileprovision') in z.namelist()
        if signed:assert embedded and result['code_signature_command'] and root+'_CodeSignature/CodeResources' in z.namelist(),'distribution signature/profile missing'
        else:assert not embedded and not result['code_signature_command'] and root+'_CodeSignature/CodeResources' not in z.namelist(),'expected explicitly unsigned payload'
        return {**result,'bundle_id':info['CFBundleIdentifier'],'embedded_profile':embedded,'ipa_bytes':file.stat().st_size,'sha256':hashlib.sha256(file.read_bytes()).hexdigest(),'runtime_test':'Not asserted by package inspection'}
if __name__=='__main__':
    a=argparse.ArgumentParser();a.add_argument('ipa',type=Path);a.add_argument('--signed',action='store_true');a.add_argument('--require-symbol-evidence',action='store_true');p=a.parse_args();print(json.dumps(verify(p.ipa,p.signed,p.require_symbol_evidence),indent=2,ensure_ascii=False))
