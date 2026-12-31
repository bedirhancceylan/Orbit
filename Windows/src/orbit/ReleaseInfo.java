package orbit;

import java.io.*;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.*;
import java.security.spec.X509EncodedKeySpec;
import java.util.*;
import java.util.jar.JarFile;
import java.util.regex.Pattern;

/** The installed JAR is the trust root. No file in a download can introduce a signing key or URL. */
record ReleaseInfo(int build, String version, int bytes, String sha256) {
    static final String PRODUCT="local.kiyi.desktop.windows";
    static final String STAMP="META-INF/orbit-update.properties";
    static final String JSON="Orbit-Windows.json", ZIP="Orbit-Windows.zip";
    static final int MAX_JSON=16*1024, MAX_ZIP=192*1024*1024;

    record Stamp(int build,String version,String pin) {
        static Stamp make(String build,String version,String pin) throws IOException {
            validateVersion(version);
            publicKey(pin);
            return new Stamp(positive(build),version,pin);
        }
        static Stamp read(Path jar) throws IOException {
            try(var archive=new JarFile(jar.toFile(),false)) {
                var entry=archive.getJarEntry(STAMP);
                require(entry!=null && entry.getSize()>0 && entry.getSize()<1024);
                var values=new Properties();
                try(var in=archive.getInputStream(entry)){values.load(in);}
                require(PRODUCT.equals(values.getProperty("product")));
                return make(values.getProperty("build"),values.getProperty("version"),values.getProperty("pin"));
            }
        }
    }

    static void require(boolean ok) throws IOException {
        if(!ok)throw new IOException("Invalid Orbit update");
    }
    /** Versions up to 125 share the name 4.4.0. Since then the build is its last part. */
    static String name(String version,int build){return version.endsWith("."+build)?version:version+" ("+build+")";}
    String name(){return name(version,build);}
    private static void validateVersion(String version)throws IOException{
        require(version!=null && version.matches("[0-9]{1,9}([.][0-9]{1,9}){0,2}"));
    }
    private static int positive(String text)throws IOException{
        require(text!=null && text.matches("[1-9][0-9]{0,9}"));
        long value=Long.parseLong(text);
        require(value<=Integer.MAX_VALUE);
        return (int)value;
    }
    private static byte[] base64(String text)throws IOException{
        require(text!=null);
        try {
            byte[] raw=Base64.getDecoder().decode(text);
            require(Base64.getEncoder().encodeToString(raw).equals(text));
            return raw;
        } catch(IllegalArgumentException ex){throw new IOException(ex);}
    }
    private static PublicKey publicKey(String pin)throws IOException{
        byte[] raw=base64(pin);
        require(raw.length==32);
        boolean distinct=false;
        for(byte b:raw)if(b!=raw[0])distinct=true;
        require(distinct);
        try {
            // RFC 8410 SubjectPublicKeyInfo for a raw Ed25519 public key.
            byte[] header=HexFormat.of().parseHex("302a300506032b6570032100");
            byte[] spki=ByteBuffer.allocate(header.length+32).put(header).put(raw).array();
            return KeyFactory.getInstance("Ed25519").generatePublic(new X509EncodedKeySpec(spki));
        } catch(GeneralSecurityException ex){throw new IOException(ex);}
    }

    // Deliberately only the two flat, ASCII objects of the release contract.
    // Reject duplicate names, fractional/exponential numbers and type coercion.
    private static final Pattern FIELD=Pattern.compile(
        "\\s*\"([A-Za-z0-9]+)\"\\s*:\\s*(?:\"([A-Za-z0-9.+/=_-]++)\"|([1-9][0-9]{0,9}))\\s*([,}])");
    private static Map<String,String> fields(byte[] bytes,Set<String> text,Set<String> numbers)throws IOException{
        require(bytes.length>0 && bytes.length<=MAX_JSON);
        String input=new String(bytes,StandardCharsets.UTF_8).replace("\\/","/").strip();
        require(input.startsWith("{"));
        Map<String,String> result=new HashMap<>();
        var matcher=FIELD.matcher(input);
        int pos=1;
        do {
            require(matcher.region(pos,input.length()).lookingAt());
            String key=matcher.group(1);
            boolean quoted=matcher.group(2)!=null;
            require((quoted?text:numbers).contains(key));
            require(result.put(key,matcher.group(quoted?2:3))==null);
            pos=matcher.end();
        }while(matcher.group(4).equals(","));
        require(pos==input.length() && result.size()==text.size()+numbers.size());
        return result;
    }

    static ReleaseInfo verified(byte[] wire,Stamp installed)throws IOException{
        var envelope=fields(wire,Set.of("payload","signature"),Set.of());
        byte[] payload=base64(envelope.get("payload")), signature=base64(envelope.get("signature"));
        require(signature.length==64);
        try {
            var check=Signature.getInstance("Ed25519");
            check.initVerify(publicKey(installed.pin));
            check.update(payload);
            require(check.verify(signature));
        } catch(GeneralSecurityException ex){throw new IOException(ex);}
        var data=fields(payload,Set.of("product","version","archive","sha256"),Set.of("schema","build","byteCount"));
        int build=positive(data.get("build")),bytes=positive(data.get("byteCount"));
        require("1".equals(data.get("schema")) && PRODUCT.equals(data.get("product")));
        require(ZIP.equals(data.get("archive")) && bytes<=MAX_ZIP && data.get("sha256").matches("[a-f0-9]{64}"));
        validateVersion(data.get("version"));
        return new ReleaseInfo(build,data.get("version"),bytes,data.get("sha256"));
    }
    boolean newerThan(Stamp installed){return installed.build>0 && build>installed.build;}
    void checkCandidate(Path jar, Stamp installed)throws IOException{
        require(newerThan(installed) && new Stamp(build,version,installed.pin).equals(Stamp.read(jar)));
    }
    static String digest(Path file)throws IOException{
        try {
            var sha=MessageDigest.getInstance("SHA-256");
            try(var in=Files.newInputStream(file,LinkOption.NOFOLLOW_LINKS);
                var out=new DigestOutputStream(OutputStream.nullOutputStream(),sha)){in.transferTo(out);}
            return HexFormat.of().formatHex(sha.digest());
        } catch(NoSuchAlgorithmException ex){throw new IOException(ex);}
    }
    void checkZip(Path file)throws IOException{
        require(Files.isRegularFile(file,LinkOption.NOFOLLOW_LINKS)&&Files.size(file)==bytes&&sha256.equals(digest(file)));
    }
}
