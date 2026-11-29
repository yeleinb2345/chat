#!/usr/bin/env bash
# Build with Apple's installed SDK, on an isolated, trusted macOS runner.
set +x
set -euo pipefail
umask 077
mode="${1:-unsigned}"
case "$mode" in unsigned|adhoc) ;; *) printf 'Usage: bash native/ios/build-ios.sh unsigned|adhoc\n' >&2; exit 64;; esac
[[ "$(uname -s)" == Darwin ]] || { echo 'Xcode build requires macOS.' >&2; exit 2; }
here="$(cd "$(dirname "$0")" && pwd)"
bundle="${IOS_BUNDLE_ID:-org.signalshore.client}"
site="${IOS_DEFAULT_SITE:-}"
export IOS_BUNDLE_ID="$bundle" IOS_DEFAULT_SITE="$site"
python3 - <<'PY'
import os,re
from urllib.parse import urlsplit
b=os.environ['IOS_BUNDLE_ID'];s=os.environ['IOS_DEFAULT_SITE']
assert re.fullmatch(r'[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+',b),'Invalid bundle identifier'
if s:
 u=urlsplit(s);assert u.scheme=='https' and u.hostname and not (u.username or u.password or u.query or u.fragment) and u.path in ('','/') and not any(c in s for c in '$()\n\r'),'Invalid default HTTPS origin'
