package dev.igol.flusso

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.IBinder
import android.util.Log

/**
 * A microphone foreground service while a dictation records: it shows
 * Android's "listening" notification and keeps the recording going if the
 * system would otherwise limit a background process.
 */
class MicService : Service() {
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Dictation", NotificationManager.IMPORTANCE_LOW)
        )
        val notification = Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle("Flusso is listening")
            .setContentText("Tap the bubble to finish. Long-press it to cancel.")
            .setOngoing(true)
            .setContentIntent(
                PendingIntent.getActivity(
                    this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
                )
            )
            .build()
        val ok = try {
            startForeground(1, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE)
            true
        } catch (t: Throwable) {
            Log.w("Flusso", "Couldn't start the microphone service", t)
            stopSelf()
            false
        }
        onStarted?.also { onStarted = null }?.invoke(ok)
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        private const val CHANNEL = "dictation"

        /** Told whether the service went to the foreground (main thread only). */
        var onStarted: ((Boolean) -> Unit)? = null
    }
}
