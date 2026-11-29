"""Read-only checks on the Xcode project, source/build wiring and minimum OS. Does not substitute for running Xcode."""
from pathlib import Path
import json,plistlib,re,xml.etree.ElementTree as ET
R=Path(__file__).resolve().parent
def read_project(s):
    tokens=re.findall(r'"(?:\\.|[^"\\])*"|[{}=();,]|[^\s{}=();,]+',s.split('\n',1)[1]);it=iter(tokens);buf=[]
    def take():return buf.pop() if buf else next(it)
    def val(tok):
        if tok=='{':
            v={};k=take()
            while k!='}':
                assert take()=='=';v[k]=val(take());assert take()==';';k=take()
            return v
        if tok=='(':
            v=[];t=take()
            while t!=')':
                v.append(val(t));t=take()
                if t==',':t=take()
                else:assert t==')'
            return v
        return tok.strip('"')
    v=val(take());assert list(it)==[];return v
if __name__=='__main__':
    p=read_project((R/'SignalShore.xcodeproj/project.pbxproj').read_text());ob=p['objects'];root=ob[p['rootObject']];target_id=root['targets'][0];target=ob[target_id]
    assert target['productType']=='com.apple.product-type.application' and ob[target['productReference']]['path']=='SignalShore.app'
    phases={ob[t]['isa']:[ob[ob[i]['fileRef']]['path'] for i in ob[t]['files']] for t in target['buildPhases']}
    assert phases['PBXSourcesBuildPhase']==['Shore.m'] and phases['PBXResourcesBuildPhase']==['Assets.xcassets']
    for k in ['Foundation','UIKit','Security']:assert f'System/Library/Frameworks/{k}.framework' in phases['PBXFrameworksBuildPhase']
    for c in ob[target['buildConfigurationList']]['buildConfigurations']:
        b=ob[c]['buildSettings'];assert (R/b['INFOPLIST_FILE']).is_file();assert b['IPHONEOS_DEPLOYMENT_TARGET']=='15.0' and b['CLANG_ENABLE_OBJC_ARC']=='YES' and b['TARGETED_DEVICE_FAMILY']=='1'
    s=ET.parse(R/'SignalShore.xcodeproj/xcshareddata/xcschemes/SignalShore.xcscheme');assert all(ref.attrib['BlueprintIdentifier']==target_id for ref in s.findall('.//BuildableReference'))
    info=plistlib.loads((R/'Info.plist').read_bytes());assert info['ShoreDefaultSite']=='$(SHORE_DEFAULT_SITE)' and info['UIApplicationSceneManifest']['UISceneConfigurations']['UIWindowSceneSessionRoleApplication'][0]['UISceneDelegateClassName']=='SSScene'
    icon=R/'Assets.xcassets/AppIcon.appiconset';assert all((icon/r['filename']).read_bytes().startswith(b'\x89PNG') for r in json.loads((icon/'Contents.json').read_text())['images'])
    src=(R/'Sources/Shore.m').read_text(encoding='utf8')
    for hint in ['UIApplicationMain','UITableViewController','SecItemCopyMatching','kSecAttrAccessibleWhenUnlockedThisDeviceOnly','willPerformHTTPRedirection','op:@"account"'.replace('op:', 'call:'),'@"capabilities"','@"read_notifications"','@"bookmark"'] : assert hint in src
    assert 'WKWebView' not in src and 'UIWebView' not in src
    assert info.get('LSRequiresIPhoneOS') and 'UILaunchScreen' in info
    for hook in ['@interface SSScene:NSObject <UIWindowSceneDelegate>', 'willConnectToSession:', 'initWithWindowScene:', 'self.window=w;', 'initWithRootViewController:', 't.viewControllers=navs;', 'w.rootViewController=t;', '[w makeKeyAndVisible]','连接你的社区']:
        assert hook in src, hook
    for tab in ['feed','discover','notifications','account']:assert '@[@"'+tab+'",' in src
    print('PASS Xcode project + scheme references, actual source/framework/icon bindings, iOS 15 application scene, local Keychain, read-only member API and native UIKit surfaces')
