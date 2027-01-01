package com.financify.financify

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

class BankNotificationListenerService : NotificationListenerService() {

    companion object {
        private const val PREFS_NAME = "financify_pending_notifs"
        private const val KEY_QUEUE = "queue"
        private const val KEY_RECENT = "recent_log"
        private const val MAX_QUEUED = 200
        private const val MAX_RECENT = 30
        private val mainHandler = Handler(Looper.getMainLooper())

        @Volatile
        var isConnected: Boolean = false

        @Volatile
        var activeInstance: BankNotificationListenerService? = null

        /// Lightweight ping fired whenever a new notification is persisted to the queue
        /// so an active foreground Flutter engine can drain immediately.
        @Volatile
        var onPendingEnqueued: (() -> Unit)? = null

        private val supportedBankPackages = setOf(
            "com.bancomer.mbanking",
            "com.nu.production",
            "com.revolut.revolut",
            "dif.tech.plata",
            "com.didiglobal.passenger",
            "com.didiglobal.fin",
            "com.didi.mx.fintech",
            "com.grability.rappi",
            "com.citibanamex.banamexmobile",
            "mx.bancosantander.supermovil",
            "com.banorte.movil",
            "mx.hsbc.hsbcmexico",
            "com.heybanco.app",
            "com.mercadopago.wallet",
            "com.americanexpress.android.acctsvcs.mx",
            "com.klar.app",
            "com.storicard.app",
            "ar.com.bancar.uala",
            "mx.uala.app",
            "com.openbank.mx",
            "com.femsa.spin",
            "com.finsus.app",
            "com.scotiabank.mobile.mx",
            "com.inbursa.mobile",
            "com.bancoazteca.android",
            "com.bancoppel.bmovil",
            "com.banregio.banregiomovil",
            "com.google.android.apps.walletnfcrel"
        )

        fun extractFinancialPayload(
            ownPackage: String,
            sbn: StatusBarNotification?
        ): Map<String, Any>? {
            if (sbn == null) return null
            val packageName = sbn.packageName ?: return null
            if (packageName == ownPackage) return null

            val notification = sbn.notification ?: return null
            if ((notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return null

            val extras = notification.extras ?: return null
            val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim().orEmpty()
            val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()?.trim().orEmpty()
            val shortText = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim().orEmpty()
            val textLines = extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
                ?.mapNotNull { it?.toString()?.trim() }
                ?.filter { it.isNotEmpty() }
                ?.joinToString(" • ")
                .orEmpty()

            val text = when {
                bigText.isNotEmpty() -> bigText
                textLines.isNotEmpty() -> textLines
                else -> shortText
            }
            if (title.isEmpty() && text.isEmpty()) return null

            if (!supportedBankPackages.contains(packageName)) return null

            return mapOf(
                "packageName" to packageName,
                "title" to title,
                "text" to text,
                "timestamp" to sbn.postTime
            )
        }

        @Synchronized
        fun enqueuePending(context: Context, payload: Map<String, Any>) {
            appendToList(context, KEY_QUEUE, MAX_QUEUED, payload)
            appendToList(context, KEY_RECENT, MAX_RECENT, payload)
        }

        private fun appendToList(
            context: Context,
            key: String,
            maxSize: Int,
            payload: Map<String, Any>
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val existingRaw = prefs.getString(key, "[]") ?: "[]"
            val arr = try {
                JSONArray(existingRaw)
            } catch (_: Exception) {
                JSONArray()
            }

            val pkg = (payload["packageName"] as? String).orEmpty()
            val title = (payload["title"] as? String).orEmpty()
            val text = (payload["text"] as? String).orEmpty()
            val ts = (payload["timestamp"] as? Number)?.toLong() ?: System.currentTimeMillis()

            for (i in maxOf(0, arr.length() - 10) until arr.length()) {
                val prev = arr.optJSONObject(i) ?: continue
                if (prev.optString("packageName") == pkg &&
                    prev.optString("title") == title &&
                    prev.optString("text") == text &&
                    kotlin.math.abs(prev.optLong("timestamp", 0L) - ts) < 10_000L
                ) {
                    return
                }
            }

            val obj = JSONObject().apply {
                put("packageName", pkg)
                put("title", title)
                put("text", text)
                put("timestamp", ts)
            }
            arr.put(obj)
            val trimmed = JSONArray()
            val start = maxOf(0, arr.length() - maxSize)
            for (i in start until arr.length()) {
                trimmed.put(arr.get(i))
            }
            prefs.edit().putString(key, trimmed.toString()).commit()
        }

        @Synchronized
        fun pendingCount(context: Context): Int {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_QUEUE, "[]") ?: "[]"
            return try {
                JSONArray(raw).length()
            } catch (_: Exception) {
                0
            }
        }

        @Synchronized
        fun drainPending(context: Context): List<Map<String, Any>> {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_QUEUE, "[]") ?: "[]"
            prefs.edit().remove(KEY_QUEUE).commit()
            return parseJsonList(raw)
        }

        @Synchronized
        fun getRecentNotifications(context: Context): List<Map<String, Any>> {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY_RECENT, "[]") ?: "[]"
            return parseJsonList(raw).reversed()
        }

