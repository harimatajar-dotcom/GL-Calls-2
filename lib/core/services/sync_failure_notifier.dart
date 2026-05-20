import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Shows a system (push-style) notification with sound when a call sync
/// fails to complete. Uses a stable notification id so repeated failures
/// REPLACE the existing notification instead of stacking — the user sees
/// one persistent "sync failed" alert, not a flood.
///
/// Safe to call from any isolate (main, WorkManager, background service)
/// — the plugin is lazy-initialized on first use.
class SyncFailureNotifier {
  static const String _channelId = 'gl_dialer_sync_failure';
  static const String _channelName = 'Call Sync Failures';
  static const String _channelDescription =
      'Plays a sound and shows a notification whenever a call recording '
      'fails to reach the server. Tap to open the app and retry.';
  static const int _notificationId = 998;

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  /// Lazily ensure the plugin and channel are set up. Idempotent.
  static Future<void> _ensureInitialized() async {
    if (_initialized) return;
    try {
      const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const initSettings = InitializationSettings(android: androidSettings);
      await _plugin.initialize(initSettings);

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          _channelName,
          description: _channelDescription,
          importance: Importance.high,
          playSound: true,
          enableVibration: true,
        ),
      );

      _initialized = true;
      debugPrint('[SyncFailureNotifier] Initialized');
    } catch (e) {
      debugPrint('[SyncFailureNotifier] Init failed: $e');
    }
  }

  /// Public init hook for app startup so the channel exists before the
  /// first sync attempt. Calling [notify] also initializes — this just
  /// front-loads the work to startup.
  static Future<void> initialize() => _ensureInitialized();

  /// Show / refresh the "sync failed" notification. Takes a [reason]
  /// shown to the user, plus an optional [count] of affected calls.
  static Future<void> notify({
    required String reason,
    int count = 1,
  }) async {
    await _ensureInitialized();
    if (!_initialized) return;

    final title = count > 1
        ? '⚠️ $count calls not synced'
        : '⚠️ Call sync failed';
    final body = count > 1
        ? '$count call recordings could not reach the server. Tap to open and retry.'
        : '$reason Tap to open and retry.';

    try {
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
          autoCancel: true,
          icon: '@mipmap/ic_launcher',
          color: const Color(0xFFE53935),
          styleInformation: BigTextStyleInformation(
            body,
            contentTitle: title,
          ),
        ),
      );

      await _plugin.show(_notificationId, title, body, details);
      debugPrint('[SyncFailureNotifier] Shown: $title — $body');
    } catch (e) {
      debugPrint('[SyncFailureNotifier] Show failed: $e');
    }
  }

  /// Dismiss the active failure notification — call after a sweep
  /// completes with zero remaining failures so the user isn't left
  /// staring at a stale alert.
  static Future<void> clear() async {
    try {
      await _plugin.cancel(_notificationId);
    } catch (_) {
      // Swallowed: notification may not exist yet.
    }
  }
}
