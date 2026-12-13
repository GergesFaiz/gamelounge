import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'gl_localizations_ar.dart';
import 'gl_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of GlLocalizations
/// returned by `GlLocalizations.of(context)`.
///
/// Applications need to include `GlLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen/gl_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: GlLocalizations.localizationsDelegates,
///   supportedLocales: GlLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the GlLocalizations.supportedLocales
/// property.
abstract class GlLocalizations {
  GlLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static GlLocalizations of(BuildContext context) {
    return Localizations.of<GlLocalizations>(context, GlLocalizations)!;
  }

  static const LocalizationsDelegate<GlLocalizations> delegate =
      _GlLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// No description provided for @deviceAvailable.
  ///
  /// In ar, this message translates to:
  /// **'متاح'**
  String get deviceAvailable;

  /// No description provided for @deviceRunning.
  ///
  /// In ar, this message translates to:
  /// **'شغّال'**
  String get deviceRunning;

  /// No description provided for @devicePaused.
  ///
  /// In ar, this message translates to:
  /// **'متوقف مؤقتًا'**
  String get devicePaused;

  /// No description provided for @deviceDisabled.
  ///
  /// In ar, this message translates to:
  /// **'معطّل'**
  String get deviceDisabled;

  /// No description provided for @kindPs3.
  ///
  /// In ar, this message translates to:
  /// **'PS3'**
  String get kindPs3;

  /// No description provided for @kindPs4.
  ///
  /// In ar, this message translates to:
  /// **'PS4'**
  String get kindPs4;

  /// No description provided for @kindPs5.
  ///
  /// In ar, this message translates to:
  /// **'PS5'**
  String get kindPs5;

  /// No description provided for @kindPc.
  ///
  /// In ar, this message translates to:
  /// **'كمبيوتر'**
  String get kindPc;

  /// No description provided for @kindBilliard.
  ///
  /// In ar, this message translates to:
  /// **'بلياردو'**
  String get kindBilliard;

  /// No description provided for @kindRoom.
  ///
  /// In ar, this message translates to:
  /// **'غرفة'**
  String get kindRoom;

  /// No description provided for @amountPadDelete.
  ///
  /// In ar, this message translates to:
  /// **'مسح'**
  String get amountPadDelete;

  /// No description provided for @amountHint.
  ///
  /// In ar, this message translates to:
  /// **'المبلغ'**
  String get amountHint;

  /// No description provided for @appTitle.
  ///
  /// In ar, this message translates to:
  /// **'جيم لاونج'**
  String get appTitle;

  /// No description provided for @loginTitle.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الدخول'**
  String get loginTitle;

  /// No description provided for @loginPhone.
  ///
  /// In ar, this message translates to:
  /// **'رقم الموبايل'**
  String get loginPhone;

  /// No description provided for @loginPassword.
  ///
  /// In ar, this message translates to:
  /// **'كلمة المرور'**
  String get loginPassword;

  /// No description provided for @loginSubmit.
  ///
  /// In ar, this message translates to:
  /// **'دخول'**
  String get loginSubmit;

  /// No description provided for @loginWrongCredentials.
  ///
  /// In ar, this message translates to:
  /// **'رقم الموبايل أو كلمة المرور غير صحيحة'**
  String get loginWrongCredentials;

  /// No description provided for @errorUnreachable.
  ///
  /// In ar, this message translates to:
  /// **'تعذّر الاتصال بالخادم، تأكد من الإنترنت وحاول تاني'**
  String get errorUnreachable;

  /// No description provided for @errorRequired.
  ///
  /// In ar, this message translates to:
  /// **'مطلوب'**
  String get errorRequired;

  /// No description provided for @logout.
  ///
  /// In ar, this message translates to:
  /// **'تسجيل الخروج'**
  String get logout;

  /// No description provided for @floorTitle.
  ///
  /// In ar, this message translates to:
  /// **'الصالة'**
  String get floorTitle;

  /// No description provided for @dashboardTitle.
  ///
  /// In ar, this message translates to:
  /// **'لوحة التحكم'**
  String get dashboardTitle;
}

class _GlLocalizationsDelegate extends LocalizationsDelegate<GlLocalizations> {
  const _GlLocalizationsDelegate();

  @override
  Future<GlLocalizations> load(Locale locale) {
    return SynchronousFuture<GlLocalizations>(lookupGlLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_GlLocalizationsDelegate old) => false;
}

GlLocalizations lookupGlLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return GlLocalizationsAr();
    case 'en':
      return GlLocalizationsEn();
  }

  throw FlutterError(
    'GlLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
