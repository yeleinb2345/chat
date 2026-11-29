package org.signalshore.studio;
import java.net.*;import java.nio.charset.StandardCharsets;import java.util.*;import java.util.regex.*;
/** Runs the production Java HTTP transport itself on a host JVM, against the real isolated PHP API. */
public final class NativeTransportCheck {
    static void ok(boolean b,String msg){if(!b)throw new AssertionError(msg);System.out.println("PASS "+msg);}
    static ServerAddress site;static String token;
    static String get(String op,Map<String,String> params,int status,boolean auth)throws Exception{
        Wire.Reply r=Wire.call(site,site.api(op,params),auth?token:"",null,false);ok(r.status==status,op+" HTTP "+status);return new String(r.bytes,StandardCharsets.UTF_8);
    }
    static String post(String op,String body,int code,boolean auth)throws Exception{
        Wire.Reply r=Wire.call(site,site.api(op,Collections.emptyMap()),auth?token:"",body.getBytes(StandardCharsets.UTF_8),false);ok(r.status==code,op+" HTTP "+code);return new String(r.bytes,StandardCharsets.UTF_8);
    }
    public static void main(String[] args)throws Exception{
        site=ServerAddress.parse(args[0]);String redirect=args[1];
        for(String bad:new String[]{"http://community.example.org","http://10.0.2.2:8800","https://unrelated@example.org","https://site.example/a","https://site.example/#x","https://site.example/?q=x","file:///etc/none"}){
            try{ServerAddress.parse(bad);throw new AssertionError("unsafe origin accepted");}catch(IllegalArgumentException expected){}
        }ok(true,"unsafe non-loopback plaintext, credentials and non-origin URLs refused");
        ok(ServerAddress.parse("https://EXAMPLE.org:443/").origin.equals("https://example.org"),"equivalent HTTPS origins share canonical storage scope");
        ok(!site.scope().equals(ServerAddress.parse("https://example.org").scope()),"different sites receive different token storage scope");
        for(String bad:new String[]{"https://example.org/native.php?op=media&id=1","//example.org/x","/native.php?op=media&id=1&extra=1","/native.php?op=logout&id=1"}){
            try{site.media(bad);throw new AssertionError("unexpected media accepted");}catch(IllegalArgumentException expected){}
        }ok(true,"only exact relative site-owned media routes accepted");
        try{Wire.call(site,new URL(redirect),null,null,false);throw new AssertionError("unexpected cross-origin transport");}catch(java.io.IOException expected){}ok(true,"final transport refuses credential forwarding to other origins");
        String cap=get("capabilities",Collections.emptyMap(),200,false);ok(cap.contains("\"api_version\":1"),"real API v1 negotiated");
        ok(get("feed",Collections.emptyMap(),200,false).contains("浪尖下面的富士山"),"guest reads real seeded timeline");
        get("me",Collections.emptyMap(),401,false);
        String pass=System.getenv("SHORE_FIXTURE_PASSWORD");
        String login=post("login","{\"email\":\"android@example.org\",\"password\":\""+pass+"\",\"device\":\"Native transport check\"}",200,false);
        Matcher m=Pattern.compile("\"token\":\"(ssn1_[a-zA-Z0-9_-]{43})\"").matcher(login);if(!m.find())throw new AssertionError("missing token");token=m.group(1);
        ok(get("me",Collections.emptyMap(),200,true).contains("\"is_member\":true"),"authenticated membership and account read model");
        String mine=get("account",Collections.emptyMap(),200,true);ok(mine.contains("ANDROID-FIXTURE-001")&&mine.contains("\"amount\":\"29.00\"")&&!mine.contains("OTHER-FIXTURE-001"),"native order summary returns own amount and no other account order");
        post("action","{\"action\":\"follow\",\"id\":1}",200,true);ok(get("following",Collections.emptyMap(),200,true).contains("浪尖下面的富士山"),"follow mutation and personalized stream");
        post("action","{\"action\":\"post\",\"body\":\"native-fixture-original\"}",200,true);
        ok(get("discover",Collections.singletonMap("q","native-fixture-original"),200,true).contains("native-fixture-original"),"publish and literal search return new post");
        post("action","{\"action\":\"post\",\"parent_id\":8,\"body\":\"native-fixture-reply\"}",200,true);
        ok(get("thread",Collections.singletonMap("id","8"),200,true).contains("native-fixture-reply"),"thread displays submitted reply");
        post("action","{\"action\":\"like\",\"id\":8}",200,true);post("action","{\"action\":\"bookmark\",\"id\":8}",200,true);
        String marks=get("bookmarks",Collections.emptyMap(),200,true);ok(marks.contains("\"liked\":true")&&marks.contains("\"bookmarked\":true"),"like and bookmark survive readback");
        get("profile",Collections.singletonMap("id","1"),200,true);get("notifications",Collections.emptyMap(),200,true);
        post("logout","{}",200,true);get("me",Collections.emptyMap(),401,true);
        ServerAddress stub=ServerAddress.parse(redirect);try{Wire.call(stub,stub.api("redirect",Collections.emptyMap()),null,null,false);throw new AssertionError("followed redirect");}catch(java.io.IOException expected){}ok(true,"HTTP redirects refused, not followed");
    }
}
