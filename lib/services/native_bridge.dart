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

class AppPermissionsStatus {
  final bool postNotificationsGranted;
  final bool notificationListenerAvailable;
  final bool notificationListenerGranted;
  final bool notificationListenerConnected;
  final bool ignoringBatteryOptimizations;
  final int pendingNotificationCount;
  final int androidSdkInt;

  const AppPermissionsStatus({
    required this.postNotificationsGranted,
    required this.notificationListenerAvailable,
    required this.notificationListenerGranted,
    this.notificationListenerConnected = false,
    this.ignoringBatteryOptimizations = false,
    this.pendingNotificationCount = 0,
    required this.androidSdkInt,
  });

  bool get allEssentialReady => postNotificationsGranted;
}

/// Bridges Flutter with:
/// 1. Android NotificationListenerService (read bank notifications locally)
/// 2. Android POST_NOTIFICATIONS & local scheduled payment reminders
/// 3. On-device LLM runtimes (Gemini Nano / AICore on Android, Foundation Models / local LLM on iOS)
class NativeBridge {
  static const MethodChannel _notifMethod = MethodChannel(
    'com.financify/notifications',
  );
  static const EventChannel _notifEvents = EventChannel(
    'com.financify/notification_stream',
  );
  static const MethodChannel _aiMethod = MethodChannel(
    'com.financify/local_ai',
  );

  static bool get isAndroid => !kIsWeb && Platform.isAndroid;
  static bool get isIOS => !kIsWeb && Platform.isIOS;

  static Future<AppPermissionsStatus> getPermissionsStatus() async {
    if (!isAndroid) {
      return const AppPermissionsStatus(
        postNotificationsGranted: false,
        notificationListenerAvailable: false,
        notificationListenerGranted: false,
        androidSdkInt: 0,
      );
    }
    try {
      final map = await _notifMethod.invokeMethod<Map<dynamic, dynamic>>(
        'getPermissionsStatus',
      );
      if (map != null) {
        return AppPermissionsStatus(
          postNotificationsGranted:
              (map['postNotificationsGranted'] as bool?) ?? false,
          notificationListenerAvailable:
              (map['notificationListenerAvailable'] as bool?) ?? false,
          notificationListenerGranted:
              (map['notificationListenerGranted'] as bool?) ?? false,
          notificationListenerConnected:
              (map['notificationListenerConnected'] as bool?) ?? false,
          ignoringBatteryOptimizations:
              (map['ignoringBatteryOptimizations'] as bool?) ?? false,
          pendingNotificationCount:
              (map['pendingNotificationCount'] as int?) ?? 0,
          androidSdkInt: (map['androidSdkInt'] as int?) ?? 0,
        );
      }
    } catch (_) {}
    return const AppPermissionsStatus(
      postNotificationsGranted: false,
      notificationListenerAvailable: false,
      notificationListenerGranted: false,
      androidSdkInt: 0,
    );
  }

