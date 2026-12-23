package com.grs.sms

import android.app.Application
import android.content.Context

/** Opens nothing: a message can arrive with this process started only for the receiver. */
class App : Application() {
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
        Graph.app = this
    }
}
