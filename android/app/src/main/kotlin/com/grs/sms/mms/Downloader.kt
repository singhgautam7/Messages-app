package com.grs.sms.mms

import android.content.Context
import com.grs.sms.channel.Result

class Downloader(private val context: Context) {
    suspend fun download(messageId: Long): Result = Result(ok = false)
}
