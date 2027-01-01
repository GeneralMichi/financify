package com.financify.financify

import android.Manifest
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.service.notification.NotificationListenerService
import com.google.mlkit.genai.common.DownloadStatus
import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.prompt.Generation
import com.google.mlkit.genai.prompt.GenerativeModel
import com.google.mlkit.genai.prompt.ImagePart
import com.google.mlkit.genai.prompt.TextPart
import com.google.mlkit.genai.prompt.generateContentRequest
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : FlutterActivity() {
    private val notifMethodChannel = "com.financify/notifications"
    private val notifEventChannel = "com.financify/notification_stream"
    private val localAiMethodChannel = "com.financify/local_ai"
    private val requestCodePostNotif = 4021

    private var pendingNotifPermissionResult: MethodChannel.Result? = null
    private val aiScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var generativeModel: GenerativeModel? = null

    private fun getOrCreateModel(): GenerativeModel {
        val current = generativeModel
        if (current != null) return current
        val created = Generation.getClient()
        generativeModel = created
        return created
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, notifMethodChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isNotificationAccessGranted" -> {
                        result.success(isNotificationServiceEnabled())
                    }
                    "openNotificationAccessSettings" -> {
                        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(null)
                    }
                    "getPermissionsStatus" -> {
                        result.success(
                            mapOf(
                                "postNotificationsGranted" to isPostNotificationsGranted(),
                                "notificationListenerAvailable" to isNotificationListenerDeclared(),
                                "notificationListenerGranted" to isNotificationServiceEnabled(),
                                "notificationListenerConnected" to BankNotificationListenerService.isConnected,
                                "ignoringBatteryOptimizations" to isIgnoringBatteryOptimizations(),
                                "pendingNotificationCount" to BankNotificationListenerService.pendingCount(applicationContext),
                                "androidSdkInt" to Build.VERSION.SDK_INT
                            )
                        )
                    }
                    "requestIgnoreBatteryOptimizations" -> {
                        openBatteryOptimizationSettings()
                        result.success(true)
                    }
                    "openAppDetailsSettings" -> {
                        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                            data = Uri.parse("package:$packageName")
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    }
                    "rebindNotificationListener" -> {
                        val ok = requestListenerRebind()
                        result.success(ok)
                    }
                    "requestPostNotificationsPermission" -> {
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                            result.success(true)
                        } else if (isPostNotificationsGranted()) {
                            result.success(true)
                        } else {
                            pendingNotifPermissionResult = result
                            requestPermissions(
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                requestCodePostNotif
                            )
                        }
                    }
                    "showInstantNotification" -> {
                        val id = (call.argument<Int>("id")) ?: 1001
                        val title = call.argument<String>("title") ?: "Financify"
                        val body = call.argument<String>("body") ?: ""
                        PaymentReminderReceiver.showNotification(this, id, title, body)
                        result.success(true)
                    }
                    "schedulePaymentReminder" -> {
                        val id = (call.argument<Int>("id")) ?: 2001
                        val title = call.argument<String>("title") ?: "Recordatorio de pago"
                        val body = call.argument<String>("body") ?: ""
                        val triggerAtMillis = (call.argument<Number>("triggerAtMillis"))?.toLong()
                            ?: (System.currentTimeMillis() + 60_000L)
                        scheduleReminder(id, title, body, triggerAtMillis)
                        result.success(true)
                    }
                    "cancelPaymentReminder" -> {
                        val id = (call.argument<Int>("id")) ?: 2001
                        cancelReminder(id)
                        result.success(true)
                    }
                    "drainPendingNotifications" -> {
                        val queued = BankNotificationListenerService.drainPending(applicationContext)
                        result.success(queued)
                    }
                    "scanActiveNotifications" -> {
                        val found = BankNotificationListenerService.scanActiveNotifications(applicationContext)
                        result.success(found)
                    }
                    "getRecentBankNotifications" -> {
                        val recent = BankNotificationListenerService.getRecentNotifications(applicationContext)
                        result.success(recent)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, notifEventChannel)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    BankNotificationListenerService.onPendingEnqueued = {
                        events?.success(mapOf("ping" to true))
                    }
                }

                override fun onCancel(arguments: Any?) {
                    BankNotificationListenerService.onPendingEnqueued = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, localAiMethodChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCapability" -> {
                        aiScope.launch {
                            val response = try {
                                val model = getOrCreateModel()
                                val status = model.checkStatus()
                                when (status) {
                                    FeatureStatus.AVAILABLE -> mapOf(
                                        "engineName" to "Gemini Nano (Activo en dispositivo)",
                                        "isReady" to true,
                                        "details" to "Gemini Nano corriendo 100% local en tu teléfono + Motor Financiero Exacto."
                                    )
                                    FeatureStatus.DOWNLOADABLE -> {
                                        // Trigger background model download via AICore
                                        aiScope.launch {
                                            try {
                                                model.download().collect { dlStatus ->
                                                    if (dlStatus is DownloadStatus.DownloadCompleted) {
                                                        // Ready on next check
                                                    }
                                                }
                                            } catch (_: Throwable) {}
                                        }
                                        mapOf(
                                            "engineName" to "Gemini Nano (Descargando modelo...)",
                                            "isReady" to false,
                                            "details" to "AICore está descargando Gemini Nano en segundo plano. Mientras tanto usa el Motor Financiero Local."
                                        )
                                    }
                                    FeatureStatus.DOWNLOADING -> mapOf(
                                        "engineName" to "Gemini Nano (Descargando modelo...)",
                                        "isReady" to false,
                                        "details" to "Descargando Gemini Nano en tu dispositivo. Toca actualizar en un momento."
                                    )
                                    else -> mapOf(
                                        "engineName" to "Motor Financiero Local (Nano: status $status)",
                                        "isReady" to false,
                                        "details" to "AICore devolvió estado $status. Revisa en Ajustes → Apps → Android AICore que esté actualizado."
                                    )
                                }
                            } catch (t: Throwable) {
                                mapOf(
                                    "engineName" to "Motor Financiero Local (100% offline)",
                                    "isReady" to false,
                                    "details" to "Motor local activo. Diagnóstico Nano: ${t.javaClass.simpleName}: ${t.message ?: "sin detalle"}"
                                )
                            }
                            withContext(Dispatchers.Main) {
                                result.success(response)
                            }
                        }
                    }
                    "recognizeTextFromImage" -> {
                        val path = call.argument<String>("path").orEmpty()
                        if (path.isEmpty()) {
                            result.success(null)
                        } else {
                            try {
                                val image = InputImage.fromFilePath(
                                    applicationContext,
                                    Uri.fromFile(File(path))
                                )
                                val recognizer = TextRecognition.getClient(
                                    TextRecognizerOptions.DEFAULT_OPTIONS
                                )
                                recognizer.process(image)
                                    .addOnSuccessListener { visionText ->
                                        val allLines = visionText.textBlocks
                                            .flatMap { it.lines }
                                            .filter { it.text.isNotBlank() }
                                            .sortedBy { it.boundingBox?.centerY() ?: 0 }

                                        val rows = mutableListOf<MutableList<com.google.mlkit.vision.text.Text.Line>>()
                                        for (line in allLines) {
                                            val cy = line.boundingBox?.centerY() ?: 0
                                            val lh = (line.boundingBox?.height() ?: 30).coerceAtLeast(20)
                                            val tolerance = (lh * 0.65).toInt().coerceAtLeast(22)
                                            val targetRow = rows.lastOrNull()?.takeIf { row ->
                                                val refY = row.first().boundingBox?.centerY() ?: 0
                                                kotlin.math.abs(cy - refY) <= tolerance
                                            }
                                            if (targetRow != null) {
                                                targetRow.add(line)
                                            } else {
                                                rows.add(mutableListOf(line))
                                            }
                                        }

                                        val formatted = rows.joinToString("\n") { row ->
                                            row.sortedBy { it.boundingBox?.left ?: 0 }
                                                .joinToString(" | ") { it.text.trim() }
                                        }
                                        recognizer.close()
                                        result.success(formatted.ifBlank { visionText.text })
                                    }
                                    .addOnFailureListener {
                                        recognizer.close()
                                        result.success(null)
                                    }
                            } catch (_: Throwable) {
                                result.success(null)
                            }
                        }
                    }
                    "generateText" -> {
                        val userPrompt = call.argument<String>("prompt").orEmpty()
                        val contextFacts = call.argument<String>("context").orEmpty()
                        val imagePath = call.argument<String>("imagePath")
                        val attachmentText = call.argument<String>("attachmentText")
                        aiScope.launch {
                            val generated = try {
                                val model = getOrCreateModel()
                                if (model.checkStatus() == FeatureStatus.AVAILABLE) {
                                    val fullPrompt = buildString {
                                        appendLine("Eres Cify, el asesor financiero personal privado de Financify en México.")
                                        appendLine("Responde en español natural, directo, cercano y conciso.")
                                        appendLine("REGLAS IMPORTANTES:")
                                        appendLine("- PROHIBIDO decir 'Hola, soy Cify...' en cada respuesta. Responde directo a la pregunta del usuario.")
                                        appendLine("- PROHIBIDO pedir 'más contexto' o preguntar '¿a qué te refieres con ingresos/egresos?'. Los montos y movimientos exactos de este mes y del mes pasado YA están en DATOS LOCALES EXACTOS; úsalos para explicar el porqué citando los conceptos y cifras reales.")
                                        appendLine("- Sigue el hilo de la MEMORIA DE ESTA CONVERSACIÓN y ÚLTIMOS MENSAJES si están presentes.")
                                        appendLine("- Usa ÚNICAMENTE los datos locales exactos y el contenido adjunto de abajo; NO inventes cifras ni cuentas.")
                                        appendLine("- Si el usuario adjunta un contrato de TDC, préstamo, ticket o imagen, analiza claramente: CAT/tasa, comisiones/anualidad, ventajas, riesgos y si le conviene según su situación actual.")
                                        appendLine("- Usa formato limpio con viñetas '•' y negritas moderadas si ayudan a leer mejor.")
                                        appendLine()
                                        appendLine("DATOS LOCALES EXACTOS:")
                                        appendLine(contextFacts)
                                        if (!attachmentText.isNullOrBlank()) {
                                            appendLine()
                                            appendLine("CONTENIDO DEL ARCHIVO / IMAGEN ADJUNTA:")
                                            appendLine(attachmentText.take(4500))
                                        }
                                        appendLine()
                                        appendLine("PREGUNTA DEL USUARIO:")
                                        appendLine(userPrompt)
                                        appendLine()
                                        appendLine("RESPUESTA:")
                                    }

                                    val bitmap = if (!imagePath.isNullOrBlank()) {
                                        decodeScaledBitmap(imagePath, 1024)
                                    } else {
                                        null
                                    }

                                    val resp = if (bitmap != null) {
                                        try {
                                            val req = generateContentRequest(
                                                ImagePart(bitmap),
                                                TextPart(fullPrompt)
                                            ) {}
                                            model.generateContent(req)
                                        } catch (_: Throwable) {
                                            model.generateContent(fullPrompt)
                                        } finally {
                                            bitmap.recycle()
                                        }
                                    } else {
                                        model.generateContent(fullPrompt)
                                    }
                                    resp.candidates.firstOrNull()?.text?.trim()
                                } else {
                                    null
                                }
                            } catch (_: Throwable) {
                                null
                            }
                            withContext(Dispatchers.Main) {
                                result.success(generated)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onResume() {
        super.onResume()
        if (isNotificationServiceEnabled() && !BankNotificationListenerService.isConnected) {
            requestListenerRebind()
        }
    }

    override fun onDestroy() {
        BankNotificationListenerService.onPendingEnqueued = null
        generativeModel?.close()
        generativeModel = null
        aiScope.cancel()
        super.onDestroy()
    }

    private fun decodeScaledBitmap(path: String, maxDim: Int): Bitmap? {
        return try {
            val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(path, opts)
            val w = opts.outWidth
            val h = opts.outHeight
            if (w <= 0 || h <= 0) return null
            var sample = 1
            while (w / sample > maxDim * 2 || h / sample > maxDim * 2) {
                sample *= 2
            }
            val decodeOpts = BitmapFactory.Options().apply { inSampleSize = sample }
            val bmp = BitmapFactory.decodeFile(path, decodeOpts) ?: return null
            val scale = minOf(maxDim.toFloat() / bmp.width, maxDim.toFloat() / bmp.height, 1f)
            if (scale < 1f) {
                val scaled = Bitmap.createScaledBitmap(
                    bmp,
                    (bmp.width * scale).toInt().coerceAtLeast(1),
                    (bmp.height * scale).toInt().coerceAtLeast(1),
                    true
                )
                bmp.recycle()
                scaled
            } else {
                bmp
            }
        } catch (_: Throwable) {
            null
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == requestCodePostNotif) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingNotifPermissionResult?.success(granted)
            pendingNotifPermissionResult = null
        }
    }

    private fun isPostNotificationsGranted(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
    }

    private fun isNotificationListenerDeclared(): Boolean {
        return try {
            val cn = ComponentName(this, BankNotificationListenerService::class.java)
            packageManager.getServiceInfo(cn, 0)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun isNotificationServiceEnabled(): Boolean {
        val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
            ?: return false
        return flat.contains(packageName)
    }

    private fun isIgnoringBatteryOptimizations(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        return try {
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            pm.isIgnoringBatteryOptimizations(packageName)
        } catch (_: Exception) {
            false
        }
    }

    private fun openBatteryOptimizationSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        try {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:$packageName")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
        } catch (_: Exception) {
            try {
                val fallback = Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(fallback)
            } catch (_: Exception) {
            }
        }
    }

    private fun requestListenerRebind(): Boolean {
        if (!isNotificationServiceEnabled()) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            return try {
                NotificationListenerService.requestRebind(
                    ComponentName(this, BankNotificationListenerService::class.java)
                )
                true
            } catch (_: Exception) {
                false
            }
        }
        return false
    }

    private fun scheduleReminder(id: Int, title: String, body: String, triggerAtMillis: Long) {
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(this, PaymentReminderReceiver::class.java).apply {
            putExtra(PaymentReminderReceiver.EXTRA_ID, id)
            putExtra(PaymentReminderReceiver.EXTRA_TITLE, title)
            putExtra(PaymentReminderReceiver.EXTRA_BODY, body)
        }
        val pendingIntent = PendingIntent.getBroadcast(
            this,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
        } else {
            alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
        }
    }

    private fun cancelReminder(id: Int) {
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(this, PaymentReminderReceiver::class.java)
        val pendingIntent = PendingIntent.getBroadcast(
            this,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        alarmManager.cancel(pendingIntent)
    }
}
