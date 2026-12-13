import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/logout_button.dart';

/// The cashier's live floor (filled in by Task 7).
class FloorScreen extends StatelessWidget {
  const FloorScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        key: const Key('floor-screen'),
        appBar: AppBar(title: Text(GlLocalizations.of(context).floorTitle), actions: const [LogoutButton()]),
      );
}
