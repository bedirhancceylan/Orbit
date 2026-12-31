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
    // The service clock belongs to one WebSocket. Neither device's wall
    // clock can distinguish backlog from a new status after a reconnect.
    static final class Events {
        private int epoch;
        private long opened,attempt;
        private boolean startedAttempt;
        void attempting(long mark){attempt=mark;startedAttempt=true;}
        boolean startedAfter(long boundary){return startedAttempt&&attempt-boundary>=0;}
        private boolean started,returning,reconnected;
        private Peers.ServiceTime time=Peers.ServiceTime.NONE;
        void reset(int next,boolean retry){
            returning=retry&&(started||returning);
            epoch=next;startedAttempt=false;started=false;reconnected=false;opened=0;time=Peers.ServiceTime.NONE;
        }
        Peers.ServiceTime time(){return time;}
        boolean reconnected(){return reconnected;}
        private static long seconds(Object value){
            if(!(value instanceof Number n))return 0;
            double x=n.doubleValue();
            return x>0&&x<=253402300799L&&x==Math.rint(x)?(long)x:0;
        }
        void accept(int id,String line,Set<String> routes,BiConsumer<String,String> receive,Consumer<Boolean> online){
            if(id!=epoch||line.length()>16384)return;
            try{
                Map<?,?> e=UsageProtocol.Json.object(line);
                long second=seconds(e.get("time"));
                if("open".equals(e.get("event"))){
                    if(started){
                        // Two contradictory opens do not establish a baseline.
                        if(opened!=second)opened=0;
                        return;
                    }
                    started=true;opened=second;reconnected=returning;returning=false;
                    online.accept(true);
                }else if("message".equals(e.get("event"))&&e.get("topic") instanceof String topic
                        &&routes.contains(topic)&&e.get("message") instanceof String body&&body.length()==92){
                    // Handshake, removal and clear must reach the existing
                    // decoder even when service timing is missing or malformed.
                    var prior=time;time=new Peers.ServiceTime(opened,second);
                    try{receive.accept(topic,body);}finally{time=id==epoch?prior:Peers.ServiceTime.NONE;}
                }
            }catch(java.io.IOException ignored){/* malformed service event */}
        }
    }
    private final Events events=new Events();
    @Override public Peers.ServiceTime serviceTime(){return events.time();}
    @Override public boolean reconnected(){return events.reconnected();}
    private WebSocket socket;
    private CompletableFuture<WebSocket> opening;
    private long retryAfter;
    private int epoch, delay=3;
    private long last, cooldown;
    // Waiting must not depend on a wall clock that can be set back by days.
    private final long began=System.nanoTime();
    private long elapsed(){return TimeUnit.NANOSECONDS.toMillis(System.nanoTime()-began);}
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
        ++epoch;events.reset(epoch,false);drop();
        if(!routes.isEmpty())connect(epoch);
    }
    @Override public void resume(long boundary){
        if(routes.isEmpty()||events.startedAfter(boundary))return;
        ++epoch;events.reset(epoch,false);drop();connect(epoch);
    }
    private void drop(){
        if(opening!=null)opening.cancel(true);
        opening=null;
        if(socket!=null)socket.abort();
        socket=null;
        online.accept(false);
    }
    private void retry(int id){
        if(id!=epoch)return;
        int next=++epoch;
        events.reset(next,true);drop();
        retryAfter=elapsed()+delay*1000L;
        loop.schedule(()->connect(next),delay,TimeUnit.SECONDS);
        delay=Math.min(300,delay*2);
    }
    private void connect(int id){
        if(id!=epoch || routes.isEmpty())return;
        long wait=Math.max(cooldown,retryAfter)-elapsed();
        if(wait>0){loop.schedule(()->connect(id),wait,TimeUnit.MILLISECONDS);return;}
        URI uri=URI.create("wss://ntfy.sh/"+String.join(",",routes)+"/ws?since=10m");
        events.attempting(System.nanoTime());
        opening=http.newWebSocketBuilder().connectTimeout(Duration.ofSeconds(12)).buildAsync(uri,new WebSocket.Listener(){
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
                    events.accept(id,line,routes,receive,on->{delay=3;online.accept(on);});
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
        });
        opening.whenComplete((ws,error)->{
            if(error!=null)loop.execute(()->{
                if(id!=epoch)return;
                if(error.getCause() instanceof WebSocketHandshakeException h && h.getResponse().statusCode()==429)
                    cooldown=elapsed()+300000;
                retry(id);
            });
        });
    }
    @Override public boolean canPost(){return elapsed()>=cooldown;}
    public CompletableFuture<Boolean> post(String topic,String body){
        if(elapsed()<cooldown)return CompletableFuture.completedFuture(false);
        var request=HttpRequest.newBuilder(URI.create("https://ntfy.sh/"+topic))
            .timeout(Duration.ofSeconds(12)).header("Content-Type","text/plain").header("X-Firebase","no")
            .POST(HttpRequest.BodyPublishers.ofString(body)).build();
        return http.sendAsync(request,HttpResponse.BodyHandlers.discarding()).handleAsync((response,error)->{
            if(error!=null)return false;
            if(response.statusCode()==429){
                long wait=900;
                try{wait=response.headers().firstValueAsLong("Retry-After").orElse(900);}
                catch(NumberFormatException ignored){}
                cooldown=elapsed()+1000L*Math.max(60,Math.min(86400,wait));
            }
            return response.statusCode()/100==2;
        },loop);
    }
}
