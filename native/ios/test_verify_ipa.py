"""Regression checks against a disposable in-memory copy of the unsigned executable, never a production bundle."""
import argparse, plistlib, struct, zipfile
from pathlib import Path
from verify_ipa import macho, verify, u32

def reject(check):
    try: check()
    except (AssertionError, KeyError, ValueError): return
    raise AssertionError('invalid package evidence unexpectedly passed')

def main(file):
    verify(file,False,True);reject(lambda:verify(file,True))
    with zipfile.ZipFile(file) as z:
        p=next(k for k in z.namelist() if k.endswith('.app/Info.plist'));bundle=plistlib.loads(z.read(p))
        b=z.read(p.rsplit('/',1)[0]+'/'+bundle['CFBundleExecutable'])
    # Synthetic removal of name-string evidence ONLY; not a runnable stripped binary or an Xcode test.
    no_names=b
    for s in (b'_UIApplicationMain', b'_SecItemAdd', b'_SecItemCopyMatching', b'_SecItemDelete', b'SSScene', b'SSAPI', b'SSScreen'):
        no_names=no_names.replace(s,b'X'*len(s))
    assert not macho(no_names)['symbol_evidence'];reject(lambda:macho(no_names,True))
    sim=bytearray(b);p=32
    for _ in range(u32(sim,16)):
        if u32(sim,p)==0x32:struct.pack_into('<I',sim,p+8,7);break
        p+=u32(sim,p+4)
    else:raise AssertionError('missing platform command')
    reject(lambda:macho(sim))
    reject(lambda:macho(b'not an executable'))
    print('PASS unsigned device IPA; signed-mode rejection; stripped-symbol tolerance; strict marker check; simulator and non-Mach-O rejection')

if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('ipa',type=Path);main(parser.parse_args().ipa)
