import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';

/// What to tell the user about [e]: the server's own message when it gave one.
String errorText(Object e, GlLocalizations t) => switch (e) {
      ApiError(:final String message) => message,
      ApiUnreachable() => t.errorUnreachable,
      _ => t.errorGeneric,
    };
