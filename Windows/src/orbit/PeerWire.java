package orbit;

import java.math.BigInteger;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.security.interfaces.XECPublicKey;
import java.security.spec.*;
import java.util.*;
import javax.crypto.*;
import javax.crypto.spec.*;

/** Interoperable with the CryptoKit client. Messages carry no account, alias or timer data. */
final class PeerWire {
    static final int REQUEST=1, YES=2, NO=3, REMOVE=4, WORK=5, BREAK=6, CLEAR=7;
    private static final SecureRandom random=new SecureRandom();
    static byte[] random(int n) { byte[] bytes=new byte[n]; random.nextBytes(bytes); return bytes; }
    static String format(byte[] bytes) {return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);}
    static byte[] parse(String text,int length) {
        if(text.length()!=(length*8+5)/6)throw new IllegalArgumentException();
        byte[] b=Base64.getUrlDecoder().decode(text);
        if(b.length!=length || !format(b).equals(text))throw new IllegalArgumentException();
        return b;
    }
    static byte[] ticket(String text,long now) {
        if(!text.startsWith("orbit1-"))throw new IllegalArgumentException();
        byte[] b=parse(text.substring(7),52);
        if(expiry(b)<=now || expiry(b)>now+630000)throw new IllegalArgumentException();
        return b;
    }
    static long expiry(byte[] bytes){return 1000L*Integer.toUnsignedLong(ByteBuffer.wrap(bytes).getInt());}
    private static byte[] ascii(String label) {return label.getBytes(StandardCharsets.US_ASCII);}
    private static byte[] mac(byte[] key,byte[] input) throws GeneralSecurityException {
        Mac h=Mac.getInstance("HmacSHA256");
        h.init(new SecretKeySpec(key,"HmacSHA256"));
        return h.doFinal(input);
    }
    // RFC 5869 extract and a single SHA-256 expand block.
    private static byte[] derive(byte[] key,byte[] salt,String info) throws GeneralSecurityException {
        return mac(mac(salt,key),ascii(info+"\001"));
    }
    private static byte[] direction(byte[] key,String info) throws GeneralSecurityException {
        return derive(key,ascii("orbit1"),info);
    }
    static String code(byte[] key) throws GeneralSecurityException {
        long n=Integer.toUnsignedLong(ByteBuffer.wrap(direction(key,"check")).getInt());
        return String.format(Locale.ROOT,"%06d",n%1000000L);
    }
    static final class Exchange {
        private final KeyPair pair;
        Exchange() throws GeneralSecurityException {
            pair=KeyPairGenerator.getInstance("X25519").generateKeyPair();
        }
        byte[] raw() {
            byte[] be=((XECPublicKey)pair.getPublic()).getU().toByteArray(),le=new byte[32];
            for(int i=0;i<Math.min(32,be.length);i++)le[i]=be[be.length-1-i];
            return le;
        }
        byte[] invite(long now){
            return ByteBuffer.allocate(52).putInt((int)(now/1000+600)).put(random(16)).put(raw()).array();
        }
        byte[] agreement(byte[] ticket,byte[] other) throws GeneralSecurityException {
            if(other.length!=32 || Arrays.equals(raw(),other))throw new InvalidKeyException();
            byte[] be=new byte[32];
            for(int i=0;i<32;i++)be[i]=other[31-i];
            var spec=new XECPublicKeySpec(NamedParameterSpec.X25519,new BigInteger(1,be));
            var ka=KeyAgreement.getInstance("X25519");
            ka.init(pair.getPrivate());
            ka.doPhase(KeyFactory.getInstance("X25519").generatePublic(spec),true);
            byte[] z=ka.generateSecret();
            try {
                if(Arrays.equals(z,new byte[32]))throw new InvalidKeyException();
                return derive(z,ticket,"orbit1/pair");
            } finally {Arrays.fill(z,(byte)0);}
        }
    }
    record Frame(int kind,long at,byte[] publicKey) {}
    static final class Channel {
        final String topic;
        private final String direction;
        private final SecretKeySpec key;
        Channel(byte[] root,String direction) throws GeneralSecurityException {
            this.direction=direction;
            topic="or1_"+format(Arrays.copyOf(direction(root,direction+"/topic"),24));
            key=new SecretKeySpec(direction(root,direction+"/key"),"AES");
        }
        private Cipher cipher(int mode,byte[] iv) throws GeneralSecurityException {
            Cipher c=Cipher.getInstance("AES/GCM/NoPadding");
            c.init(mode,key,new GCMParameterSpec(128,iv));
            c.updateAAD(ascii(topic));
            return c;
        }
        String seal(int kind,long now,byte[] publicKey) throws GeneralSecurityException {
            byte[] iv=random(12);
            byte[] data=ByteBuffer.allocate(41).put((byte)kind).putLong(now)
                .put(kind==REQUEST?publicKey:new byte[32]).array();
            byte[] sealed=cipher(Cipher.ENCRYPT_MODE,iv).doFinal(data);
            return format(ByteBuffer.allocate(69).put(iv).put(sealed).array());
        }
        Frame open(String packet,long now,long seen) throws GeneralSecurityException {
            byte[] raw=parse(packet,69);
            var c=cipher(Cipher.DECRYPT_MODE,Arrays.copyOf(raw,12));
            ByteBuffer clear=ByteBuffer.wrap(c.doFinal(raw,12,57));
            int kind=clear.get();
            long at=clear.getLong();
            byte[] pub=new byte[32];clear.get(pub);
            if(kind<REQUEST||kind>CLEAR||at<=seen||at>now+30000||at<=now-(kind==WORK||kind==BREAK?300000:600000)
               ||(kind==REQUEST)!=direction.equals("join")||((kind==YES||kind==NO)&&!direction.equals("ab"))
               ||(kind!=REQUEST&&!Arrays.equals(pub,new byte[32])))throw new IllegalArgumentException();
            return new Frame(kind,at,pub);
        }
    }
}
