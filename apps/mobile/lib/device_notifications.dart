import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'api.dart';
import 'package:flutter/services.dart';

class NotificationPermissionDenied implements Exception {
  const NotificationPermissionDenied({this.soundDisabled = false});
  final bool soundDisabled;
}

class DeviceNotifications {
  final TrackApi api;
  DeviceNotifications(this.api);
  StreamSubscription<String>? refresh;
  String? registered;
  Future<bool> authorized() async {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    return settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
  }

  Future<bool> soundEnabled() async {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    final settings = await FirebaseMessaging.instance.getNotificationSettings();
    return settings.authorizationStatus == AuthorizationStatus.authorized &&
        settings.sound == AppleNotificationSetting.enabled;
  }

  Future<void> openSettings() => const MethodChannel(
    'online.beyondtrack.app/device',
  ).invokeMethod<void>('notificationSettings');

  Future<void> firstLaunch() async {
    try {
      if (await api.storage.read(key: 'promptedForPush') == '1') return;
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      await api.storage.write(key: 'promptedForPush', value: '1');
    } catch (_) {
      // Retry on a later launch if platform initialization failed.
    }
  }

  Future<void> update(
    String user,
    bool enabled, {
    bool requestPermission = true,
  }) async {
    final session = api.session;
    await refresh?.cancel();
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    final messaging = FirebaseMessaging.instance;
    if (enabled) {
      final permission = requestPermission
          ? await messaging.requestPermission(
              alert: true,
              badge: true,
              sound: true,
            )
          : await messaging.getNotificationSettings();
      if (permission.authorizationStatus != AuthorizationStatus.authorized &&
          permission.authorizationStatus != AuthorizationStatus.provisional) {
        throw const NotificationPermissionDenied();
      }
      if (defaultTargetPlatform == TargetPlatform.iOS &&
          requestPermission &&
          (permission.authorizationStatus != AuthorizationStatus.authorized ||
              permission.sound != AppleNotificationSetting.enabled)) {
        throw const NotificationPermissionDenied(soundDisabled: true);
      }
      final token = await messaging.getToken().timeout(
        const Duration(seconds: 20),
      );
      if (api.session != session) return;
      if (token == null) throw StateError('FCM token unavailable');
      await api.call('/api/v1/android/push', {'token': token});
      registered = token;
      if (api.session != session) return;
      refresh = messaging.onTokenRefresh.listen((token) async {
        if (api.session != session) return;
        try {
          await api.call('/api/v1/android/push', {'token': token});
          registered = token;
        } catch (_) {
          /* Retry registration on the next unlock. */
        }
      });
    } else {
      final token = registered ?? await messaging.getToken();
      if (token != null)
        await api.call('/api/v1/android/push', {
          'token': token,
          'remove': true,
        });
      await messaging.deleteToken();
      registered = null;
    }
    await api.storage.write(key: 'notify:$user', value: enabled ? '1' : '0');
  }

  void detach() {
    refresh?.cancel();
    refresh = null;
    registered = null;
  }
}
