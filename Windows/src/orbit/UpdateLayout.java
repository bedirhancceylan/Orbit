package orbit;

import java.io.*;
import java.nio.file.*;
import java.nio.file.attribute.BasicFileAttributes;
import java.security.*;
import java.util.*;
import java.util.zip.*;

import static java.nio.file.LinkOption.NOFOLLOW_LINKS;
import static orbit.ReleaseInfo.*;

/** Two supported ZIP layouts. Never rename the enclosing folder of a portable JAR. */
record UpdateLayout(Path target,boolean portable,Stamp stamp,String trustedJar) {
    static boolean windows(){
        return !java.awt.GraphicsEnvironment.isHeadless() && System.getProperty("os.name","").startsWith("Windows");
    }
    static Path runningJar()throws IOException{
        try{
            return Path.of(Orbit.class.getProtectionDomain().getCodeSource().getLocation().toURI())
                .toAbsolutePath().normalize();
        }catch(Exception ex){throw new IOException(ex);}
    }
    static UpdateLayout identify(Path jar)throws IOException{
        regular(jar);
        require(jar.getFileName().toString().equals("Orbit.jar"));
        var parent=jar.getParent();
        boolean portable=Files.isRegularFile(parent.resolve("Orbit.cmd"),NOFOLLOW_LINKS);
        Path target=portable?jar:parent.getParent();
        if(!portable){
            require(target!=null && target.getFileName()!=null && target.getFileName().toString().equals("Orbit"));
            require(target.resolve("app/Orbit.jar").equals(jar));
            nativeFiles(target);
        }
        return new UpdateLayout(target,portable,Stamp.read(jar),digest(jar));
    }
    Path jar(Path item){return portable?item:item.resolve("app/Orbit.jar");}
    Path parent(){return target.getParent();}
    static void nativeFiles(Path root)throws IOException{
        for(String file:List.of("Orbit.exe","app/Orbit.cfg","app/Orbit.jar","runtime/bin/javaw.exe","runtime/bin/server/jvm.dll"))
            regular(root.resolve(file));
    }
    static BasicFileAttributes plain(Path item)throws IOException{
        var attrs=Files.readAttributes(item,BasicFileAttributes.class,NOFOLLOW_LINKS);
        require(!attrs.isOther() && !attrs.isSymbolicLink() && (attrs.isRegularFile() || attrs.isDirectory()));
        return attrs;
    }
    static void regular(Path item)throws IOException{require(plain(item).isRegularFile());}
    static void localDirectory(Path path)throws IOException{
        require(path!=null && path.isAbsolute() && path.normalize().equals(path) && !path.toString().startsWith("\\\\"));
        for(Path p=path;p!=null;p=p.getParent())require(plain(p).isDirectory());
        require(path.toRealPath().equals(path));
    }
    void writable(Path data)throws IOException{
        localDirectory(parent());
        localDirectory(data);
        localDirectory(jar(target).getParent());
        require(trustedJar.equals(digest(jar(target))));
        require(!target.startsWith(data) && !data.startsWith(target));
        require(Files.isWritable(parent()) && Files.isWritable(target) && Files.isWritable(data));
        if(!portable){
            // Only manage dedicated app images. Never replace another directory
            // that happens to contain a copy of Orbit.jar.
            try(var entries=Files.newDirectoryStream(target)){
                for(var entry:entries){
                    require(Set.of("Orbit.exe","app","runtime").contains(entry.getFileName().toString()));
                    plain(entry);
                }
            }
        }
        if(windows()){
            var owner=Files.getOwner(data,NOFOLLOW_LINKS);
            for(Path file:List.of(parent(),target,jar(target)))require(owner.equals(Files.getOwner(file,NOFOLLOW_LINKS)));
        }
    }
    Path workspace(Path data)throws IOException{
        writable(data);
        Path dir=Files.createDirectory(parent().resolve(".orbit-update-"+UUID.randomUUID()));
        try{
            localDirectory(dir);
            Path probe=Files.createFile(dir.resolve("write-check"));
            Files.delete(Files.move(probe,dir.resolve("rename-check"),StandardCopyOption.ATOMIC_MOVE));
            return dir;
        }catch(IOException ex){delete(dir);throw ex;}
    }
    static void delete(Path dir){
        // All callers own a random work directory. Never follow directory links.
        try {
            var attrs=Files.readAttributes(dir,BasicFileAttributes.class,NOFOLLOW_LINKS);
            if(attrs.isDirectory()&&!attrs.isOther()&&!attrs.isSymbolicLink()){
                try(var entries=Files.newDirectoryStream(dir)){for(var child:entries)delete(child);}
            }
            Files.deleteIfExists(dir);
        }catch(IOException ignored){/* A locked file stays in the recovery directory. */}
    }

