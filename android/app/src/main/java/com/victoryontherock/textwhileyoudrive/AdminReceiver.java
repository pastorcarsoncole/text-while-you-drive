package com.victoryontherock.textwhileyoudrive;

import android.app.admin.DeviceAdminReceiver;

/**
 * Present so a kit tablet can be provisioned device-owner on the
 * bench (Car Screen Kit package §5 — the single-purpose lock):
 *   adb shell dpm set-device-owner \
 *     com.victoryontherock.textwhileyoudrive/.AdminReceiver
 * Device-owner is what lets the screen pin itself (lock-task) and
 * relaunch after boot. The app runs identically without it — it
 * simply cannot pin itself on an unprovisioned phone.
 */
public final class AdminReceiver extends DeviceAdminReceiver {
}
