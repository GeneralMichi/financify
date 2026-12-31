package com.financify.financify

import android.content.Intent
import android.content.pm.PackageManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val notifMethodChannel = "com.financify/notifications"
    private val notifEventChannel = "com.financify/notification_stream"
    private val localAiMethodChannel = "com.financify/local_ai"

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
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, notifEventChannel)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    BankNotificationListenerService.onNotificationReceived = { payload ->
                        events?.success(payload)
                    }
                }

                override fun onCancel(arguments: Any?) {
                    BankNotificationListenerService.onNotificationReceived = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, localAiMethodChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getCapability" -> {
                        val hasAiCore = isPackageInstalled("com.google.android.aicore")
                        result.success(
                            mapOf(
                                "engineName" to if (hasAiCore) {
                                    "Gemini Nano (AICore detectado)"
                                } else {
                                    "Motor Financiero Local (LLM opcional)"
                                },
                                // Set true once ML Kit GenAI / MediaPipe LLM model weights are attached
                                "isReady" to false,
                                "details" to if (hasAiCore) {
                                    "Dispositivo compatible con Gemini Nano. Motor determinista activo al 100% offline."
                                } else {
                                    "Motor determinista activo al 100% offline. Compatible con Gemma local vía MediaPipe."
                                }
                            )
                        )
                    }
                    "generateText" -> {
                        // Returns null so Flutter uses the deterministic Layer 1 answer until on-device LLM weights are loaded.
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun isNotificationServiceEnabled(): Boolean {
        val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
            ?: return false
        return flat.contains(packageName)
    }

    private fun isPackageInstalled(targetPackage: String): Boolean {
        return try {
            packageManager.getPackageInfo(targetPackage, 0)
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }
    }
}
