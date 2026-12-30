package orbit;

import java.io.IOException;
import java.net.URI;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;

/** The only application requests are sign-in, sign-out, account kind and quota. */
final class UsageProtocol {
    private UsageProtocol() {}
    enum Action { CONNECT, REFRESH, LOGOUT }
    /** A named window is a session or a model limit, not described by its length alone. */
    record Window(double remaining, int minutes, long resetSeconds, String name) {
        static final String SESSION = "session";
        Window(double remaining, int minutes, long resetSeconds) { this(remaining, minutes, resetSeconds, ""); }
    }
    enum ErrorCode { SIGNED_OUT, UNAVAILABLE, UNSAFE, SERVICE, OUTDATED, UNSUPPORTED }
    static final class Failure extends IOException {
        private static final long serialVersionUID = 1;
        final ErrorCode kind;
        Failure(ErrorCode kind) { this.kind = kind; }
    }
    interface Channel {
        void send(String json) throws IOException;
        String read() throws IOException;
        void browse(URI destination) throws IOException;
    }
    private static final Set<String> HOSTS = Set.of("auth.openai.com", "auth0.openai.com", "auth.chatgpt.com", "chatgpt.com");
    static URI loginURL(String text) throws Failure {
        try {
            URI u = URI.create(text);
            if ("https".equals(u.getScheme()) && u.getHost() != null && HOSTS.contains(u.getHost())
                    && u.getHost().equals(u.getRawAuthority()) && u.getRawFragment() == null) return u;
        } catch (IllegalArgumentException ignored) { }
        throw new Failure(ErrorCode.UNSAFE);
    }

    static List<Window> exchange(Channel io, Action action) throws IOException {
        io.send("""
            {"method":"initialize","id":0,"params":{"clientInfo":{"name":"orbit","title":"Orbit","version":"1"}}}
            """.strip());
        await(io, 0, null);
        io.send("{\"method\":\"initialized\",\"params\":{}}");
        if (action == Action.LOGOUT) {
            io.send("{\"method\":\"account/logout\",\"id\":1}");
            await(io, 1, null);
            return List.of();
        }
        io.send("{\"method\":\"account/read\",\"id\":1,\"params\":{\"refreshToken\":false}}");
        Map<?, ?> result = await(io, 1, null);
        int next = 2;
        if (result.containsKey("account") && result.get("account") == null && action == Action.CONNECT) {
            io.send("{\"method\":\"account/login/start\",\"id\":2,\"params\":{\"type\":\"chatgpt\"}}");
            Map<?, ?> login = await(io, 2, null);
            if (!(login.get("authUrl") instanceof String url) || !(login.get("loginId") instanceof String id)
                    || id.isBlank()) throw new Failure(ErrorCode.UNSAFE);
            io.browse(loginURL(url));
            await(io, -1, id);
            next++;
        } else if (!(result.get("account") instanceof Map<?, ?> account) || !"chatgpt".equals(account.get("type"))) {
            throw new Failure(ErrorCode.SIGNED_OUT);
        }
        io.send("{\"method\":\"account/rateLimits/read\",\"id\":" + next + "}");
        return limits(await(io, next, null));
    }

    private static Map<?, ?> await(Channel io, int id, String login) throws IOException {
        for (int i = 0; i < 128; i++) {
            Map<?, ?> packet = Json.object(io.read());
            if (login != null) {
                if (!"account/login/completed".equals(packet.get("method"))
                        || !(packet.get("params") instanceof Map<?, ?> params) || !login.equals(params.get("loginId"))) continue;
                if (!Boolean.TRUE.equals(params.get("success"))) throw new Failure(ErrorCode.SIGNED_OUT);
                return Map.of();
            }
            if (packet.containsKey("method") || !(packet.get("id") instanceof Double value) || value != id) continue;
            if (packet.containsKey("error") || !(packet.get("result") instanceof Map<?, ?> result)) throw new Failure(ErrorCode.SERVICE);
            return result;
        }
        throw new Failure(ErrorCode.SERVICE);
    }

