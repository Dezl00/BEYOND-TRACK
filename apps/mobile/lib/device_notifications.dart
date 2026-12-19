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
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        return await const MethodChannel(
              'online.beyondtrack.app/device',
            ).invokeMethod<bool>('notificationSoundEnabled') ??
            true;
      } on MissingPluginException {
        return true;
      } on PlatformException {
        // A failed channel query must not prevent push registration.
        return true;
      }
    }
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

  Future<void> foregroundSound(bool enabled) async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
            alert: false,
            badge: false,
            sound: enabled,
          );
    }
  }

  final pending = ValueNotifier(false);
  bool syncing = false;
  Future<void> setPreference(String user, bool enabled) async {
    if (enabled) {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      final permission = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (permission.authorizationStatus != AuthorizationStatus.authorized &&
          permission.authorizationStatus != AuthorizationStatus.provisional)
        throw const NotificationPermissionDenied();
    }
    await foregroundSound(enabled);
    await api.storage.write(key: 'notify:$user', value: enabled ? '1' : '0');
    await api.storage.write(
      key: 'notifyPending:$user',
      value: enabled ? '1' : '0',
    );
    pending.value = true;
    unawaited(sync(user));
  }

  Future<void> sync(String user) async {
    if (syncing || api.session == null) return;
    syncing = true;
    final session = api.session;
    try {
      final desired = await api.storage.read(key: 'notifyPending:$user');
      if (api.session != session) return;
      final synced = await api.storage.read(key: 'notifySynced:$user');
      if (api.session != session) return;
      pending.value = desired != null && desired != synced;
      if (!pending.value) return;
      await update(user, desired == '1', requestPermission: false);
      if (api.session == session)
        await api.storage.write(key: 'notifySynced:$user', value: desired);
      if (api.session == session)
        pending.value =
            await api.storage.read(key: 'notifyPending:$user') != desired;
    } catch (_) {
      // Keep the preference for the next sync after connectivity returns.
    } finally {
      syncing = false;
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
  }

  void detach() {
    pending.value = false;
    refresh?.cancel();
    refresh = null;
    registered = null;
  }
}
