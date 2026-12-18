import 'dart:convert';

abstract interface class PhoneNotifications {
  Future<bool> optedIn(String accountId);
  Future<void> setOptIn(String accountId, bool enabled);
  Future<String?> registrationId({required bool requestPermission});
  Stream<String> get registrationChanges;
  Future<void> deactivate();
}

String notificationPreferenceKey(String endpoint, String accountId) =>
    'eftr-push-${base64Url.encode(utf8.encode('$endpoint:$accountId'))}';
