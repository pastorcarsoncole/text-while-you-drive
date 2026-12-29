package com.victoryontherock.textwhileyoudrive;

import org.mozilla.javascript.Context;
import org.mozilla.javascript.Function;
import org.mozilla.javascript.Scriptable;
import org.mozilla.javascript.ScriptableObject;

/**
 * Runs the EXACT DrivingEngine.js the iOS app bundles (JavaScriptCore
 * there, Rhino here) — one engine, two platforms, no mirror to drift.
 * The harness (harness-driving.js, Node) proves the file; the Rhino
 * harness (tools/RhinoHarness.java) proves this bridge runs the same
 * file with the same answers. JSON strings in, JSON strings out —
 * the same doors the Swift shell uses.
 */
public final class EngineBridge {

    private Scriptable scope;
    private Function drivingInitial;
    private Function drivingHandle;
    private Function drivingStripDone;
    private Function drivingCommands;

    public EngineBridge(String engineJs) {
        Context cx = Context.enter();
        try {
            // Interpreted mode only: Android cannot run Rhino's
            // bytecode generation, and the desktop harness uses the
            // same mode so both roads execute identically.
            cx.setOptimizationLevel(-1);
            cx.setLanguageVersion(Context.VERSION_ES6);
            scope = cx.initStandardObjects();
            cx.evaluateString(scope, engineJs, "DrivingEngine.js", 1, null);
            drivingInitial = (Function) ScriptableObject.getProperty(scope, "drivingInitial");
            drivingHandle = (Function) ScriptableObject.getProperty(scope, "drivingHandle");
            drivingStripDone = (Function) ScriptableObject.getProperty(scope, "drivingStripDone");
            drivingCommands = (Function) ScriptableObject.getProperty(scope, "drivingCommands");
        } finally {
            Context.exit();
        }
    }

    public synchronized String initial() {
        Context cx = Context.enter();
        try {
            cx.setOptimizationLevel(-1);
            return (String) drivingInitial.call(cx, scope, scope, new Object[]{});
        } finally {
            Context.exit();
        }
    }

    /** Returns the engine's reply JSON: {"state":..., "speak":..., "listen":...} */
    public synchronized String handle(String stateJson, String eventJson) {
        Context cx = Context.enter();
        try {
            cx.setOptimizationLevel(-1);
            return (String) drivingHandle.call(cx, scope, scope, new Object[]{stateJson, eventJson});
        } finally {
            Context.exit();
        }
    }

    /** True when the text ENDS in "I'm done" (the engine's own rule). */
    public synchronized boolean stripDone(String text) {
        Context cx = Context.enter();
        try {
            cx.setOptimizationLevel(-1);
            String json = (String) drivingStripDone.call(cx, scope, scope, new Object[]{text});
            return json != null && json.contains("\"done\":true");
        } finally {
            Context.exit();
        }
    }

    public synchronized String commandsJson() {
        Context cx = Context.enter();
        try {
            cx.setOptimizationLevel(-1);
            return (String) drivingCommands.call(cx, scope, scope, new Object[]{});
        } finally {
            Context.exit();
        }
    }
}