  static Future<bool> requestPostNotificationsPermission() async {
    if (!isAndroid) return false;
    try {
      final granted = await _notifMethod.invokeMethod<bool>(
        'requestPostNotificationsPermission',
      );
      return granted ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> showInstantNotification({
    required int id,
    required String title,
    required String body,
  }) async {
    if (!isAndroid) return false;
    try {
      final ok = await _notifMethod.invokeMethod<bool>(
        'showInstantNotification',
        {'id': id, 'title': title, 'body': body},
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> schedulePaymentReminder({
    required int id,
    required String title,
    required String body,
    required DateTime triggerAt,
  }) async {
    if (!isAndroid) return false;
    try {
      final ok = await _notifMethod.invokeMethod<bool>(
        'schedulePaymentReminder',
        {
          'id': id,
          'title': title,
          'body': body,
          'triggerAtMillis': triggerAt.millisecondsSinceEpoch,
        },
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> cancelPaymentReminder(int id) async {
    if (!isAndroid) return;
    try {
      await _notifMethod.invokeMethod<void>('cancelPaymentReminder', {
        'id': id,
      });
    } catch (_) {}
  }

  static Future<bool> isNotificationAccessGranted() async {
    if (!isAndroid) return false;
    try {
      final result = await _notifMethod.invokeMethod<bool>(
        'isNotificationAccessGranted',
      );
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

  static Future<void> requestIgnoreBatteryOptimizations() async {
    if (!isAndroid) return;
    try {
      await _notifMethod.invokeMethod<void>(
        'requestIgnoreBatteryOptimizations',
      );
    } catch (_) {}
  }

  static Future<void> openAppDetailsSettings() async {
    if (!isAndroid) return;
    try {
      await _notifMethod.invokeMethod<void>('openAppDetailsSettings');
    } catch (_) {}
  }

  static Future<bool> rebindNotificationListener() async {
    if (!isAndroid) return false;
    try {
      final ok = await _notifMethod.invokeMethod<bool>(
        'rebindNotificationListener',
      );
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<List<NativeBankNotificationEvent>>
  drainPendingNotifications() async {
    return _invokeNotificationList('drainPendingNotifications');
  }

  static Future<List<NativeBankNotificationEvent>>
  scanActiveNotifications() async {
    return _invokeNotificationList('scanActiveNotifications');
  }

  static Future<List<NativeBankNotificationEvent>>
  getRecentBankNotifications() async {
    return _invokeNotificationList('getRecentBankNotifications');
  }

  static Future<List<NativeBankNotificationEvent>> _invokeNotificationList(
    String method,
  ) async {
    if (!isAndroid) return const [];
    try {
      final raw = await _notifMethod.invokeMethod<List<dynamic>>(method);
      if (raw == null) return const [];
      return raw.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        return NativeBankNotificationEvent(
          packageName: (map['packageName'] as String?) ?? '',
          title: (map['title'] as String?) ?? '',
          text: (map['text'] as String?) ?? '',
          receivedAt: DateTime.fromMillisecondsSinceEpoch(
            (map['timestamp'] as int?) ?? DateTime.now().millisecondsSinceEpoch,
          ),
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Emits whenever the native NotificationListenerService persists a new bank
  /// notification to disk so Flutter can immediately drain the queue.
  static Stream<void> notificationPingStream() {
    if (!isAndroid) return const Stream.empty();
    return _notifEvents.receiveBroadcastStream().map((_) {});
  }

  static Stream<NativeBankNotificationEvent> notificationStream() {
    if (!isAndroid) return const Stream.empty();
    return _notifEvents
        .receiveBroadcastStream()
        .where((event) {
          return event is Map && event.containsKey('packageName');
        })
        .map((event) {
          final map = Map<String, dynamic>.from(event as Map);
          return NativeBankNotificationEvent(
            packageName: (map['packageName'] as String?) ?? '',
            title: (map['title'] as String?) ?? '',
            text: (map['text'] as String?) ?? '',
            receivedAt: DateTime.fromMillisecondsSinceEpoch(
              (map['timestamp'] as int?) ??
                  DateTime.now().millisecondsSinceEpoch,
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
          engineName:
              (res['engineName'] as String?) ?? 'Motor Financiero Local',
          isOnDeviceLlmReady: (res['isReady'] as bool?) ?? false,
          platformDetails: (res['details'] as String?) ?? '',
        );
      }
    } catch (_) {}

    if (isAndroid) {
      return const LocalAiCapability(
        engineName: 'Híbrido (Motor Local + Gemini Nano listo)',
        isOnDeviceLlmReady: false,
        platformDetails: 'Motor determinista activo. Compatible con Gemini Nano (AICore) o Gemma local.',
      );
    }
    if (isIOS) {
      return const LocalAiCapability(
        engineName: 'Híbrido (Motor Local + LLM iOS listo)',
        isOnDeviceLlmReady: false,
        platformDetails: 'Motor determinista activo. Preparado para Foundation Models / llama.cpp (Metal).',
      );
    }
    return const LocalAiCapability(
      engineName: 'Motor Financiero Local',
      isOnDeviceLlmReady: false,
      platformDetails: 'Ejecución 100% offline en el dispositivo.',
    );
  }

  /// Runs 100% local on-device OCR (ML Kit Text Recognition) on a screenshot/image.
  static Future<String?> recognizeTextFromImage(String imagePath) async {
    if (!isAndroid) return null;
    try {
      final text = await _aiMethod.invokeMethod<String>(
        'recognizeTextFromImage',
        {'path': imagePath},
      );
      if (text != null && text.trim().isNotEmpty) {
        return text;
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> generateOnDeviceRefinement({
    required String userQuestion,
    required String groundedFinancialFacts,
    String? imagePath,
    String? attachmentText,
  }) async {
    try {
      final response = await _aiMethod.invokeMethod<String>('generateText', {
        'prompt': userQuestion,
        'context': groundedFinancialFacts,
        'imagePath': ?imagePath,
        'attachmentText': ?attachmentText,
      });
      if (response != null && response.trim().isNotEmpty) {
        return response.trim();
      }
    } catch (_) {}
    return null;
  }
}
