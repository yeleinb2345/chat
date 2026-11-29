package org.signalshore.studio;

import java.net.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.*;

/** The only component allowed to turn a server / media string into a transport URL. */
public final class ServerAddress {
    public final String origin, display;
    private ServerAddress(String origin,String display){this.origin=origin;this.display=display;}
    public static ServerAddress parse(String input) {
        try {
            String raw=input.trim(); if(raw.length()>450 || raw.indexOf('\\')>=0)throw new Exception();
            URI u=new URI(raw);String scheme=Objects.toString(u.getScheme(),"").toLowerCase(Locale.US);
            String host=Objects.toString(u.getHost(),"").toLowerCase(Locale.US);int port=u.getPort();
            if(host.isEmpty() || host.endsWith(".") || u.getRawUserInfo()!=null || u.getRawQuery()!=null || u.getRawFragment()!=null || port==0 || port>65535 ||
                !(u.getRawPath().isEmpty()||u.getRawPath().equals("/")))throw new Exception();
            if(!scheme.equals("https") && !(scheme.equals("http") && (host.equals("localhost") || host.equals("127.0.0.1"))))throw new Exception();
            String name=host+((port<0||scheme.equals("https")&&port==443||scheme.equals("http")&&port==80)?"":":"+port);
            return new ServerAddress(scheme+"://"+name,name);
        }catch(Exception e){throw new IllegalArgumentException("请输入完整 HTTPS 站点根地址；仅本机开发可用 http://127.0.0.1:端口。");}
    }
    public String scope() {
        try {byte[] digest=MessageDigest.getInstance("SHA-256").digest(origin.getBytes(StandardCharsets.UTF_8));StringBuilder s=new StringBuilder();for(byte b:digest)s.append(String.format(Locale.ROOT,"%02x",b&255));return s.toString();}
        catch(Exception e){throw new IllegalStateException(e);}
    }
    public URL api(String op,Map<String,String> args) throws Exception {
        if(!op.matches("[a-z_]{2,30}"))throw new IllegalArgumentException("操作名称无效");
        StringBuilder uri=new StringBuilder(origin).append("/native.php?op=").append(op);
        for(Map.Entry<String,String> x:args.entrySet()){if(!x.getKey().matches("id|pg|q"))throw new IllegalArgumentException("参数无效");
            uri.append("&").append(x.getKey()).append("=").append(URLEncoder.encode(x.getValue(),"UTF-8"));}
        return new URL(uri.toString());
    }
    public URL media(String ref) throws Exception {
        if(ref==null || !ref.matches("/native\\.php\\?op=(media|avatar)&id=[1-9][0-9]{0,17}"))throw new IllegalArgumentException("非本站图片");
        return new URL(origin+ref);
    }
}
