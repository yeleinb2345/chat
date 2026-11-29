package org.signalshore.studio;

import java.net.*;
import java.io.*;
import java.nio.charset.StandardCharsets;

/** No cookie jar, automatic redirects, background polling, analytics or retries of writes. */
final class Wire {
    static final class Reply {final int status;final byte[] bytes;final String type;Reply(int s,byte[] b,String t){status=s;bytes=b;type=t==null?"":t;}}
    static Reply call(ServerAddress site,URL url,String token,byte[] post,boolean image)throws IOException{
        // URL origin was constructed by ServerAddress; verify at the final credential boundary too.
        String actual=url.getProtocol()+"://"+url.getAuthority();
        if(!site.origin.equals(actual))throw new IOException("不允许跨站发送请求");
        HttpURLConnection c=(HttpURLConnection)url.openConnection();c.setConnectTimeout(9000);c.setReadTimeout(15000);
        c.setInstanceFollowRedirects(false);c.setUseCaches(false);
        c.setRequestProperty("Accept",image?"image/*":"application/json");c.setRequestProperty("User-Agent","SignalShore-Native-Android/1.0");
        if(token!=null&&!token.isEmpty()){if(!token.matches("[A-Za-z0-9._~+/=-]{20,512}"))throw new IOException("会话格式无效");c.setRequestProperty("Authorization","Bearer "+token);}
        try{
            if(post!=null){c.setRequestMethod("POST");c.setDoOutput(true);c.setFixedLengthStreamingMode(post.length);c.setRequestProperty("Content-Type","application/json; charset=utf-8");try(OutputStream os=c.getOutputStream()){os.write(post);}}
            int code=c.getResponseCode();if(code>=300&&code<=399)throw new IOException("站点返回了重定向。请直接连接最终 HTTPS 地址。");
            int cap=image?5*1024*1024:2*1024*1024;if(c.getContentLengthLong()>cap)throw new IOException("响应超过容量限制");
            InputStream input=code>=400?c.getErrorStream():c.getInputStream();
            try(InputStream in=input;ByteArrayOutputStream out=new ByteArrayOutputStream()){
                if(in!=null){byte[] part=new byte[8192];int n,total=0;while((n=in.read(part))!=-1){if(Thread.currentThread().isInterrupted())throw new InterruptedIOException();total+=n;if(total>cap)throw new IOException("响应超过容量限制");out.write(part,0,n);}}
                return new Reply(code,out.toByteArray(),c.getContentType());
            }
        }finally{c.disconnect();}
    }
}
