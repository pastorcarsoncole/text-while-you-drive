package com.victoryontherock.textwhileyoudrive;

import android.Manifest;
import android.app.Activity;
import android.app.PendingIntent;
import android.app.admin.DevicePolicyManager;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.graphics.Color;
import android.graphics.Typeface;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.ContactsContract;
import android.telephony.SmsManager;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Text While You Drive Legally — Android (the Car Screen build).
 *
 * The same app as the iOS v1, on the same engine: DrivingEngine.js
 * runs byte-identical through EngineBridge (Rhino), the harness
 * proves it, and this shell mirrors the Swift shell's discipline —
 * speak -> listen -> engine -> speak, mic dead before the app talks,
 * mic dead on background and on Stop, cold open always parked.
 *
 * The Android differences are the platform's own, and they are
 * stated plainly where they live:
 *  - MOTION-LOCK (MotionGate): while the car is moving the parked
 *    surface cannot open at all. A red light is still driving.
 *  - THE SEND: Android lets an app send an SMS itself. Parked, the
 *    big SEND button sends the text from the driver's own number
 *    via SmsManager — and the message leaves the queue ONLY when
 *    the phone reports the send went through (the engine's
 *    "sentParked" door: a platform-confirmed send, the same honesty
 *    contract as Apple's .sent). In motion nothing sends: "Send it"
 *    + the whole-screen tap QUEUES, exactly as the engine says out
 *    loud. The stronger in-motion road is not spent before it is
 *    proven in a real car (Car Screen Kit package §9.4).
 */
public final class MainActivity extends Activity {

    // Dark cab face, one state at a time — the iOS colours, carried over.
    private static final int CAB = Color.rgb(10, 15, 26);
    private static final int GO_GREEN = Color.rgb(13, 158, 71);
    private static final int AMBER = Color.rgb(255, 184, 38);
    private static final int WHITE = Color.WHITE;
    private static final int DIM = Color.argb(190, 255, 255, 255);
    private static final int FAINT = Color.argb(140, 255, 255, 255);
    private static final int RED = Color.argb(217, 244, 67, 54);
    private static final int CARD = Color.argb(20, 255, 255, 255);

    private static final String STORE_KEY = "text-while-you-drive-state-v1";
    private static final String SMS_SENT_ACTION = "com.victoryontherock.textwhileyoudrive.SMS_SENT";
    private static final int REQ_PERMISSIONS = 7;
    private static final int REQ_PICK_PERSON = 8;

    private EngineBridge engine;
    private Voice voice;
    private MotionGate gate;
    private String stateJson;
    private JSONObject state;

    private boolean wantListen = false;
    private boolean finishing = false;
    private String lastHeard = "";
    private long lastChangeAt = 0;
    private long lastListenStartAt = 0;

    private final Handler handler = new Handler(Looper.getMainLooper());
    private TextView liveWords;      // driving face live-text (updated by tick)
    private TextView liveDot;

    private static final class PendingSend {
        String queueId; String name; int remaining; boolean failed;
    }
    private final Map<String, PendingSend> pendingSends = new HashMap<>();
    private int sendSeq = 0;

    // ------------------------------------------------------------------ life

    @Override protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        engine = new EngineBridge(readAsset("DrivingEngine.js"));
        voice = new Voice(this);
        gate = new MotionGate(this);
        gate.setListener(this::render);
        gate.start(this);

        SharedPreferences prefs = getSharedPreferences("twd", MODE_PRIVATE);
        String saved = prefs.getString(STORE_KEY, null);
        stateJson = saved != null ? saved : engine.initial();
        parseState();
        // A drive never resumes itself. Cold open is always parked,
        // mic dead, queue and people exactly as you left them.
        if (!"parked".equals(mode())) {
            applyEvent(event("parked"), false);
        }
        registerReceiver(smsSentReceiver, new IntentFilter(SMS_SENT_ACTION));
        render();
        try {
            DevicePolicyManager dpm = (DevicePolicyManager) getSystemService(Context.DEVICE_POLICY_SERVICE);
            if (dpm != null && dpm.isLockTaskPermitted(getPackageName())) startLockTask();
        } catch (Exception ignored) { }
        handler.post(tick);
    }

    @Override protected void onPause() {
        super.onPause();
        // A mic left listening is dangerous: background = silence at once.
        wantListen = false;
        if (voice != null) voice.stopEverything();
    }

    @Override protected void onDestroy() {
        handler.removeCallbacks(tick);
        try { unregisterReceiver(smsSentReceiver); } catch (Exception ignored) { }
        if (gate != null) gate.stop();
        if (voice != null) voice.shutdown();
        super.onDestroy();
    }

    // ------------------------------------------------------------------ engine loop

    private final Runnable tick = new Runnable() {
        @Override public void run() {
            tickOnce();
            handler.postDelayed(this, 250);
        }
    };

    private void tickOnce() {
        if (engine == null) return;
        // Open the mic only when the engine asked for it AND the app
        // has finished speaking — the iOS tick, mirrored.
        if (wantListen && voice.phase() == Voice.Phase.IDLE && !finishing
                && System.currentTimeMillis() - lastListenStartAt > 400) {
            lastListenStartAt = System.currentTimeMillis();
            voice.startListening(contextualStrings());
            lastHeard = "";
            lastChangeAt = System.currentTimeMillis();
        }
        if (voice.phase() == Voice.Phase.FAILED) { wantListen = false; return; }
        if (voice.phase() != Voice.Phase.LISTENING || finishing) { updateLive(); return; }
        String heard = voice.sessionText().trim();
        if (!heard.equals(lastHeard)) {
            lastHeard = heard;
            lastChangeAt = System.currentTimeMillis();
        }
        updateLive();
        if (heard.isEmpty()) return;
        if ("dictating".equals(mode()) && engine.stripDone(heard)) {
            finishUtterance(heard, "done");
            return;
        }
        double quiet = "dictating".equals(mode()) ? 4.0 : 2.2;
        if (System.currentTimeMillis() - lastChangeAt >= quiet * 1000) {
            finishUtterance(heard, "silence");
        }
    }

    private void finishUtterance(String text, String endedBy) {
        // MOTION-LOCK intercept: "I'm parked" while the car is moving
        // is refused by the shell and never reaches the engine — the
        // drive continues, and the driver hears why, out loud.
        if (gate.isMoving() && isParkedCommand(text)) {
            finishing = true;
            voice.stopEverything();
            finishing = false;
            voice.speak("We're still moving. The full screen opens when you're parked.");
            return;
        }
        if (isParkedCommand(text)) gate.driverSaysParked();
        finishing = true;
        voice.stopEverything();              // mic closes first, always
        JSONObject ev = event("utterance");
        put(ev, "text", text);
        put(ev, "endedBy", endedBy);
        applyEvent(ev, true);
    }

    /** Send an event to the engine; speak its answer; arm the mic as it asks. */
    private void applyEvent(JSONObject ev, boolean speakAloud) {
        String reply = engine.handle(stateJson, ev.toString());
        try {
            JSONObject r = new JSONObject(reply);
            stateJson = r.getJSONObject("state").toString();
            getSharedPreferences("twd", MODE_PRIVATE).edit().putString(STORE_KEY, stateJson).apply();
            parseState();
            String speak = r.optString("speak", "");
            wantListen = r.optBoolean("listen", false);
            boolean driving = !("parked".equals(mode()) || "stopped".equals(mode()));
            if (driving) getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            else getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
            render();
            if (speakAloud && !speak.isEmpty()) {
                voice.stopEverything();      // mic dead before we talk
                voice.speak(speak);
            } else if (!wantListen) {
                voice.stopEverything();
            }
        } catch (Exception ignored) { }
        lastHeard = "";
        lastChangeAt = System.currentTimeMillis();
        finishing = false;
    }

    // ------------------------------------------------------------------ state reads

    private void parseState() {
        try { state = new JSONObject(stateJson); } catch (Exception e) { state = new JSONObject(); }
    }

    private String mode() { return state.optString("mode", "parked"); }

    private JSONArray people() { return state.optJSONArray("people") != null ? state.optJSONArray("people") : new JSONArray(); }
    private JSONArray queue() { return state.optJSONArray("queue") != null ? state.optJSONArray("queue") : new JSONArray(); }

    private JSONObject currentPerson() {
        JSONObject current = state.optJSONObject("current");
        if (current == null) return null;
        String pid = current.optString("personId", "");
        JSONArray ps = people();
        for (int i = 0; i < ps.length(); i++) {
            JSONObject p = ps.optJSONObject(i);
            if (p != null && pid.equals(p.optString("id"))) return p;
        }
        return null;
    }

    private List<String> contextualStrings() {
        List<String> names = new ArrayList<>();
        JSONArray ps = people();
        for (int i = 0; i < ps.length(); i++) {
            JSONObject p = ps.optJSONObject(i);
            if (p == null) continue;
            names.add(p.optString("name"));
            JSONArray say = p.optJSONArray("say");
            if (say != null) for (int j = 0; j < say.length(); j++) names.add(say.optString(j));
        }
        String[] cmds = {"I'm done", "Professional", "Heartfelt", "Bold", "Read it back",
                "Fix a word", "Scrap it", "Send it", "Stop listening", "I'm parked"};
        for (String c : cmds) names.add(c);
        return names;
    }

    private static boolean isParkedCommand(String text) {
        String b = text == null ? "" : text.toLowerCase()
                .replaceAll("[.,!?;:'\"]", " ").replaceAll("\\s+", " ").trim();
        return b.equals("parked") || b.equals("im parked") || b.equals("i am parked");
    }

    // ------------------------------------------------------------------ surfaces

    private void render() {
        String m = mode();
        boolean parkedAllowed = gate.parkedSurfaceAllowed();
        if ("confirm".equals(m)) { setContentView(confirmView()); return; }
        if ("parked".equals(m)) {
            setContentView(parkedAllowed ? parkedView() : movingLockView());
            return;
        }
        if ("stopped".equals(m)) {
            setContentView(gate.isMoving() && gate.everMoved() ? movingLockView() : stoppedView());
            return;
        }
        setContentView(drivingView());
    }

    private void updateLive() {
        if (liveDot != null) {
            liveDot.setTextColor(voice.phase() == Voice.Phase.LISTENING ? GO_GREEN : FAINT);
        }
        if (liveWords != null) {
            String heard = voice.sessionText().trim();
            JSONObject current = state.optJSONObject("current");
            String kept = current != null ? current.optString("text", "") : "";
            liveWords.setText(!heard.isEmpty() ? heard : kept);
        }
    }

    private View movingLockView() {
        LinearLayout root = column(CAB);
        root.setGravity(Gravity.CENTER);
        root.addView(bigWord("MOVING", 76));
        TextView sub = text("Voice only. The full screen opens when you're parked.", 22, DIM, true);
        sub.setGravity(Gravity.CENTER);
        root.addView(sub);
        return root;
    }

    private View drivingView() {
        LinearLayout root = column(CAB);
        String m = mode();
        String headline;
        switch (m) {
            case "who": headline = "WHO?"; break;
            case "whichPerson": headline = "WHICH ONE?"; break;
            case "dictating": headline = "TALK"; break;
            case "fixWrong": case "fixWhich": case "fixRight": headline = "FIX IT"; break;
            default: headline = "SAY IT";
        }
        addSpacer(root, 1);
        liveDot = new TextView(this);
        liveDot.setText("●");
        liveDot.setTextSize(26);
        liveDot.setGravity(Gravity.CENTER);
        root.addView(liveDot);
        TextView h = bigWord(headline, 76);
        root.addView(h);
        JSONObject p = currentPerson();
        if (p != null) {
            TextView name = text(p.optString("name"), 34, AMBER, true);
            name.setGravity(Gravity.CENTER);
            root.addView(name);
        }
        liveWords = new TextView(this);
        liveWords.setTextSize(28);
        liveWords.setTextColor(DIM);
        liveWords.setTypeface(Typeface.DEFAULT_BOLD);
        liveWords.setGravity(Gravity.CENTER);
        liveWords.setPadding(dp(24), dp(12), dp(24), dp(12));
        root.addView(liveWords);
        if ("menu".equals(m)) {
            TextView menu = text("Professional · Heartfelt · Bold\nRead it back · Fix a word\nScrap it · Send it", 20, AMBER, true);
            menu.setGravity(Gravity.CENTER);
            root.addView(menu);
        }
        if (queue().length() > 0) {
            TextView q = text(queue().length() + " QUEUED", 18, GO_GREEN, true);
            q.setGravity(Gravity.CENTER);
            root.addView(q);
        }
        addSpacer(root, 1);
        if (state.optBoolean("strip", true)) root.addView(commandStrip());
        Button stop = button("STOP LISTENING", RED, 20);
        stop.setOnClickListener(v -> applyEvent(event("stopListening"), true));
        root.addView(stop);
        updateLive();
        return root;
    }

    private View confirmView() {
        LinearLayout root = column(GO_GREEN);
        root.setGravity(Gravity.CENTER);
        JSONObject p = currentPerson();
        TextView t = bigWord("TAP\nANYWHERE", 84);
        root.addView(t);
        if (p != null) {
            TextView name = text("to queue it for " + p.optString("name"), 30, WHITE, true);
            name.setGravity(Gravity.CENTER);
            root.addView(name);
        }
        TextView sub = text("It sends from your number when you're parked.\nOr say \"cancel\".", 19, DIM, false);
        sub.setGravity(Gravity.CENTER);
        root.addView(sub);
        root.setOnClickListener(v -> applyEvent(event("tapWhole"), true));
        return root;
    }

    private View stoppedView() {
        LinearLayout root = column(CAB);
        root.setGravity(Gravity.CENTER);
        root.addView(bigWord("MIC OFF", 64));
        TextView sub = text("Nothing is listening.", 22, DIM, false);
        sub.setGravity(Gravity.CENTER);
        root.addView(sub);
        Button start = button("START AGAIN", GO_GREEN, 28);
        start.setOnClickListener(v -> applyEvent(event("start"), true));
        root.addView(start);
        Button parked = button("I'm parked", CAB, 20);
        parked.setTextColor(AMBER);
        parked.setOnClickListener(v -> applyEvent(event("parked"), true));
        root.addView(parked);
        return root;
    }

    private View parkedView() {
        LinearLayout inner = new LinearLayout(this);
        inner.setOrientation(LinearLayout.VERTICAL);
        inner.setPadding(dp(22), dp(22), dp(22), dp(30));

        TextView title = text("Text While You\nDrive Legally", 44, WHITE, true);
        inner.addView(title);
        inner.addView(text("Talk it on the road. Send it parked, from your own number.", 19, DIM, false));

        List<String> missing = missingPermissions();
        if (!missing.isEmpty()) {
            Button perm = button("TURN ON WHAT IT NEEDS", AMBER, 22);
            perm.setTextColor(Color.BLACK);
            perm.setOnClickListener(v -> requestPermissions(missing.toArray(new String[0]), REQ_PERMISSIONS));
            inner.addView(perm);
            inner.addView(text("The mic, your texts, and the car's speed — asked here, inside the app, never in Settings.", 15, FAINT, false));
        }

        JSONArray q = queue();
        if (q.length() > 0) {
            inner.addView(text("READY TO SEND", 17, GO_GREEN, true));
            for (int i = 0; i < q.length(); i++) {
                JSONObject item = q.optJSONObject(i);
                if (item == null) continue;
                final String qid = item.optString("id");
                final String qname = item.optString("name");
                final String qphone = item.optString("phone");
                final String qtext = item.optString("text");
                LinearLayout card = new LinearLayout(this);
                card.setOrientation(LinearLayout.VERTICAL);
                card.setBackgroundColor(CARD);
                card.setPadding(dp(16), dp(16), dp(16), dp(16));
                card.addView(text(qname, 24, WHITE, true));
                card.addView(text(qtext, 19, DIM, false));
                LinearLayout row = new LinearLayout(this);
                String first = qname.trim().split("\\s+")[0].toUpperCase();
                Button send = button("SEND TO " + first, GO_GREEN, 20);
                send.setOnClickListener(v -> sendSms(qid, qname, qphone, qtext));
                row.addView(send);
                Button drop = button("Drop it", CAB, 17);
                drop.setTextColor(RED);
                drop.setOnClickListener(v -> {
                    JSONObject ev = event("dropQueued");
                    put(ev, "id", qid);
                    applyEvent(ev, false);
                });
                row.addView(drop);
                card.addView(row);
                inner.addView(card);
            }
            inner.addView(text("The big button sends the text itself, from your number — and this app only calls it sent when your phone confirms the send. If a send fails, the message stays queued and the app says so.", 15, FAINT, false));
        }

        boolean noPeople = people().length() == 0;
        Button start = button(noPeople ? "ADD YOUR PEOPLE FIRST" : "START DRIVE",
                noPeople ? Color.GRAY : GO_GREEN, 32);
        start.setEnabled(!noPeople);
        start.setOnClickListener(v -> applyEvent(event("start"), true));
        inner.addView(start);

        inner.addView(text("MY DRIVING PEOPLE", 17, AMBER, true));
        if (noPeople) {
            inner.addView(text("Five to fifteen people you actually text from the road. Short list, right first time.", 17, DIM, false));
        }
        JSONArray ps = people();
        for (int i = 0; i < ps.length(); i++) {
            JSONObject person = ps.optJSONObject(i);
            if (person == null) continue;
            final String pid = person.optString("id");
            LinearLayout row = new LinearLayout(this);
            LinearLayout who = new LinearLayout(this);
            who.setOrientation(LinearLayout.VERTICAL);
            who.addView(text(person.optString("name"), 22, WHITE, true));
            who.addView(text(person.optString("phone"), 15, FAINT, false));
            row.addView(who, new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
            Button remove = button("Remove", CAB, 15);
            remove.setTextColor(RED);
            remove.setOnClickListener(v -> {
                JSONObject ev = event("removePerson");
                put(ev, "id", pid);
                applyEvent(ev, false);
            });
            row.addView(remove);
            inner.addView(row);
        }
        Button add = button("+  ADD A PERSON", CAB, 20);
        add.setTextColor(AMBER);
        add.setOnClickListener(v -> {
            Intent pick = new Intent(Intent.ACTION_PICK, ContactsContract.CommonDataKinds.Phone.CONTENT_URI);
            startActivityForResult(pick, REQ_PICK_PERSON);
        });
        inner.addView(add);

        Button strip = button(state.optBoolean("strip", true) ? "Commands on screen: ON" : "Commands on screen: OFF", CAB, 18);
        strip.setTextColor(WHITE);
        strip.setOnClickListener(v -> {
            JSONObject ev = event("setStrip");
            put(ev, "on", !state.optBoolean("strip", true));
            applyEvent(ev, false);
        });
        inner.addView(strip);

        Button card = button("The command card", CAB, 18);
        card.setTextColor(WHITE);
        card.setOnClickListener(v -> setContentView(commandCardView()));
        inner.addView(card);

        inner.addView(text("Phone in a mount, plugged in, never in your hand. A red light is still driving. If it needs your eyes, pull over. Know your province's law — this app is built for voice and one touch, and no app can promise you a ticket-free drive. Incoming texts are your phone assistant's job: \"Hey Google, read my messages.\"", 15, FAINT, false));

        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(CAB);
        scroll.addView(inner);
        return scroll;
    }

    private View commandCardView() {
        String[][] rows = {
                {"\"Text Jim\"", "who it's for"},
                {"…talk…  \"I'm done\"", "your message"},
                {"\"Professional\" / \"Heartfelt\" / \"Bold\"", "shaped, then read back"},
                {"\"Original\"", "your own words again"},
                {"\"Read it back\"", "hear it"},
                {"\"Fix a word\"", "wrong word, right word"},
                {"\"Add more\"", "keep talking"},
                {"\"Scrap it\"  ·  \"Undo\"", "gone · back"},
                {"\"Send it\"", "whole screen = one tap to queue"},
                {"\"What's queued?\"", "the list, spoken"},
                {"\"I'm parked\"", "send them for real"},
                {"\"Help\"", "commands back on screen"},
                {"\"Stop listening\"", "mic off, right now"},
        };
        LinearLayout inner = new LinearLayout(this);
        inner.setOrientation(LinearLayout.VERTICAL);
        inner.setPadding(dp(24), dp(24), dp(24), dp(24));
        inner.addView(text("Say this.", 40, WHITE, true));
        for (String[] row : rows) {
            inner.addView(text(row[0], 24, AMBER, true));
            inner.addView(text(row[1], 17, DIM, false));
        }
        inner.addView(text("Learn it parked, never read it moving.", 15, FAINT, false));
        Button close = button("CLOSE", GO_GREEN, 20);
        close.setOnClickListener(v -> render());
        inner.addView(close);
        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(CAB);
        scroll.addView(inner);
        return scroll;
    }

    private View commandStrip() {
        TextView t = text("Text Jim  ·  I'm done  ·  Professional  ·  Heartfelt  ·  Bold  ·  Read it back  ·  Fix a word  ·  Scrap it  ·  Send it  ·  I'm parked  ·  Help",
                15, FAINT, false);
        t.setGravity(Gravity.CENTER);
        t.setPadding(dp(18), dp(10), dp(18), dp(10));
        return t;
    }

    // ------------------------------------------------------------------ SMS: the parked send

    private void sendSms(String queueId, String name, String phone, String text) {
        if (checkSelfPermission(Manifest.permission.SEND_SMS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{Manifest.permission.SEND_SMS}, REQ_PERMISSIONS);
            Toast.makeText(this, "The app needs your okay to send texts — asked just now.", Toast.LENGTH_LONG).show();
            return;
        }
        SmsManager sm = Build.VERSION.SDK_INT >= 31
                ? getSystemService(SmsManager.class) : SmsManager.getDefault();
        if (sm == null) {
            voice.speak("This screen can't send texts. The message stays queued.");
            return;
        }
        ArrayList<String> parts = sm.divideMessage(text);
        String token = "send" + (++sendSeq);
        PendingSend pending = new PendingSend();
        pending.queueId = queueId;
        pending.name = name;
        pending.remaining = parts.size();
        pending.failed = false;
        pendingSends.put(token, pending);
        ArrayList<PendingIntent> intents = new ArrayList<>();
        for (int i = 0; i < parts.size(); i++) {
            Intent intent = new Intent(SMS_SENT_ACTION);
            intent.putExtra("token", token);
            intents.add(PendingIntent.getBroadcast(this, token.hashCode() * 31 + i, intent,
                    PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        }
        try {
            sm.sendMultipartTextMessage(phone, null, parts, intents, null);
        } catch (Exception e) {
            pendingSends.remove(token);
            voice.speak("That one didn't send. It's still in your queue.");
        }
    }

    private final BroadcastReceiver smsSentReceiver = new BroadcastReceiver() {
        @Override public void onReceive(Context context, Intent intent) {
            String token = intent.getStringExtra("token");
            PendingSend pending = token == null ? null : pendingSends.get(token);
            if (pending == null) return;
            if (getResultCode() != Activity.RESULT_OK) pending.failed = true;
            if (--pending.remaining > 0) return;
            pendingSends.remove(token);
            if (pending.failed) {
                // Honest: not sent, still queued, said out loud.
                voice.speak("That one didn't send. It's still in your queue.");
                return;
            }
            // The ONLY road to "sent": the phone confirmed the send.
            JSONObject ev = event("sentParked");
            put(ev, "id", pending.queueId);
            String first = pending.name.trim().split("\\s+")[0];
            applyEvent(ev, false);
            voice.speak("Sent to " + first + ".");
        }
    };

    // ------------------------------------------------------------------ people picking + permissions

    @Override protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode != REQ_PICK_PERSON || resultCode != RESULT_OK || data == null || data.getData() == null) return;
        Uri uri = data.getData();
        try (Cursor c = getContentResolver().query(uri,
                new String[]{ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                        ContactsContract.CommonDataKinds.Phone.NUMBER}, null, null, null)) {
            if (c != null && c.moveToFirst()) {
                String name = c.getString(0);
                String phone = c.getString(1);
                if (name != null && phone != null) {
                    JSONObject ev = event("addPerson");
                    put(ev, "name", name);
                    put(ev, "phone", phone);
                    applyEvent(ev, false);
                }
            }
        } catch (Exception ignored) { }
    }

    @Override public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        gate.start(this);   // picks up the GPS road if it was just granted
        render();
    }

    private List<String> missingPermissions() {
        String[] all = {Manifest.permission.RECORD_AUDIO, Manifest.permission.SEND_SMS,
                Manifest.permission.ACCESS_FINE_LOCATION};
        List<String> missing = new ArrayList<>();
        for (String p : all) {
            if (checkSelfPermission(p) != PackageManager.PERMISSION_GRANTED) missing.add(p);
        }
        return missing;
    }

    // ------------------------------------------------------------------ small builders

    private LinearLayout column(int bg) {
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(bg);
        root.setPadding(dp(18), dp(18), dp(18), dp(18));
        liveWords = null;
        liveDot = null;
        return root;
    }

    private void addSpacer(LinearLayout root, float weight) {
        View v = new View(this);
        root.addView(v, new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, 0, weight));
    }

    private TextView bigWord(String s, int sp) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(sp);
        t.setTextColor(WHITE);
        t.setTypeface(Typeface.DEFAULT_BOLD);
        t.setGravity(Gravity.CENTER);
        return t;
    }

    private TextView text(String s, int sp, int color, boolean bold) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextSize(sp);
        t.setTextColor(color);
        if (bold) t.setTypeface(Typeface.DEFAULT_BOLD);
        t.setPadding(0, dp(6), 0, dp(6));
        return t;
    }

    private Button button(String s, int bg, int sp) {
        Button b = new Button(this);
        b.setText(s);
        b.setTextSize(sp);
        b.setTextColor(WHITE);
        b.setTypeface(Typeface.DEFAULT_BOLD);
        b.setBackgroundColor(bg);
        b.setPadding(dp(20), dp(14), dp(20), dp(14));
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.setMargins(0, dp(8), 0, dp(8));
        b.setLayoutParams(lp);
        return b;
    }

    private int dp(int v) { return (int) (v * getResources().getDisplayMetrics().density + 0.5f); }

    private static JSONObject event(String type) {
        JSONObject ev = new JSONObject();
        put(ev, "type", type);
        return ev;
    }

    private static void put(JSONObject o, String k, Object v) {
        try { o.put(k, v); } catch (Exception ignored) { }
    }

    private String readAsset(String name) {
        try (InputStream in = getAssets().open(name)) {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[8192];
            int n;
            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
            return out.toString(StandardCharsets.UTF_8.name());
        } catch (Exception e) {
            return "";
        }
    }
}
