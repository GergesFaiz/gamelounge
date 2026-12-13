import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backend.dart';

void main() {
  testWidgets('app_boots_to_login_when_unauthenticated', (tester) async {
    await pumpApp(tester, FakeBackend());

    expect(find.byKey(const Key('login-screen')), findsOneWidget);
  });
}
