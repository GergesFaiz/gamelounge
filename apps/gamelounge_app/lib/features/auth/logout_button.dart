import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../offline/till_api.dart';

import 'auth_controller.dart';

class LogoutButton extends ConsumerWidget {
  const LogoutButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
        key: const Key('logout-button'),
        tooltip: GlLocalizations.of(context).logout,
        icon: const Icon(Icons.logout),
        onPressed: () async {
          final messenger = ScaffoldMessenger.of(context);
          final blocked = GlLocalizations.of(context).tillLogoutBlocked;
          try {
            await ref.read(authControllerProvider.notifier).logout();
          } on TillBusy {
            messenger.showSnackBar(SnackBar(content: Text(blocked)));
          }
        },
      );
}
