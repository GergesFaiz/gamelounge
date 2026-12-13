import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/app/providers.dart';
import 'package:gl_api/gl_api.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'support/fake_backend.dart';

Future<void> logIn(WidgetTester tester, {String phone = '01012345678', String password = 'secret'}) async {
  await tester.enterText(find.byKey(const Key('login-phone')), phone);
  await tester.enterText(find.byKey(const Key('login-password')), password);
  await tester.tap(find.byKey(const Key('login-submit')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('login_with_arabic_digits_phone_succeeds', (tester) async {
    final backend = FakeBackend()..signInAs(Role.cashier);
    final tokens = await pumpApp(tester, backend);

    await logIn(tester, phone: '٠١٠١٢٣٤٥٦٧٨');

    expect(backend.lastBody('POST', '/api/v1/auth/login')!['phone'], '01012345678');
    expect((await tokens.read())?.accessToken, 'a1');
    expect(find.byKey(const Key('login-screen')), findsNothing);
  });

  testWidgets('cashier_lands_on_floor', (tester) async {
    final backend = FakeBackend()..signInAs(Role.cashier);
    await pumpApp(tester, backend);

    await logIn(tester);

    expect(find.byKey(const Key('floor-screen')), findsOneWidget);
  });

  testWidgets('owner_lands_on_dashboard', (tester) async {
    final backend = FakeBackend()..signInAs(Role.owner);
    await pumpApp(tester, backend);

    await logIn(tester);

    expect(find.byKey(const Key('dashboard-screen')), findsOneWidget);
  });

  testWidgets('cashier_cannot_open_dashboard_route_redirects_to_floor', (tester) async {
    final backend = FakeBackend()..signInAs(Role.cashier);
    await pumpApp(tester, backend);
    await logIn(tester);

    final container = ProviderScope.containerOf(tester.element(find.byKey(const Key('floor-screen'))));
    container.read(routerProvider).go('/dashboard');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard-screen')), findsNothing);
    expect(find.byKey(const Key('floor-screen')), findsOneWidget);
  });

  testWidgets('wrong_password_shows_arabic_error', (tester) async {
    final backend = FakeBackend()..signInAs(Role.cashier);
    final tokens = await pumpApp(tester, backend);

    await logIn(tester, password: 'wrong');

    expect(find.text('رقم الموبايل أو كلمة المرور غير صحيحة'), findsOneWidget);
    expect(find.byKey(const Key('login-screen')), findsOneWidget);
    expect(await tokens.read(), isNull);
  });

  testWidgets('submitted_password_is_cleared_from_the_field', (tester) async {
    final backend = FakeBackend()..signInAs(Role.cashier);
    await pumpApp(tester, backend);

    await logIn(tester, password: 'wrong');

    final field = tester.widget<EditableText>(find.descendant(of: find.byKey(const Key('login-password')), matching: find.byType(EditableText)));
    expect(field.controller.text, isEmpty);
    final phone = tester.widget<EditableText>(find.descendant(of: find.byKey(const Key('login-phone')), matching: find.byType(EditableText)));
    expect(phone.controller.text, '01012345678');
  });

  testWidgets('logout_clears_tokens_and_returns_to_login', (tester) async {
    final backend = FakeBackend()..signInAs(Role.cashier);
    final tokens = await pumpApp(tester, backend);
    await logIn(tester);

    await tester.tap(find.byKey(const Key('logout-button')));
    await tester.pumpAndSettle();

    expect(await tokens.read(), isNull);
    expect(backend.count('POST', '/api/v1/auth/logout'), 1);
    expect(find.byKey(const Key('login-screen')), findsOneWidget);
  });

  testWidgets('stored_tokens_skip_login_on_restart', (tester) async {
    final backend = FakeBackend()..signInAs(Role.manager);
    final store = MemoryTokenStore();
    await store.write(const AuthTokens(accessToken: 'a0', refreshToken: 'r0'));

    await pumpApp(tester, backend, tokens: store);

    expect(find.byKey(const Key('dashboard-screen')), findsOneWidget);
  });
}
