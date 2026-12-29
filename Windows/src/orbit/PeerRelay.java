package orbit;

import java.net.URI;
import java.net.http.*;
import java.time.Duration;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.*;

/** All lifecycle and receive callbacks are serialized onto the peer executor. */
final class PeerRelay implements Peers.Relay {
    private final ScheduledExecutorService loop;
    private final HttpClient http=HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(10))
        .followRedirects(HttpClient.Redirect.NEVER).build();
    private WebSocket socket;
    private int epoch, delay=3;
    private long last, cooldown;
    private Set<String> routes=Set.of();
    private BiConsumer<String,String> receive;
    private Consumer<Boolean> online;
    PeerRelay(ScheduledExecutorService loop){
        this.loop=loop;
        loop.scheduleWithFixedDelay(()->{
            if(socket!=null && System.nanoTime()-last>TimeUnit.SECONDS.toNanos(120))retry(epoch);
        },30,30,TimeUnit.SECONDS);
    }
    @Override public void listen(Set<String> channels,BiConsumer<String,String> inbound,Consumer<Boolean> status){
        if(routes.equals(channels))return;
        routes=Set.copyOf(channels);receive=inbound;online=status;
        ++epoch;drop();
        if(!routes.isEmpty())connect(epoch);
    }
    private void drop(){
        if(socket!=null)socket.abort();
        socket=null;
        online.accept(false);
    }
    private void retry(int id){
        if(id!=epoch)return;
        int next=++epoch;
        drop();
        loop.schedule(()->connect(next),delay,TimeUnit.SECONDS);
        delay=Math.min(300,delay*2);
    }
    private void connect(int id){
        if(id!=epoch || routes.isEmpty())return;
        long wait=cooldown-System.currentTimeMillis();
        if(wait>0){loop.schedule(()->connect(id),wait,TimeUnit.MILLISECONDS);return;}
        URI uri=URI.create("wss://ntfy.sh/"+String.join(",",routes)+"/ws?since=10m");
        http.newWebSocketBuilder().connectTimeout(Duration.ofSeconds(12)).buildAsync(uri,new WebSocket.Listener(){
            final StringBuilder buffer=new StringBuilder();
            public void onOpen(WebSocket ws) {
                loop.execute(()->{
                    if(id!=epoch){ws.abort();return;}
                    socket=ws;last=System.nanoTime();ws.request(1);
                });
            }
            public CompletionStage<?> onText(WebSocket ws,CharSequence data,boolean complete){
                if(buffer.length()+data.length()>16384){ws.abort();loop.execute(()->retry(id));return null;}
                buffer.append(data);
                if(!complete){ws.request(1);return null;}
                String line=buffer.toString();buffer.setLength(0);
                loop.execute(()->{
                    if(id!=epoch)return;
                    last=System.nanoTime();
                    try{
                        Map<?,?> event=UsageProtocol.Json.object(line);
                        if("open".equals(event.get("event"))){delay=3;online.accept(true);}
                        if("message".equals(event.get("event")) && event.get("topic") instanceof String topic
                           && routes.contains(topic) && event.get("message") instanceof String body && body.length()==92)
                            receive.accept(topic,body);
                    }catch(java.io.IOException ignored){}
                    ws.request(1);
                });
                return null;
            }
            public CompletionStage<?> onPing(WebSocket ws,java.nio.ByteBuffer payload){
                loop.execute(()->{if(id==epoch)last=System.nanoTime();});
                return WebSocket.Listener.super.onPing(ws,payload);
            }
            public CompletionStage<?> onClose(WebSocket ws,int code,String reason){loop.execute(()->retry(id));return null;}
            public void onError(WebSocket ws,Throwable t){loop.execute(()->retry(id));}
        }).whenComplete((ws,error)->{
            if(error!=null)loop.execute(()->{
                if(error.getCause() instanceof WebSocketHandshakeException h && h.getResponse().statusCode()==429)
                    cooldown=System.currentTimeMillis()+300000;
                retry(id);
            });
        });
    }
    @Override public boolean canPost(){return System.currentTimeMillis()>=cooldown;}
    public CompletableFuture<Boolean> post(String topic,String body){
        if(System.currentTimeMillis()<cooldown)return CompletableFuture.completedFuture(false);
        var request=HttpRequest.newBuilder(URI.create("https://ntfy.sh/"+topic))
            .timeout(Duration.ofSeconds(12)).header("Content-Type","text/plain").header("X-Firebase","no")
            .POST(HttpRequest.BodyPublishers.ofString(body)).build();
        return http.sendAsync(request,HttpResponse.BodyHandlers.discarding()).handleAsync((response,error)->{
            if(error!=null)return false;
            if(response.statusCode()==429){
                long wait=900;
                try{wait=response.headers().firstValueAsLong("Retry-After").orElse(900);}
                catch(NumberFormatException ignored){}
                cooldown=System.currentTimeMillis()+1000L*Math.max(60,Math.min(86400,wait));
            }
            return response.statusCode()/100==2;
        },loop);
    }
}
