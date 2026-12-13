// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'gl_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class GlLocalizationsEn extends GlLocalizations {
  GlLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get deviceAvailable => 'Available';

  @override
  String get deviceRunning => 'Running';

  @override
  String get devicePaused => 'Paused';

  @override
  String get deviceDisabled => 'Disabled';

  @override
  String get kindPs3 => 'PS3';

  @override
  String get kindPs4 => 'PS4';

  @override
  String get kindPs5 => 'PS5';

  @override
  String get kindPc => 'PC';

  @override
  String get kindBilliard => 'Billiard';

  @override
  String get kindRoom => 'Room';

  @override
  String get amountPadDelete => 'Delete';

  @override
  String get amountHint => 'Amount';

  @override
  String get appTitle => 'GameLounge';

  @override
  String get loginTitle => 'Sign in';

  @override
  String get loginPhone => 'Mobile number';

  @override
  String get loginPassword => 'Password';

  @override
  String get loginSubmit => 'Sign in';

  @override
  String get loginWrongCredentials => 'Wrong mobile number or password';

  @override
  String get errorUnreachable =>
      'Can\'t reach the server. Check the connection and try again';

  @override
  String get errorRequired => 'Required';

  @override
  String get logout => 'Sign out';

  @override
  String get floorTitle => 'Floor';

  @override
  String get dashboardTitle => 'Dashboard';
}