    static List<Window> limits(Map<?, ?> response) throws Failure {
        Object raw = response.get("rateLimits");
        if (response.get("rateLimitsByLimitId") instanceof Map<?, ?> all && all.containsKey("codex")) raw = all.get("codex");
        if (!(raw instanceof Map<?, ?> bucket) || (bucket.get("limitId") != null && !"codex".equals(bucket.get("limitId")))) {
            throw new Failure(ErrorCode.UNAVAILABLE);
        }
        List<Window> windows = new ArrayList<>(2);
        for (String key : List.of("primary", "secondary")) {
            if (!(bucket.get(key) instanceof Map<?, ?> part) || !(part.get("usedPercent") instanceof Number percent)) continue;
            double used = percent.doubleValue();
            if (!Double.isFinite(used) || used < 0) continue;
            long mins = bounded(part.get("windowDurationMins"), 525600);
            long reset = bounded(part.get("resetsAt"), 253402300799L);
            windows.add(new Window(Math.max(0, 100 - used), (int) mins, reset));
        }
        if (windows.isEmpty()) throw new Failure(ErrorCode.UNAVAILABLE);
        return List.copyOf(windows);
    }
    private static long bounded(Object o, long max) {
        return o instanceof Number n && n.doubleValue() == n.longValue() && n.longValue() >= 1 && n.longValue() <= max ? n.longValue() : 0;
    }

    /** Strict, bounded decoder for app-server lines. Never include payloads in errors. */
    static final class Json {
        private final String line;
        private int pos;
        private static final Pattern NUMBER = Pattern.compile("-?(?:0|[1-9][0-9]*)(?:[.][0-9]+)?(?:[Ee][+-]?[0-9]+)?");
        private Json(String line) { this.line = line; }
        static Map<?, ?> object(String line) throws Failure {
            if (line == null || line.length() > 1048576) throw new Failure(ErrorCode.SERVICE);
            Json j = new Json(line);
            Object value = j.value(0);
            j.space();
            if (j.pos != line.length() || !(value instanceof Map<?, ?> map)) throw new Failure(ErrorCode.SERVICE);
            return map;
        }
        private void space() { while (pos < line.length() && " \t\r\n".indexOf(line.charAt(pos)) >= 0) pos++; }
        private boolean eat(char c) {
            space();
            if (pos >= line.length() || line.charAt(pos) != c) return false;
            pos++;
            return true;
        }
        private Object value(int depth) throws Failure {
            if (depth > 32) throw new Failure(ErrorCode.SERVICE);
            if (eat('{')) {
                var result = new HashMap<String, Object>();
                if (eat('}')) return result;
                do {
                    if (!eat('"')) throw new Failure(ErrorCode.SERVICE);
                    String key = string();
                    if (result.containsKey(key) || !eat(':')) throw new Failure(ErrorCode.SERVICE);
                    result.put(key, value(depth + 1));
                } while (eat(','));
                if (!eat('}')) throw new Failure(ErrorCode.SERVICE);
                return result;
            }
            if (eat('[')) {
                var items = new ArrayList<Object>(); // A JSON null stays a null entry.
                if (!eat(']')) {
                    do { items.add(value(depth + 1)); } while (eat(','));
                    if (!eat(']')) throw new Failure(ErrorCode.SERVICE);
                }
                return items;
            }
            if (eat('"')) return string();
            if (line.startsWith("true", pos)) { pos += 4; return true; }
            if (line.startsWith("false", pos)) { pos += 5; return false; }
            if (line.startsWith("null", pos)) { pos += 4; return null; }
            var number = NUMBER.matcher(line).region(pos, line.length());
            if (!number.lookingAt()) throw new Failure(ErrorCode.SERVICE);
            pos = number.end();
            try { return Double.parseDouble(number.group()); }
            catch (NumberFormatException ignored) { throw new Failure(ErrorCode.SERVICE); }
        }
        private String string() throws Failure {
            StringBuilder value = new StringBuilder();
            while (pos < line.length()) {
                char c = line.charAt(pos++);
                if (c == '"') return value.toString();
                if (c < 32) break;
                if (c == '\\') {
                    if (pos == line.length()) break;
                    c = line.charAt(pos++);
                    if (c == 'u') {
                        int code = 0;
                        for (int i = 0; i < 4; i++) {
                            int digit = pos == line.length() ? -1 : Character.digit(line.charAt(pos++), 16);
                            if (digit < 0) throw new Failure(ErrorCode.SERVICE);
                            code = 16 * code + digit;
                        }
                        c = (char) code;
                    } else {
                        int index = "\"\\/bfnrt".indexOf(c);
                        if (index < 0) throw new Failure(ErrorCode.SERVICE);
                        c = "\"\\/\b\f\n\r\t".charAt(index);
                    }
                }
                value.append(c);
            }
            throw new Failure(ErrorCode.SERVICE);
        }
    }
}
