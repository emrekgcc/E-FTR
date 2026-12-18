import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'phone_notifications.dart';

class FirebasePhoneNotifications implements PhoneNotifications {
  FirebasePhoneNotifications._(this._endpoint, this._options);

  static PhoneNotifications? forEndpoint(String endpoint) {
    const project = String.fromEnvironment('EFTR_FCM_PROJECT');
    const appId = String.fromEnvironment('EFTR_FCM_APP_ID');
    const apiKey = String.fromEnvironment('EFTR_FCM_API_KEY');
    const sender = String.fromEnvironment('EFTR_FCM_SENDER_ID');
    if (kIsWeb ||
        !{
          TargetPlatform.android,
          TargetPlatform.iOS,
        }.contains(defaultTargetPlatform) ||
        Uri.tryParse(endpoint)?.scheme != 'https' ||
        [project, appId, apiKey, sender].any((value) => value.isEmpty)) {
      return null;
    }
    return FirebasePhoneNotifications._(
      endpoint,
      const FirebaseOptions(
        apiKey: apiKey,
        appId: appId,
        messagingSenderId: sender,
        projectId: project,
        iosBundleId: 'com.emrekucukgocer.eftr',
      ),
    );
  }

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  final String _endpoint;
  final FirebaseOptions _options;
  Future<FirebaseMessaging>? _initializing;

  Future<FirebaseMessaging> _messaging() async {
    final pending = _initializing ??= _initialize();
    try {
      return await pending;
    } catch (_) {
      if (identical(_initializing, pending)) _initializing = null;
      rethrow;
    }
  }

  Future<FirebaseMessaging> _initialize() async {
    final app = Firebase.apps.isEmpty
        ? await Firebase.initializeApp(options: _options)
        : Firebase.app();
    if (app.options.projectId != _options.projectId ||
        app.options.appId != _options.appId) {
      throw StateError(
        'Bildirim projesi uygulama yapılandırmasıyla eşleşmiyor.',
      );
    }
    return FirebaseMessaging.instance;
  }

  @override
  Future<bool> optedIn(String accountId) async =>
      await _storage.read(
        key: notificationPreferenceKey(_endpoint, accountId),
      ) ==
      '1';

  @override
  Future<void> setOptIn(String accountId, bool enabled) => _storage.write(
    key: notificationPreferenceKey(_endpoint, accountId),
    value: enabled ? '1' : '0',
  );

  @override
  Future<String?> registrationId({required bool requestPermission}) async {
    final messaging = await _messaging();
    final permission = requestPermission
        ? await messaging.requestPermission()
        : await messaging.getNotificationSettings();
    if (permission.authorizationStatus != AuthorizationStatus.authorized &&
        permission.authorizationStatus != AuthorizationStatus.provisional) {
      return null;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      for (var attempt = 0; attempt < 12; attempt++) {
        if (await messaging.getAPNSToken() != null) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      if (await messaging.getAPNSToken() == null) return null;
    }
    final result = Completer<String>();
    final listener = messaging.onRegistered.listen(
      (id) {
        if (!result.isCompleted) result.complete(id);
      },
      onError: (Object error) {
        if (!result.isCompleted) result.completeError(error);
      },
    );
    try {
      final values = await Future.wait<Object?>([
        result.future.timeout(const Duration(seconds: 20)),
        () async {
          await messaging.setAutoInitEnabled(true);
          await messaging.register();
          return null;
        }(),
      ], eagerError: true);
      return values.first as String;
    } finally {
      await listener.cancel();
    }
  }

  @override
  Stream<String> get registrationChanges =>
      FirebaseMessaging.instance.onRegistered;

  @override
  Future<void> deactivate() async {
    final messaging = await _messaging();
    await messaging.setAutoInitEnabled(false);
    await messaging.unregister();
  }
}
