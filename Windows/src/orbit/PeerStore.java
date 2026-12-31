package orbit;

import java.io.*;
import java.nio.channels.FileChannel;
import java.nio.file.*;
import java.nio.file.attribute.*;
import java.util.*;

/** Keep pairing material out of exportable boards. Never fall back to a shared file. */
class PeerStore {
    private final Path file,aside;
    private final Map<String,String> cache=new HashMap<>();
    private static final boolean windows=System.getProperty("os.name","").startsWith("Windows");
    String wrap(byte[] k)throws Exception{
        String id=PeerWire.format(k);
        if(!windows)return id; // Unix test runner uses a private 0600 file.
        String value=cache.get(id);
        if(value==null){
            value=protect(Base64.getEncoder().encodeToString(k),true);
            cache.put(id,value);
        }
        return value;
    }
    byte[] unwrap(String value)throws Exception{
        if(!windows)return PeerWire.parse(value,32);
        byte[] key=Base64.getDecoder().decode(protect(value,false));
        if(key.length!=32)throw new IOException();
        cache.put(PeerWire.format(key),value);
        return key;
    }
    private static String protect(String input,boolean seal)throws Exception{
        if(input.length()>4096)throw new IOException();
        Path root=Path.of(System.getenv("SystemRoot"));
        if(!root.isAbsolute())throw new IOException();
        Path exe=root.resolve("System32/WindowsPowerShell/v1.0/powershell.exe");
        String operation=seal?"Protect":"Unprotect";
        // Fixed script, binary material via stdin only. DPAPI binds it to this Windows profile.
        String script="$ErrorActionPreference='Stop'; Add-Type -AssemblyName System.Security;"+
            "$data=[Convert]::FromBase64String([Console]::ReadLine());"+
            "$r=[Security.Cryptography.ProtectedData]::"+operation+
            "($data,$null,[Security.Cryptography.DataProtectionScope]::CurrentUser);"+
            "[Console]::Write([Convert]::ToBase64String($r))";
        var command=new ProcessBuilder(exe.toString(),"-NoLogo","-NoProfile","-NonInteractive","-WindowStyle","Hidden","-Command",script);
        command.directory(root.toFile());
        command.environment().put("PSModulePath",exe.resolveSibling("Modules").toString());
        command.redirectError(ProcessBuilder.Redirect.DISCARD);
        Process proc=command.start();
        try{
            try(var out=proc.getOutputStream()){out.write((input+"\n").getBytes(java.nio.charset.StandardCharsets.US_ASCII));}
            if(!proc.waitFor(8,java.util.concurrent.TimeUnit.SECONDS)||proc.exitValue()!=0)throw new IOException();
            String value=new String(proc.getInputStream().readNBytes(4097),java.nio.charset.StandardCharsets.US_ASCII).strip();
            if(value.length()>4096||value.isBlank())throw new IOException();
            Base64.getDecoder().decode(value);
            return value;
        }finally{proc.destroyForcibly();}
    }
    PeerStore(Path home){
        file=home.resolve("nearby.local");
        // Beside the folder, so a folder that refuses changes cannot refuse this too.
        aside=home.resolveSibling(home.getFileName()+".nearby-off");
    }
    private boolean readOnly()throws IOException{
        if(windows)return Files.readAttributes(file,DosFileAttributes.class,LinkOption.NOFOLLOW_LINKS).isReadOnly();
        return !Files.getPosixFilePermissions(file,LinkOption.NOFOLLOW_LINKS).contains(PosixFilePermission.OWNER_WRITE);
    }
    private void readOnly(boolean value)throws IOException{
        if(!Files.isRegularFile(file,LinkOption.NOFOLLOW_LINKS))throw new IOException();
        if(windows)Files.setAttribute(file,"dos:readonly",value);
        else Files.setPosixFilePermissions(file,PosixFilePermissions.fromString(value?"r--------":"rw-------"));
    }
    /** Marks a withdrawal the pair file could not take. A read-only file needs neither free
        space nor a writable folder, and Windows lets no older build replace it, which each of
        them does before it sends anything. Only if that fails, an empty file beside the folder
        says the same. Neither holds a name, key or identifier. */
    boolean withhold(){
        try{readOnly(true);if(readOnly())return true;}catch(IOException refused){/* Try the other place. */}
        try{
            if(Files.notExists(aside,LinkOption.NOFOLLOW_LINKS))Files.createFile(aside);
            return true;
        }catch(IOException refused){return false;}
    }
    boolean withheld(){
        try{if(Files.exists(file,LinkOption.NOFOLLOW_LINKS)&&readOnly())return true;}
        catch(IOException unknown){return true;}
        return Files.exists(aside,LinkOption.NOFOLLOW_LINKS);
    }
    Properties read() throws IOException{
        Properties p=new Properties();
        if(Files.notExists(file,LinkOption.NOFOLLOW_LINKS))return p;
        if(!Files.isRegularFile(file,LinkOption.NOFOLLOW_LINKS)||Files.size(file)>16384)throw new IOException();
        try(InputStream in=Files.newInputStream(file,LinkOption.NOFOLLOW_LINKS)){p.load(in);}
        return p;
    }
    void write(Properties p)throws IOException{
        Path tmp=Files.createTempFile(file.getParent(),".nearby-",".tmp");
        try{
            if(!windows)Files.setPosixFilePermissions(tmp,PosixFilePermissions.fromString("rw-------"));
            // Windows inherits the current profile's LocalAppData permissions. Keys use DPAPI.
            try(OutputStream out=Files.newOutputStream(tmp,LinkOption.NOFOLLOW_LINKS)){p.store(out,null);}
            try(FileChannel channel=FileChannel.open(tmp,StandardOpenOption.WRITE)){channel.force(true);}
            // Windows does not replace a read-only file. The other mark covers the moment without this one.
            boolean marked=windows&&Files.exists(file,LinkOption.NOFOLLOW_LINKS)&&readOnly();
            if(marked){
                try{Files.createFile(aside);}catch(IOException exists){/* The moment is short. */}
                readOnly(false);
            }
            try{Files.move(tmp,file,StandardCopyOption.REPLACE_EXISTING,StandardCopyOption.ATOMIC_MOVE);}
            catch(IOException refused){if(marked)readOnly(true);throw refused;}
            try{Files.deleteIfExists(aside);}catch(IOException kept){/* The next start shares nothing. */}
            cache.values().removeIf(value->!p.containsValue(value));
        }finally{Files.deleteIfExists(tmp);}
    }
}
