package com.victoryontherock.textwhileyoudrive;

import android.content.Context;
import android.content.Intent;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.speech.RecognitionListener;
import android.speech.RecognizerIntent;
import android.speech.SpeechRecognizer;
import android.speech.tts.TextToSpeech;
import android.speech.tts.UtteranceProgressListener;

import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

/**
 * The ears and the voice, with the family's mic discipline (the
 * VoicePerfect build-42 lesson, carried over whole):
 *  - ONE owner of the mic. The recognizer is destroyed before the
 *    app speaks, and only restarts after speech has finished — the
 *    app never hears its own voice and never commands itself.
 *  - Stop means stop: stopEverything() cancels recognition AND
 *    speech at once, mid-word if needed.
 *  - A denied or dead mic fails PLAINLY (phase FAILED) — the loop
 *    never spins on it and never pretends to listen.
 *
 * Session text = committed final results + the live partial, so an
 * utterance survives Android's habit of ending a recognition session
 * at a short pause; the shell's own silence clock (4s dictating,
 * 2.2s commands) decides when an utterance is finished, exactly as
 * the iOS shell does.
 */
public final class Voice {

    public enum Phase { IDLE, LISTENING, SPEAKING, FAILED }

    private final Context appContext;
    private final Handler main = new Handler(Looper.getMainLooper());

    private SpeechRecognizer recognizer;
    private TextToSpeech tts;
    private boolean ttsReady = false;

    private Phase phase = Phase.IDLE;
    private final StringBuilder committed = new StringBuilder();
    private String partial = "";
    private long lastActivityAt = 0;

    public Voice(Context context) {
        this.appContext = context.getApplicationContext();
        tts = new TextToSpeech(appContext, status -> {
            if (status == TextToSpeech.SUCCESS) {
                int r = tts.setLanguage(Locale.CANADA);
                if (r == TextToSpeech.LANG_MISSING_DATA || r == TextToSpeech.LANG_NOT_SUPPORTED) {
                    tts.setLanguage(Locale.US);
                }
                ttsReady = true;
            }
        });
        tts.setOnUtteranceProgressListener(new UtteranceProgressListener() {
            @Override public void onStart(String utteranceId) { }
            @Override public void onDone(String utteranceId) {
                main.post(() -> { if (phase == Phase.SPEAKING) phase = Phase.IDLE; });
            }
            @Override public void onError(String utteranceId) {
                main.post(() -> { if (phase == Phase.SPEAKING) phase = Phase.IDLE; });
            }
        });
    }

    public Phase phase() { return phase; }
    public boolean isSpeaking() { return phase == Phase.SPEAKING || (tts != null && tts.isSpeaking()); }
    public boolean isListening() { return phase == Phase.LISTENING; }
    public long lastActivityAt() { return lastActivityAt; }

    /** The words of the current utterance so far (finals + live partial). */
    public String sessionText() {
        String c = committed.toString().trim();
        String p = partial == null ? "" : partial.trim();
        if (c.isEmpty()) return p;
        if (p.isEmpty()) return c;
        return c + " " + p;
    }

    public void forgetSessionText() {
        committed.setLength(0);
        partial = "";
    }

    /** Open the mic. Caller guarantees the app is not speaking. */
    public void startListening(List<String> contextualStrings) {
        if (phase == Phase.SPEAKING || phase == Phase.FAILED) return;
        destroyRecognizer();
        if (!SpeechRecognizer.isRecognitionAvailable(appContext)) {
            phase = Phase.FAILED;
            return;
        }
        recognizer = SpeechRecognizer.createSpeechRecognizer(appContext);
        recognizer.setRecognitionListener(new RecognitionListener() {
            @Override public void onReadyForSpeech(Bundle params) { touch(); }
            @Override public void onBeginningOfSpeech() { touch(); }
            @Override public void onRmsChanged(float rmsdB) { }
            @Override public void onBufferReceived(byte[] buffer) { }
            @Override public void onEndOfSpeech() { }
            @Override public void onError(int error) {
                // Android ends sessions on short pauses (ERROR_SPEECH_TIMEOUT /
                // ERROR_NO_MATCH) — that is a closed session, not a dead mic.
                // The shell's tick restarts us if the engine still wants ears.
                // A client/permission error is a dead mic: fail plainly.
                main.post(() -> {
                    if (phase == Phase.LISTENING) phase = Phase.IDLE;
                    if (error == SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS
                            || error == SpeechRecognizer.ERROR_CLIENT) {
                        phase = Phase.FAILED;
                    }
                });
            }
            @Override public void onResults(Bundle results) {
                ArrayList<String> said = results.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
                main.post(() -> {
                    if (said != null && !said.isEmpty() && said.get(0) != null
                            && !said.get(0).trim().isEmpty()) {
                        if (committed.length() > 0) committed.append(' ');
                        committed.append(said.get(0).trim());
                        partial = "";
                        touch();
                    }
                    if (phase == Phase.LISTENING) phase = Phase.IDLE;
                });
            }
            @Override public void onPartialResults(Bundle partialResults) {
                ArrayList<String> said = partialResults.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
                main.post(() -> {
                    if (said != null && !said.isEmpty() && said.get(0) != null) {
                        partial = said.get(0);
                        touch();
                    }
                });
            }
            @Override public void onEvent(int eventType, Bundle params) { }
        });
        Intent intent = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
        intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
        intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE, "en-CA");
        intent.putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true);
        intent.putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true);
        if (contextualStrings != null && !contextualStrings.isEmpty()) {
            // Best-effort vocabulary bias where the platform accepts it.
            intent.putExtra("android.speech.extra.CONTEXTUAL_STRINGS",
                    contextualStrings.toArray(new String[0]));
        }
        phase = Phase.LISTENING;
        touch();
        recognizer.startListening(intent);
    }

    /** Speak. The mic is destroyed FIRST — the app never hears itself. */
    public void speak(String text) {
        if (text == null || text.trim().isEmpty()) return;
        destroyRecognizer();
        forgetSessionText();
        if (!ttsReady) { phase = Phase.IDLE; return; }
        phase = Phase.SPEAKING;
        Bundle params = new Bundle();
        params.putString(TextToSpeech.Engine.KEY_PARAM_UTTERANCE_ID, "twd");
        tts.speak(text, TextToSpeech.QUEUE_FLUSH, params, "twd");
    }

    /** Mic dead and mouth shut, at once. Stop means stop. */
    public void stopEverything() {
        destroyRecognizer();
        if (tts != null) tts.stop();
        if (phase != Phase.FAILED) phase = Phase.IDLE;
        forgetSessionText();
    }

    public void shutdown() {
        stopEverything();
        if (tts != null) { tts.shutdown(); tts = null; }
    }

    private void destroyRecognizer() {
        if (recognizer != null) {
            try { recognizer.destroy(); } catch (Exception ignored) { }
            recognizer = null;
        }
        if (phase == Phase.LISTENING) phase = Phase.IDLE;
    }

    private void touch() { lastActivityAt = System.currentTimeMillis(); }
}
