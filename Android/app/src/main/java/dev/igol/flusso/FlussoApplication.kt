package dev.igol.flusso

import android.app.Application

class FlussoApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        Prefs.init(this)
        HistoryStore.init(this)
    }
}
