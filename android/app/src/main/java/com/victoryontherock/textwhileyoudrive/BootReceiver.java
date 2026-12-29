package com.victoryontherock.textwhileyoudrive;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/**
 * The kit screen boots into the driving app and stays there
 * (Car Screen Kit package §5). On a device-owner-provisioned kit
 * tablet this relaunch is permitted from the background; on an
 * ordinary phone Android may hold it — the app is then one tap on
 * the launcher icon, and nothing about the drive flow changes.
 */
public final class BootReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context context, Intent intent) {
        if (intent != null && Intent.ACTION_BOOT_COMPLETED.equals(intent.getAction())) {
            Intent launch = new Intent(context, MainActivity.class);
            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            try { context.startActivity(launch); } catch (Exception ignored) { }
        }
    }
}
