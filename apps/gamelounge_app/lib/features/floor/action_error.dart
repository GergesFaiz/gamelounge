import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';

/// Runs [call]; returns null on success or the message to show. An expired session signs out.
Future<String?> runAction(BuildContext context, WidgetRef ref, Future<void> Function() call) async {
  final t = GlLocalizations.of(context);
  try {
    await call();
    return null;
  } on SessionExpired {
    ref.read(authControllerProvider.notifier).sessionExpired();
    return null;
  } on ApiError catch (e) {
    return errorText(e, t);
  } on ApiUnreachable catch (e) {
    return errorText(e, t);
  }
}

class ErrorLine extends StatelessWidget {
  const ErrorLine(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      );
}
