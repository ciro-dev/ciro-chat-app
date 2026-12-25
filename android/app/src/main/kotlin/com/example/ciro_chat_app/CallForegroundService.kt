package com.example.ciro_chat_app

import android.Manifest
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Keeps the WebRTC call alive while the app is backgrounded or the screen is
 * locked. Declares foreground-service types for microphone and camera so the
 * OS does not revoke access when the device goes idle (Android 11+ behavior,
 * strictly enforced on Android 14+). Only the types that the user allowed:
 * Android 14 stops the app when a service names a type without its permission.
 */
class CallForegroundService : Service() {

    companion object {
        const val CHANNEL_ID = "call_channel"
        const val NOTIFICATION_ID = 9002

        /** 0 when the user allowed neither the microphone nor the camera. */
        fun allowedTypes(context: Context): Int {
            fun allowed(permission: String) =
                ContextCompat.checkSelfPermission(context, permission) ==
                    PackageManager.PERMISSION_GRANTED
            var types = 0
            if (allowed(Manifest.permission.RECORD_AUDIO)) {
                types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
            }
            if (allowed(Manifest.permission.CAMERA)) {
                types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA
            }
            return types
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val contentPendingIntent = launchIntent?.let {
            PendingIntent.getActivity(
                this, 0, it,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
        }

        val notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Call in progress")
            .setContentText("Tap to return to the call")
            .setSmallIcon(android.R.drawable.sym_call_outgoing)
            .setOngoing(true)
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .apply { if (contentPendingIntent != null) setContentIntent(contentPendingIntent) }
            .build()

        // microphone + camera types added in API 30; required to be passed
        // explicitly on Android 14+. ServiceCompat handles the back-compat.
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                ServiceCompat.startForeground(
                    this, NOTIFICATION_ID, notification, allowedTypes(this)
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: RuntimeException) {
            // Not allowed from the background. The call goes on without it.
            Log.w("CallForegroundService", "Could not start", e)
            stopSelf()
        }
        // A call does not survive the end of the app, so do not start again.
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
