import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/app/app.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('app_boots_to_login_when_unauthenticated', (tester) async {
    await tester.pumpWidget(const GameLoungeApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login-screen')), findsOneWidget);
  });
}
