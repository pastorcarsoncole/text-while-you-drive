import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Paths;

/**
 * Proves the exact bundled DrivingEngine.js behaves the same under
 * Rhino (the Android build's JS runtime) as it does under Node
 * (harness-driving.js) and JavaScriptCore (iOS). Replays the core
 * walk — including every honesty check — through the engine's JSON
 * doors only, the same doors both shells use.
 *
 * Run by build.sh on every build. Exit 1 on any failure.
 */
public final class RhinoHarness {

    static int pass = 0, fail = 0;

    static void ok(String name, boolean cond, String extra) {
        if (cond) { pass++; }
        else { fail++; System.out.println("FAIL: " + name + (extra == null ? "" : " :: " + extra)); }
    }

    // Minimal JSON helpers — enough for the engine's replies.
    static String mode(String reply) { return grab(reply, "\"mode\":\""); }
    static String speak(String reply) {
        int i = reply.indexOf("\"speak\":\"");
        if (i < 0) return "";
        StringBuilder out = new StringBuilder();
        for (int j = i + 9; j < reply.length(); j++) {
            char c = reply.charAt(j);
            if (c == '\\' && j + 1 < reply.length()) { out.append(reply.charAt(++j)); continue; }
            if (c == '"') break;
            out.append(c);
        }
        return out.toString();
    }
    static boolean listen(String reply) { return reply.contains("\"listen\":true"); }
    static String grab(String s, String key) {
        int i = s.indexOf(key);
        if (i < 0) return "";
        int j = s.indexOf('"', i + key.length());
        return s.substring(i + key.length(), j);
    }

    static String state;
    static com.victoryontherock.textwhileyoudrive.EngineBridge engine;

    static String send(String eventJson) {
        String reply = engine.handle(state, eventJson);
        // state = the "state" object inside the reply; re-extract by
        // asking the bridge to round-trip: the reply IS {state,speak,listen}
        // and handle() accepts a full state JSON — pull state out by brace match.
        state = extractState(reply);
        return reply;
    }

    static String extractState(String reply) {
        int i = reply.indexOf("\"state\":");
        int start = reply.indexOf('{', i);
        int depth = 0;
        boolean inStr = false, esc = false;
        for (int j = start; j < reply.length(); j++) {
            char c = reply.charAt(j);
            if (inStr) {
                if (esc) esc = false;
                else if (c == '\\') esc = true;
                else if (c == '"') inStr = false;
            } else if (c == '"') inStr = true;
            else if (c == '{' || c == '[') depth++;
            else if (c == '}' || c == ']') { if (--depth == 0) return reply.substring(start, j + 1); }
        }
        return reply;
    }

    static String say(String text) { return send("{\"type\":\"utterance\",\"text\":\"" + text + "\"}"); }

    public static void main(String[] args) throws Exception {
        String js = new String(Files.readAllBytes(Paths.get(args[0])), StandardCharsets.UTF_8);
        engine = new com.victoryontherock.textwhileyoudrive.EngineBridge(js);

        state = engine.initial();
        String r = send("{\"type\":\"start\"}");
        ok("no people -> parked, no mic", mode(r).equals("parked") && !listen(r), r);

        send("{\"type\":\"addPerson\",\"name\":\"Jim Ostler\",\"phone\":\"+1 555 0101\",\"say\":[]}");
        send("{\"type\":\"addPerson\",\"name\":\"Jim Smith\",\"phone\":\"+1 555 0102\",\"say\":[]}");
        send("{\"type\":\"addPerson\",\"name\":\"Morgan Cole\",\"phone\":\"+1 555 0103\",\"say\":[\"Babes\"]}");
        send("{\"type\":\"addPerson\",\"name\":\"Tim Reed\",\"phone\":\"+1 555 0105\",\"say\":[]}");

        r = send("{\"type\":\"start\"}");
        ok("start listens for who", mode(r).equals("who") && listen(r) && speak(r).contains("Who are we texting"), r);

        r = say("Text Jim.");
        ok("two Jims asked, never guessed", mode(r).equals("whichPerson")
                && speak(r).contains("Jim Ostler") && speak(r).contains("Jim Smith"), r);
        r = say("Ostler");
        ok("last name picks Jim Ostler", mode(r).equals("dictating") && speak(r).contains("Jim Ostler"), r);
        r = say("running ten minutes late the highway is awful I'm done");
        ok("I'm done stripped, menu spoken", mode(r).equals("menu")
                && speak(r).contains("Professional"), r);
        ok("dictation tidied", state.contains("Running ten minutes late the highway is awful."), state);

        // The honesty core: send it -> confirm, NOT sent; tap queues;
        // only a platform-confirmed send clears the queue.
        send("{\"type\":\"parked\"}");
        send("{\"type\":\"start\"}");
        say("text Morgan");
        say("home by seven I'm done");
        r = say("send it");
        ok("send it -> whole-screen confirm, NOT sent", mode(r).equals("confirm")
                && speak(r).contains("Tap anywhere") && speak(r).contains("parked"), r);
        ok("confirm never claims sent", !speak(r).replace("sends", "").matches("(?is).*\\bsent\\b.*"), speak(r));
        r = send("{\"type\":\"tapWhole\"}");
        ok("one tap anywhere queues", state.contains("\"queue\":[{") && speak(r).contains("Queued for Morgan"), r);
        ok("queued line is honest", speak(r).contains("It sends from your number when you're parked"), speak(r));
        int qi = state.indexOf("\"queue\":[{\"id\":\"");
        String qid = qi < 0 ? "" : state.substring(qi + 16, state.indexOf('"', qi + 16));
        r = say("I'm parked");
        ok("I'm parked -> parked, mic off", mode(r).equals("parked") && !listen(r), r);
        r = send("{\"type\":\"sentParked\",\"id\":\"" + qid + "\"}");
        ok("only a confirmed send removes from queue", state.contains("\"queue\":[]"), state);

        // Stop and silence.
        send("{\"type\":\"start\"}");
        r = say("stop listening");
        ok("stop listening kills mic", mode(r).equals("stopped") && !listen(r), r);

        // stripDone through the JSON door.
        ok("stripDone: done mid-sentence kept", !engine.stripDone("I'm done with the old roof"), "");
        ok("stripDone: trailing done fires", engine.stripDone("see you at six I'm done"), "");

        System.out.println("\nRhinoHarness: " + pass + " passed, " + fail + " failed");
        System.exit(fail == 0 ? 0 : 1);
    }
}
