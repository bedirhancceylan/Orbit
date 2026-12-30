package orbit;

import java.io.*;
import java.net.URI;
import java.net.http.*;
import java.nio.file.*;
import java.time.Duration;
import java.util.concurrent.*;

import static orbit.ReleaseInfo.*;

/** Account-free and cookie-free. Neither JSON nor a redirect can supply an arbitrary host. */
final class ReleaseChannel {
    static final String ROOT="/bedirhancceylan/Orbit/releases/";
    static URI source(ReleaseInfo release) {
        String asset=release==null?"latest/download/"+JSON:"download/orbit-mac-"+release.build()+"/"+ZIP;
        return URI.create("https://github.com"+ROOT+asset);
    }
    static boolean allowed(URI url,ReleaseInfo release){
        if(!"https".equals(url.getScheme()) || url.getRawFragment()!=null || url.getHost()==null ||
            !url.getHost().equals(url.getRawAuthority()))return false;
        if("release-assets.githubusercontent.com".equals(url.getHost()))
            return url.getRawPath().matches("/github-production-release-asset/[0-9]+/[A-Za-z0-9-]+");
        if(!"github.com".equals(url.getHost()) || url.getRawQuery()!=null)return false;
        return source(release).getRawPath().equals(url.getRawPath()) ||
            release==null && url.getRawPath().matches(ROOT+"download/orbit-mac-[1-9][0-9]{0,9}/Orbit-Windows[.]json");
    }

    static byte[] latest()throws IOException,InterruptedException{
        var out=new ByteArrayOutputStream();
        fetch(null,out);
        return out.toByteArray();
    }
    static void download(ReleaseInfo release,Path to)throws IOException,InterruptedException{
        try(var out=Files.newOutputStream(to,StandardOpenOption.CREATE_NEW)){fetch(release,out);}
        release.checkZip(to);
    }
    private static void fetch(ReleaseInfo release,OutputStream out)throws IOException,InterruptedException{
        var client=HttpClient.newBuilder().followRedirects(HttpClient.Redirect.NEVER)
            .connectTimeout(Duration.ofSeconds(12)).build();
        URI address=source(release);
        int limit=release==null?MAX_JSON:release.bytes();
        for(int count=0;count<5;count++){
            require(allowed(address,release));
            var request=HttpRequest.newBuilder(address).timeout(Duration.ofSeconds(25))
                .header("User-Agent","Orbit-Windows-Updater").GET().build();
            var response=client.send(request,HttpResponse.BodyHandlers.ofInputStream());
            try(var body=response.body()){
                int status=response.statusCode();
                if(status==404 && release==null)throw new FileNotFoundException();
                if(status==301||status==302||status==303||status==307||status==308){
                    URI target=address.resolve(response.headers().firstValue("Location").orElseThrow(IOException::new));
                    require(allowed(target,release));
                    address=target;
                    continue;
                }
                require(status==200 && response.headers().firstValueAsLong("Content-Length").orElse(0)<=limit);
                // HttpClient's timeout ends at headers with ofInputStream.
                var watchdog=Executors.newSingleThreadScheduledExecutor(r->{
                    var t=new Thread(r,"Orbit update timeout");t.setDaemon(true);return t;
                });
                try{
                    watchdog.schedule(()->{try{body.close();}catch(IOException ignored){}},release==null?25:240,TimeUnit.SECONDS);
                    boundedCopy(body,out,limit);
                }finally{watchdog.shutdownNow();}
                return;
            }
        }
        throw new IOException("Too many redirects");
    }
    static int boundedCopy(InputStream input,OutputStream output,int limit)throws IOException{
        int count=0;
        byte[] buffer=new byte[32768];
        for(int n;(n=input.read(buffer))!=-1;){
            require(n<=limit-count);
            output.write(buffer,0,n);
            count+=n;
        }
        return count;
    }
}
