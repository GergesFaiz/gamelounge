import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/features/auth/secure_token_store.dart';
import 'package:gl_api/gl_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('secure_token_store_round_trips_and_clears', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = SecureTokenStore();

    expect(await store.read(), isNull);
    await store.write(const AuthTokens(accessToken: 'a', refreshToken: 'r'));
    expect((await store.read())?.refreshToken, 'r');
    await store.clear();
    expect(await store.read(), isNull);
  });

  test('corrupt_entry_reads_as_signed_out', () async {
    FlutterSecureStorage.setMockInitialValues({'gl.tokens': 'not json'});

    expect(await SecureTokenStore().read(), isNull);
  });
}
