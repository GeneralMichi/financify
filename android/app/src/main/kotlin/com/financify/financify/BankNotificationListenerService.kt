package com.financify.financify

import android.app.Notification
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

class BankNotificationListenerService : NotificationListenerService() {

    companion object {
        private val mainHandler = Handler(Looper.getMainLooper())

        @Volatile
        var onNotificationReceived: ((Map<String, Any>) -> Unit)? = null

        private val supportedBankPackages = setOf(
            "com.bancomer.mbanking",
            "com.nu.production",
            "com.citibanamex.banamexmobile",
            "mx.bancosantander.supermovil",
            "com.banorte.movil",
            "mx.hsbc.hsbcmexico",
            "com.heybanco.app",
            "com.mercadopago.wallet",
            "com.americanexpress.android.acctsvcs.mx",
            "com.klar.app",
            "com.storicard.app"
        )
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        if (sbn == null) return

        val packageName = sbn.packageName ?: return
        val extras = sbn.notification?.extras ?: return
        val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
        val text = (extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: extras.getCharSequence(Notification.EXTRA_TEXT))
            ?.toString()
            ?.trim()
            .orEmpty()

        if (title.isEmpty() && text.isEmpty()) return

        // Only forward notifications from known banking apps or containing MXN/$ currency markers
        val combined = "$title $text"
        val looksFinancial = supportedBankPackages.contains(packageName) ||
            combined.contains("$") ||
            combined.contains("MXN", ignoreCase = true)

        if (!looksFinancial) return

        val payload = mapOf<String, Any>(
            "packageName" to packageName,
            "title" to title,
            "text" to text,
            "timestamp" to sbn.postTime
        )

        mainHandler.post {
            onNotificationReceived?.invoke(payload)
        }
    }
}
