"""Run offline before uploading a source kit; inputs never become shell code."""
from validate import validate
def main():
    good=dict(TARGET='all',SITE='',DEFAULT_BRANCH='main',REF='refs/heads/main')
    cases=[('',True),('https://social.example.org',True),('https://social.example.org:8443/',True),('https://1.1.1.1',True),
           ('http://example.org',False),(' https://example.org',False),('https://127.0.0.1',False),('https://[::1]',False),
           ('https://social.internal',False),('https://name:secret@example.org',False),('https://example.org/p',False),
           ('https://example.org?token=T',False),('https://example.org:0',False),('https://224.0.0.1',False),('https://example.org/#p',False),
           ("https://example.org\nrun: invalid",False)]
    for text,expected in cases:
        try:validate({**good,'SITE':text})
        except ValueError:assert not expected,(text,expected)
        else:assert expected,(text,expected)
    assert validate({**good,'ANDROID_SIGN':'release','IOS_SIGN':'adhoc'})==''
    for k,v in [('ANDROID_SIGN','release'),('IOS_SIGN','adhoc'),('TARGET','typo'),('IOS_SIGN','store'),('ANDROID_SIGN','production')]:
        try:validate({**good,'REF':'refs/heads/topic',k:v})
        except ValueError:pass
        else:raise AssertionError(k)
    print("PASS optional blank, valid HTTPS roots, invalid/unsafe input, platform/signature choices and default-branch-only signing")
if __name__=="__main__":main()
