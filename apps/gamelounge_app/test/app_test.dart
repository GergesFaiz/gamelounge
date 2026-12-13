import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/app/providers.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backend.dart';

void main() {
  testWidgets('app_boots_to_login_when_unauthenticated', (tester) async {
    await pumpApp(tester, FakeBackend());

    expect(find.byKey(const Key('login-screen')), findsOneWidget);
  });

  testWidgets('locale_comes_from_app_locale_provider', (tester) async {
    await pumpApp(tester, FakeBackend(), overrides: [appLocaleProvider.overrideWithValue(const Locale('en'))]);

    expect(find.text('Sign in'), findsWidgets);
    expect(Directionality.of(tester.element(find.byKey(const Key('login-screen')))), TextDirection.ltr);
  });

  test('e2e_locale_reads_lang_query', () {
    expect(localeFromUri(Uri.parse('http://x/?lang=en#/login')), const Locale('en'));
    expect(localeFromUri(Uri.parse('http://x/')), const Locale('ar'));
    expect(localeFromUri(Uri.parse('http://x/?lang=fr')), const Locale('ar'));
  });
}