PY
xcrun --sdk iphoneos --show-sdk-path >/dev/null
work="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/shore-archive.XXXXXXXX")"
out="$here/build"; mkdir -p "$out"
keychain="$work/shore.keychain-db"; search_saved=0; profile1=''; profile2=''
cleanup(){
    set +e
    if [[ $search_saved == 1 ]]; then
        prior=(); while IFS= read -r f; do prior+=("$f"); done < "$work/prior-keychains"
        if [[ ${#prior[@]} -gt 0 ]]; then security list-keychains -d user -s "${prior[@]}"; fi
    fi
    [[ ! -f "$keychain" ]] || security delete-keychain "$keychain" >/dev/null 2>&1
    [[ -z "$profile1" ]] || rm -f -- "$profile1"; [[ -z "$profile2" ]] || rm -f -- "$profile2"
    [[ -n "$work" && -d "$work" ]] && rm -rf -- "$work"
}
trap cleanup EXIT
archive="$work/SignalShore.xcarchive";build=(xcodebuild -project "$here/SignalShore.xcodeproj" -scheme SignalShore -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$work/DerivedData" -archivePath "$archive" "PRODUCT_BUNDLE_IDENTIFIER=$bundle" "SHORE_DEFAULT_SITE=$site" "ARCHS=arm64" ONLY_ACTIVE_ARCH=NO COMPILER_INDEX_STORE_ENABLE=NO)
ipa="$out/SignalShore-$mode.ipa"
if [[ "$mode" == unsigned ]]; then
    "${build[@]}" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO clean archive
    mkdir -p "$work/pack/Payload"; ditto "$archive/Products/Applications/SignalShore.app" "$work/pack/Payload/SignalShore.app"
    app="$work/pack/Payload/SignalShore.app"
    if codesign -d "$app" >/dev/null 2>&1; then codesign --remove-signature "$app"; fi
    (cd "$work/pack" && COPYFILE_DISABLE=1 /usr/bin/zip -q -r "$work/unsigned.ipa" Payload)
    python3 "$here/verify_ipa.py" "$work/unsigned.ipa" > "$work/verification.json"; cp "$work/unsigned.ipa" "$ipa"
else
    : "${IOS_CERT_P12_BASE64:?Missing Apple Distribution PKCS#12 (base64)}" "${IOS_CERT_P12_PASSWORD:?Missing PKCS#12 password}" "${IOS_PROFILE_BASE64:?Missing Ad Hoc profile (base64)}" "${IOS_TEAM_ID:?Missing Apple Team ID}"
    [[ "$IOS_TEAM_ID" =~ ^[A-Z0-9]{10}$ ]] || { echo 'Invalid team ID.' >&2; exit 2; }
    python3 - "$work" <<'PY'
import os,base64,sys,pathlib
p=pathlib.Path(sys.argv[1])
for env,name in [('IOS_CERT_P12_BASE64','cert.p12'),('IOS_PROFILE_BASE64','device.mobileprovision')]:
 (p/name).write_bytes(base64.b64decode(''.join(os.environ[env].split()),validate=True))
PY
    unset IOS_CERT_P12_BASE64 IOS_PROFILE_BASE64
    security cms -D -i "$work/device.mobileprovision" > "$work/profile.plist"
    python3 - "$work" <<'PY'
import hashlib,os,pathlib,plistlib,re,sys
from datetime import datetime,timezone
d=pathlib.Path(sys.argv[1]);p=plistlib.loads((d/'profile.plist').read_bytes());ent=p['Entitlements'];team=os.environ['IOS_TEAM_ID'];bid=os.environ['IOS_BUNDLE_ID']
uid=p['UUID'];assert re.fullmatch(r'[A-Fa-f0-9]{8}(?:-[A-Fa-f0-9]{4}){3}-[A-Fa-f0-9]{12}',uid)
assert team in p['TeamIdentifier'] and ent['com.apple.developer.team-identifier']==team
assert ent['application-identifier'].split('.',1)[-1]==bid,'Use an explicit App ID profile matching IOS_BUNDLE_ID'
assert p.get('ProvisionedDevices') and not p.get('ProvisionsAllDevices') and not ent.get('get-task-allow'),'An Ad Hoc distribution profile for registered devices is required'
assert 'iOS' in p.get('Platform',[]) and p['ExpirationDate'].replace(tzinfo=timezone.utc)>datetime.now(timezone.utc)
(d/'uuid').write_text(uid);(d/'allowed-identities').write_text('\n'.join(hashlib.sha1(x).hexdigest().upper() for x in p['DeveloperCertificates']))
PY
    uuid="$(cat "$work/uuid")";kp="$(openssl rand -hex 32)"
    security list-keychains -d user | sed -E 's/^[[:space:]]*"//; s/"[[:space:]]*$//' > "$work/prior-keychains"
    security create-keychain -p "$kp" "$keychain"; security set-keychain-settings -lut 3600 "$keychain"; security unlock-keychain -p "$kp" "$keychain"
    security import "$work/cert.p12" -P "$IOS_CERT_P12_PASSWORD" -k "$keychain" -T /usr/bin/codesign -T /usr/bin/security >/dev/null
    unset IOS_CERT_P12_PASSWORD; security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$kp" "$keychain" >/dev/null; unset kp
    prior=(); while IFS= read -r f; do prior+=("$f"); done < "$work/prior-keychains"
    search_saved=1; security list-keychains -d user -s "$keychain" "${prior[@]}"
    security find-identity -p codesigning -v "$keychain" > "$work/identities"
    ident="$(python3 - "$work" <<'PY'
import pathlib,re,sys
d=pathlib.Path(sys.argv[1]);ok=set((d/'allowed-identities').read_text().splitlines());m=[s.upper() for s in re.findall(r'\b([0-9a-fA-F]{40})\s+"(?:Apple Distribution|iPhone Distribution):',(d/'identities').read_text()) if s.upper() in ok]
assert len(m)==1,'Exactly one valid Apple Distribution identity must match the Ad Hoc profile';print(m[0])
PY
)"
    # Xcode 15 and 16+ store device profiles in different folders. Never replace someone else's profile.
    for dir in "$HOME/Library/MobileDevice/Provisioning Profiles" "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"; do
        mkdir -p "$dir"; dest="$dir/$uuid.mobileprovision"
        if [[ -e "$dest" ]]; then cmp -s "$work/device.mobileprovision" "$dest" || { echo 'Different installed profile has same UUID.' >&2; exit 2; }
        else cp "$work/device.mobileprovision" "$dest"; if [[ -z "$profile1" ]];then profile1="$dest";else profile2="$dest";fi; fi
    done
    "${build[@]}" CODE_SIGN_STYLE=Manual "DEVELOPMENT_TEAM=$IOS_TEAM_ID" 'CODE_SIGN_IDENTITY=Apple Distribution' "PROVISIONING_PROFILE_SPECIFIER=$uuid" clean archive
    python3 - "$work/options.plist" "$uuid" "$ident" <<'PY'
import os,sys,plistlib
with open(sys.argv[1],'wb')as f:plistlib.dump({'method':'release-testing','destination':'export','signingStyle':'manual','teamID':os.environ['IOS_TEAM_ID'],'provisioningProfiles':{os.environ['IOS_BUNDLE_ID']:sys.argv[2]},'signingCertificate':sys.argv[3],'manageAppVersionAndBuildNumber':False},f)
PY
    xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$work/options.plist" -exportPath "$work/export"
    artifact="$work/export/SignalShore.ipa"; test -f "$artifact"; mkdir -p "$work/audit"; ditto -x -k "$artifact" "$work/audit"
    app="$work/audit/Payload/SignalShore.app"; codesign --verify --deep --strict "$app"
    security cms -D -i "$app/embedded.mobileprovision" > "$work/export-profile.plist"
    codesign -d --entitlements :- "$app" > "$work/entitlements.plist" 2>/dev/null
    python3 - "$work" "$uuid" <<'PY'
import os,plistlib,pathlib,sys
p=pathlib.Path(sys.argv[1]);profile=plistlib.loads((p/'export-profile.plist').read_bytes());ent=plistlib.loads((p/'entitlements.plist').read_bytes())
assert profile['UUID'].lower()==sys.argv[2].lower() and ent['application-identifier']==profile['Entitlements']['application-identifier']
assert ent.get('com.apple.developer.team-identifier')==os.environ['IOS_TEAM_ID'] and not ent.get('get-task-allow')
PY
    python3 "$here/verify_ipa.py" "$artifact" --signed > "$work/verification.json"; cp "$artifact" "$ipa"
fi
cp "$work/verification.json" "$out/SignalShore-$mode.verification.json"
{ xcodebuild -version; xcrun --sdk iphoneos --show-sdk-version; cat "$work/verification.json"; } > "$out/verification.txt"
(cd "$out" && shasum -a 256 "SignalShore-$mode.ipa" > "SignalShore-$mode.ipa.sha256")
echo "Verified $ipa"
