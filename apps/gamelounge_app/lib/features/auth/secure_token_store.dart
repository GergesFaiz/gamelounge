import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:gl_api/gl_api.dart';

/// Keeps the tokens in the platform keystore (Keychain, Keystore, DPAPI on Windows, WebCrypto on web).
class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage]) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _key = 'gl.tokens';

  @override
  Future<AuthTokens?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    try {
      return AuthTokens.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      // A corrupt entry is the same as no session.
      await clear();
      return null;
    }
  }

  @override
  Future<void> write(AuthTokens t) => _storage.write(key: _key, value: jsonEncode(t.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
