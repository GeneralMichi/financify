import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class NativeBankNotificationEvent {
  final String packageName;
  final String title;
  final String text;
  final DateTime receivedAt;

  const NativeBankNotificationEvent({
    required this.packageName,
    required this.title,
    required this.text,
    required this.receivedAt,
  });
}

class LocalAiCapability {
  final String engineName;
  final bool isOnDeviceLlmReady;
  final String platformDetails;

  const LocalAiCapability({
    required this.engineName,
    required this.isOnDeviceLlmReady,
    required this.platformDetails,
  });
}

/// Bridges Flutter with:
/// 1. Android NotificationListenerService (read bank notifications locally)
/// 2. On-device LLM runtimes (Gemini Nano / AICore on Android, Foundation Models / local LLM on iOS)
class NativeBridge {
  static const MethodChannel _notifMethod =
      MethodChannel('com.financify/notifications');
  static const EventChannel _notifEvents =
      EventChannel('com.financify/notification_stream');
  static const MethodChannel _aiMethod =
      MethodChannel('com.financify/local_ai');

  static bool get isAndroid => !kIsWeb && Platform.isAndroid;
  static bool get isIOS => !kIsWeb && Platform.isIOS;

  static Future<bool> isNotificationAccessGranted() async {
    if (!isAndroid) return false;
    try {
      final result =
          await _notifMethod.invokeMethod<bool>('isNotificationAccessGranted');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openNotificationAccessSettings() async {
    if (!isAndroid) return;
    try {
      await _notifMethod.invokeMethod<void>('openNotificationAccessSettings');
    } catch (_) {}
  }

  static Stream<NativeBankNotificationEvent> notificationStream() {
    if (!isAndroid) return const Stream.empty();
    return _notifEvents.receiveBroadcastStream().map((event) {
      final map = Map<String, dynamic>.from(event as Map);
      return NativeBankNotificationEvent(
        packageName: (map['packageName'] as String?) ?? '',
        title: (map['title'] as String?) ?? '',
        text: (map['text'] as String?) ?? '',
        receivedAt: DateTime.fromMillisecondsSinceEpoch(
          (map['timestamp'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
        ),
      );
    });
  }

  static Future<LocalAiCapability> detectLocalAiCapability() async {
    try {
      final res = await _aiMethod.invokeMethod<Map<dynamic, dynamic>>(
        'getCapability',
      );
      if (res != null) {
        return LocalAiCapability(
          engineName: (res['engineName'] as String?) ?? 'Motor Financiero Local',
          isOnDeviceLlmReady: (res['isReady'] as bool?) ?? false,
          platformDetails: (res['details'] as String?) ?? '',
        );
      }
    } catch (_) {
      // Fallback when running on simulator/test or without native LLM model downloaded.
    }

    if (isAndroid) {
      return const LocalAiCapability(
        engineName: 'Híbrido (Motor Local + Gemini Nano listo)',
        isOnDeviceLlmReady: false,
        platformDetails:
            'Motor determinista activo. Compatible con Gemini Nano (AICore) o Gemma local.',
      );
    }
    if (isIOS) {
      return const LocalAiCapability(
        engineName: 'Híbrido (Motor Local + LLM iOS listo)',
        isOnDeviceLlmReady: false,
        platformDetails:
            'Motor determinista activo. Preparado para Foundation Models / llama.cpp (Metal).',
      );
    }
    return const LocalAiCapability(
      engineName: 'Motor Financiero Local',
      isOnDeviceLlmReady: false,
      platformDetails: 'Ejecución 100% offline en el dispositivo.',
    );
  }

  /// Sends a grounded prompt to the native on-device LLM if ready; returns null to trigger deterministic fallback.
  static Future<String?> generateOnDeviceRefinement({
    required String userQuestion,
    required String groundedFinancialFacts,
  }) async {
    try {
      final response = await _aiMethod.invokeMethod<String>('generateText', {
        'prompt': userQuestion,
        'context': groundedFinancialFacts,
      });
      if (response != null && response.trim().isNotEmpty) {
        return response.trim();
      }
    } catch (_) {}
    return null;
  }
}
