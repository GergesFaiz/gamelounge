import 'package:gl_ui/gl_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/logout_button.dart';

/// The owner's live dashboard (filled in by Task 10).
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        key: const Key('dashboard-screen'),
        appBar: AppBar(title: Text(GlLocalizations.of(context).dashboardTitle), actions: [
          IconButton(
            key: const Key('nav-floor'),
            tooltip: GlLocalizations.of(context).navFloor,
            icon: const Icon(Icons.grid_view_rounded),
            onPressed: () => context.go('/floor'),
          ),
          const LogoutButton(),
        ]),
      );
}