    private static String name(ZipEntry entry)throws IOException{
        String path=entry.getName().replace('\\','/');
        if(path.endsWith("/"))path=path.substring(0,path.length()-1);
        require(path.equals("Orbit")||path.startsWith("Orbit/"));
        require(path.length()<=320);
        for(String part:path.split("/",-1)){
            require(part.matches("[a-zA-Z0-9_.+@() -]{1,120}") && !part.endsWith(".") && !part.endsWith(" "));
            String stem=part.split("[.]",-1)[0].trim();
            require(!stem.matches("(?i)CON|PRN|AUX|NUL|COM[0-9]|LPT[0-9]"));
        }
        return path;
    }

    /** Hash the exact bytes being extracted, including the central directory.
     * Files are never executable inputs until the entire signed archive matches. */
    static Map<String,String> extract(Path archive,Path out,ReleaseInfo release,Stamp stamp)throws IOException{
        release.checkZip(archive);
        require(release.newerThan(stamp));
        Files.createDirectory(out);
        var names=new HashSet<String>();
        var hashes=new HashMap<String,String>();
        int remaining=640*1024*1024;
        try {
            var sha=MessageDigest.getInstance("SHA-256");
            try(var input=new DigestInputStream(Files.newInputStream(archive,NOFOLLOW_LINKS),sha);
                var zip=new ZipInputStream(input)){
                ZipEntry entry;
                while((entry=zip.getNextEntry())!=null){
                    String name=name(entry);
                    require(names.size()<6000 && names.add(name.toLowerCase(Locale.ROOT)));
                    Path dest=out.resolve(name).normalize();
                    require(dest.startsWith(out.resolve("Orbit")));
                    if(entry.getName().replace('\\','/').endsWith("/")){
                        require(zip.read()==-1);
                        Files.createDirectories(dest);
                    }else{
                        require(name.startsWith("Orbit/"));
                        Files.createDirectories(dest.getParent());
                        var content=MessageDigest.getInstance("SHA-256");
                        try(var output=new DigestOutputStream(Files.newOutputStream(dest,StandardOpenOption.CREATE_NEW),content)){
                            remaining-=ReleaseChannel.boundedCopy(zip,output,remaining);
                        }
                        hashes.put(name.substring("Orbit/".length()),HexFormat.of().formatHex(content.digest()));
                    }
                    zip.closeEntry();
                }
                input.transferTo(OutputStream.nullOutputStream());
            }
            require(HexFormat.of().formatHex(sha.digest()).equals(release.sha256()));
        }catch(NoSuchAlgorithmException ex){throw new IOException(ex);}
        Path root=out.resolve("Orbit");
        nativeFiles(root);
        release.checkCandidate(root.resolve("app/Orbit.jar"),stamp);
        verifyFiles(root,hashes);
        return Map.copyOf(hashes);
    }
    static Map<String,String> fingerprint(Path base)throws IOException{
        localDirectory(base);
        var hashes=new HashMap<String,String>();
        try(var walk=Files.walk(base)){
            for(Iterator<Path> it=walk.iterator();it.hasNext();){
                Path next=it.next();
                if(plain(next).isDirectory())continue;
                String key=base.relativize(next).toString().replace('\\','/');
                hashes.put(key,digest(next));
            }
        }catch(UncheckedIOException ex){throw ex.getCause();}
        return Map.copyOf(hashes);
    }
    static void verifyFiles(Path base,Map<String,String> expected)throws IOException{
        require(expected.equals(fingerprint(base)));
    }
    Map<String,String> installedFiles()throws IOException{
        return portable?Map.of("app/Orbit.jar",digest(target)):fingerprint(target);
    }
    void verifyCurrent(ReleaseInfo release,Map<String,String> hashes)throws IOException{
        if(portable)require(digest(target).equals(hashes.get("app/Orbit.jar")));
        else verifyFiles(target,hashes);
        release.checkCandidate(jar(target),stamp);
    }
}
