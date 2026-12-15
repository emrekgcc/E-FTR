import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class SessionStorage {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

class DeviceSessionStorage implements SessionStorage {
  DeviceSessionStorage._(String endpoint)
    : _key = 'eftr-session-${base64Url.encode(utf8.encode(endpoint))}';

  static SessionStorage? forEndpoint(String endpoint) {
    final uri = Uri.tryParse(endpoint);
    const supported = {
      TargetPlatform.android,
      TargetPlatform.iOS,
      TargetPlatform.windows,
    };
    if (kIsWeb ||
        !supported.contains(defaultTargetPlatform) ||
        uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return null;
    }
    return DeviceSessionStorage._(endpoint);
  }

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  final String _key;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String token) => _storage.write(key: _key, value: token);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
