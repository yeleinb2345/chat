package org.signalshore.studio;

import android.content.*;
import android.security.keystore.*;
import android.util.Base64;
import java.nio.charset.StandardCharsets;
import java.security.KeyStore;
import javax.crypto.*;
import javax.crypto.spec.GCMParameterSpec;

/** Private per-install AES key. Origin is authenticated as GCM associated data. */
final class Vault {
    private static final String KEY="org.signalshore.studio.sessions.v1";
    private final SharedPreferences prefs;
    Vault(Context c){prefs=c.getSharedPreferences("shore.auth.v1",Context.MODE_PRIVATE);}
    private synchronized javax.crypto.SecretKey key()throws Exception{
        KeyStore store=KeyStore.getInstance("AndroidKeyStore");store.load(null);
        if(store.containsAlias(KEY))return (javax.crypto.SecretKey)store.getKey(KEY,null);
        KeyGenerator k=KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES,"AndroidKeyStore");
        k.init(new KeyGenParameterSpec.Builder(KEY,KeyProperties.PURPOSE_ENCRYPT|KeyProperties.PURPOSE_DECRYPT).setKeySize(256).setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build());return k.generateKey();
    }
    void save(ServerAddress s,String value)throws Exception{
        if(!value.matches("[A-Za-z0-9._~+/=-]{20,512}"))throw new Exception("无效会话");
        Cipher cipher=Cipher.getInstance("AES/GCM/NoPadding");cipher.init(Cipher.ENCRYPT_MODE,key());cipher.updateAAD(s.origin.getBytes(StandardCharsets.UTF_8));
        String enc=Base64.encodeToString(cipher.getIV(),Base64.NO_WRAP)+":"+Base64.encodeToString(cipher.doFinal(value.getBytes(StandardCharsets.UTF_8)),Base64.NO_WRAP);
        if(!prefs.edit().putString(s.scope(),enc).commit())throw new Exception("无法保存本机会话");
    }
    String load(ServerAddress s){
        try{String v=prefs.getString(s.scope(),"");if(v.isEmpty())return "";String[] a=v.split(":",2);Cipher cipher=Cipher.getInstance("AES/GCM/NoPadding");
            cipher.init(Cipher.DECRYPT_MODE,key(),new GCMParameterSpec(128,Base64.decode(a[0],Base64.NO_WRAP)));cipher.updateAAD(s.origin.getBytes(StandardCharsets.UTF_8));
            return new String(cipher.doFinal(Base64.decode(a[1],Base64.NO_WRAP)),StandardCharsets.UTF_8);
        }catch(Exception e){remove(s);return "";}
    }
    void remove(ServerAddress s){prefs.edit().remove(s.scope()).commit();}
}
