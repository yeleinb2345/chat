"""Validate workflow choices and the public HTTPS origin stored in each client.
This script performs no DNS or HTTP requests to the supplied site.
"""
import ipaddress, os, re, sys
from urllib.parse import urlsplit
def origin(value):
    if not isinstance(value,str) or len(value)>240 or not value.isascii() or not re.fullmatch(r"https://[A-Za-z0-9.:\[\]-]+/?",value):
        raise ValueError("Use a public HTTPS root, without credentials, query, fragment, or subdirectory.")
    u=urlsplit(value); h=(u.hostname or "").lower()
    if not 1 <= (u.port if u.port is not None else 443) <= 65535:raise ValueError("Invalid port")
    try:ip=ipaddress.ip_address(h)
    except ValueError:
        if "." not in h or len(h)>253 or any(not re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?",x) for x in h.split(".")) or h.split(".")[-1].isnumeric() or h.endswith((".internal",".localhost",".local",".lan",".home",".test",".invalid",".example",".onion",".home.arpa")) or re.fullmatch(r"0x[0-9a-f]+",h):
            raise ValueError("Use a public DNS hostname (ASCII/punycode) or a global IP address.")
    else:
        if not ip.is_global or ip.is_multicast or (ip.version==6 and ip.ipv4_mapped is not None):raise ValueError("The cloud preset cannot be a private or special IP address.")
    return value.rstrip("/")
def validate(e):
    raw=e.get("SITE",""); value=origin(raw) if raw!="" else ""; platform=e.get("TARGET",""); a=e.get("ANDROID_SIGN","test"); i=e.get("IOS_SIGN","unsigned")
    if platform not in ("all","windows","android","ios") or a not in ("release","test") or i not in ("adhoc","unsigned"):raise ValueError("Unrecognized build option")
    if (a=="release" and platform in ("all","android") or i=="adhoc" and platform in ("all","ios")) and (not e.get("DEFAULT_BRANCH") or e.get("REF")!="refs/heads/"+e["DEFAULT_BRANCH"]):
        raise ValueError("Signing is allowed only on the reviewed default branch.")
    return value
if __name__=="__main__":
    try:validate(os.environ)
    except (ValueError,UnicodeError) as ex:sys.exit(str(ex))
    print("OK: client preset and signing selections")