        fun scanActiveNotifications(context: Context): List<Map<String, Any>> {
            val results = mutableListOf<Map<String, Any>>()
            val seenKeys = mutableSetOf<String>()

            fun addUnique(item: Map<String, Any>) {
                val pkg = (item["packageName"] as? String).orEmpty()
                val title = (item["title"] as? String).orEmpty()
                val text = (item["text"] as? String).orEmpty()
                val tsBucket = ((item["timestamp"] as? Number)?.toLong() ?: 0L) / 10_000L
                val key = "$pkg|$title|$text|$tsBucket"
                if (seenKeys.add(key)) {
                    results.add(item)
                }
            }

            // 1. Drain anything waiting in disk queue
            for (item in drainPending(context)) {
                addUnique(item)
            }

            // 2. Scan currently active status bar notifications
            val svc = activeInstance
            if (svc != null && isConnected) {
                try {
                    val active = svc.activeNotifications ?: emptyArray()
                    for (sbn in active) {
                        val payload = extractFinancialPayload(context.packageName, sbn)
                        if (payload != null) {
                            appendToList(context, KEY_RECENT, MAX_RECENT, payload)
                            addUnique(payload)
                        }
                    }
                } catch (_: Throwable) {
                }
            }

            return results
        }

        private fun parseJsonList(raw: String): List<Map<String, Any>> {
            val result = mutableListOf<Map<String, Any>>()
            try {
                val arr = JSONArray(raw)
                for (i in 0 until arr.length()) {
                    val o = arr.getJSONObject(i)
                    result.add(
                        mapOf(
                            "packageName" to o.optString("packageName", ""),
                            "title" to o.optString("title", ""),
                            "text" to o.optString("text", ""),
                            "timestamp" to o.optLong("timestamp", System.currentTimeMillis())
                        )
                    )
                }
            } catch (_: Exception) {
            }
            return result
        }
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        isConnected = true
        activeInstance = this
    }

    override fun onListenerDisconnected() {
        super.onListenerDisconnected()
        isConnected = false
        if (activeInstance === this) {
            activeInstance = null
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            try {
                requestRebind(ComponentName(this, BankNotificationListenerService::class.java))
            } catch (_: Exception) {
            }
        }
    }

    override fun onDestroy() {
        if (activeInstance === this) {
            activeInstance = null
        }
        super.onDestroy()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        val payload = extractFinancialPayload(applicationContext.packageName, sbn) ?: return

        // ALWAYS persist to disk first so notifications are NEVER lost when the app is
        // closed, minimized, frozen by Doze, or mid-restart.
        enqueuePending(applicationContext, payload)

        val ping = onPendingEnqueued
        if (ping != null) {
            mainHandler.post {
                try {
                    ping.invoke()
                } catch (_: Throwable) {
                }
            }
        }
    }
}
