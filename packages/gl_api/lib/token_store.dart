import 'models.dart';

abstract class TokenStore {
  Future<AuthTokens?> read();
  Future<void> write(AuthTokens t);
  Future<void> clear();
}

/// In-memory store, for tests and for platforms without secure storage.
class MemoryTokenStore implements TokenStore {
  AuthTokens? _tokens;

  @override
  Future<AuthTokens?> read() async => _tokens;

  @override
  Future<void> write(AuthTokens t) async => _tokens = t;

  @override
  Future<void> clear() async => _tokens = null;
}
