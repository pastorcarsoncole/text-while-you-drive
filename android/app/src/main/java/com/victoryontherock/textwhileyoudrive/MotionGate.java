package com.victoryontherock.textwhileyoudrive;

import android.Manifest;
import android.content.Context;
import android.content.pm.PackageManager;
import android.location.Location;
import android.location.LocationListener;
import android.location.LocationManager;
import android.os.Bundle;

/**
 * THE MOTION-LOCK (Car Screen Kit package §4 — a headline feature,
 * not a footnote). While the car is moving, the screen is VOICE-ONLY:
 * the parked surface (queue, people, big text — anything to read or
 * tap through) cannot open. The lock releases only when the car is
 * truly parked:
 *   - speed under 2 km/h, sustained for 10 seconds, or
 *   - the driver says "I'm parked" while the car has been stopped
 *     (under 2 km/h) for at least 5 seconds — the package's own
 *     voice-override road.
 * A red light is still driving: a stop shorter than that, or any
 * speed above walking pace (~8 km/h), keeps the lock ON. The gate
 * is conservative on purpose — it is the product's promise in every
 * province and state.
 */
public final class MotionGate implements LocationListener {

    public static final double MOVING_KMH = 8.0;    // above walking pace = moving
    public static final double STOPPED_KMH = 2.0;   // GPS jitter floor = stopped
    public static final long AUTO_RELEASE_MS = 10_000;
    public static final long VOICE_RELEASE_MIN_STOP_MS = 5_000;

    private final LocationManager manager;
    private boolean running = false;

    private double speedKmh = 0;
    private int consecutiveMoving = 0;
    private boolean moving = false;
    private boolean everMoved = false;
    private long stoppedSince = System.currentTimeMillis();
    private boolean voiceOverride = false;

    public interface Listener { void onMotionChanged(); }
    private Listener listener;

    public MotionGate(Context context) {
        manager = (LocationManager) context.getSystemService(Context.LOCATION_SERVICE);
    }

    public void setListener(Listener l) { listener = l; }

    public void start(Context context) {
        if (running || manager == null) return;
        if (context.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)
                != PackageManager.PERMISSION_GRANTED) return;
        try {
            manager.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000, 0, this);
            running = true;
        } catch (Exception ignored) {
            // No GPS provider on this unit: the gate stays in its
            // cold-open state (parked until movement is proven). The
            // kit tablets carry GPS; a phone without it is told
            // plainly on the parked screen by the shell.
        }
    }

    public void stop() {
        if (running && manager != null) manager.removeUpdates(this);
        running = false;
    }

    public boolean isMoving() { return moving; }
    public boolean everMoved() { return everMoved; }
    public double speedKmh() { return speedKmh; }

    /** May the parked (reading) surface open right now? */
    public boolean parkedSurfaceAllowed() {
        if (!everMoved) return true;               // cold open, set up parked
        if (moving) return false;
        if (voiceOverride) return true;
        return System.currentTimeMillis() - stoppedSince >= AUTO_RELEASE_MS;
    }

    /**
     * The driver said "I'm parked". Releases the lock only if the car
     * is in fact stopped and has been for a few seconds. Returns true
     * when the lock released (or was already open).
     */
    public boolean driverSaysParked() {
        if (!moving && speedKmh < STOPPED_KMH
                && System.currentTimeMillis() - stoppedSince >= VOICE_RELEASE_MIN_STOP_MS) {
            voiceOverride = true;
            return true;
        }
        return parkedSurfaceAllowed();
    }

    @Override public void onLocationChanged(Location location) {
        if (location != null && location.hasSpeed()) {
            speedKmh = location.getSpeed() * 3.6;
        } else if (location != null) {
            speedKmh = 0;
        }
        long now = System.currentTimeMillis();
        if (speedKmh > MOVING_KMH) {
            consecutiveMoving++;
            stoppedSince = now;
            voiceOverride = false;
            if (consecutiveMoving >= 2 && !moving) {
                moving = true;
                everMoved = true;
                if (listener != null) listener.onMotionChanged();
            }
        } else {
            consecutiveMoving = 0;
            if (speedKmh >= STOPPED_KMH) {
                stoppedSince = now;   // crawling is still driving
                voiceOverride = false;
            }
            if (moving && speedKmh < STOPPED_KMH) {
                moving = false;
                stoppedSince = now;
                if (listener != null) listener.onMotionChanged();
            }
        }
    }

    @Override public void onStatusChanged(String provider, int status, Bundle extras) { }
    @Override public void onProviderEnabled(String provider) { }
    @Override public void onProviderDisabled(String provider) { }
}
