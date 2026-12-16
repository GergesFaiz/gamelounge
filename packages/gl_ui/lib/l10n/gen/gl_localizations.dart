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

  /// No description provided for @floorReconnecting.
  ///
  /// In ar, this message translates to:
  /// **'جاري إعادة الاتصال… البيانات بتتحدّث كل ٥ ثواني'**
  String get floorReconnecting;

  /// No description provided for @floorNoBranch.
  ///
  /// In ar, this message translates to:
  /// **'مفيش فروع لسه. اطلب من المالك يضيف فرع.'**
  String get floorNoBranch;

  /// No description provided for @floorEmpty.
  ///
  /// In ar, this message translates to:
  /// **'مفيش أجهزة في الفرع ده لسه.'**
  String get floorEmpty;

  /// No description provided for @retry.
  ///
  /// In ar, this message translates to:
  /// **'حاول تاني'**
  String get retry;

  /// No description provided for @startSessionTitle.
  ///
  /// In ar, this message translates to:
  /// **'بدء جلسة'**
  String get startSessionTitle;

  /// No description provided for @modeSingle.
  ///
  /// In ar, this message translates to:
  /// **'سينجل'**
  String get modeSingle;

  /// No description provided for @modeMulti.
  ///
  /// In ar, this message translates to:
  /// **'مالتي'**
  String get modeMulti;

  /// No description provided for @controllersLabel.
  ///
  /// In ar, this message translates to:
  /// **'عدد الدراعات'**
  String get controllersLabel;

  /// No description provided for @startSessionSubmit.
  ///
  /// In ar, this message translates to:
  /// **'ابدأ'**
  String get startSessionSubmit;

  /// No description provided for @actionPause.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف مؤقت'**
  String get actionPause;

  /// No description provided for @actionResume.
  ///
  /// In ar, this message translates to:
  /// **'استكمال'**
  String get actionResume;

  /// No description provided for @actionChangeModeTo.
  ///
  /// In ar, this message translates to:
  /// **'تحويل إلى {mode}'**
  String actionChangeModeTo(String mode);

  /// No description provided for @actionMove.
  ///
  /// In ar, this message translates to:
  /// **'نقل لجهاز تاني'**
  String get actionMove;

  /// No description provided for @actionAddItems.
  ///
  /// In ar, this message translates to:
  /// **'إضافة طلبات'**
  String get actionAddItems;

  /// No description provided for @moveTitle.
  ///
  /// In ar, this message translates to:
  /// **'اختار الجهاز'**
  String get moveTitle;

  /// No description provided for @moveNoTargets.
  ///
  /// In ar, this message translates to:
  /// **'مفيش أجهزة متاحة دلوقتي'**
  String get moveNoTargets;

  /// No description provided for @itemsTitle.
  ///
  /// In ar, this message translates to:
  /// **'الطلبات'**
  String get itemsTitle;

  /// No description provided for @itemAdded.
  ///
  /// In ar, this message translates to:
  /// **'اتضاف {name}'**
  String itemAdded(String name);

  /// No description provided for @itemRemoved.
  ///
  /// In ar, this message translates to:
  /// **'اتشال {name}'**
  String itemRemoved(String name);

  /// No description provided for @removeOneItem.
  ///
  /// In ar, this message translates to:
  /// **'شيل واحد'**
  String get removeOneItem;

  /// No description provided for @noProducts.
  ///
  /// In ar, this message translates to:
  /// **'مفيش منتجات. المالك يقدر يضيفها.'**
  String get noProducts;

  /// No description provided for @back.
  ///
  /// In ar, this message translates to:
  /// **'رجوع'**
  String get back;

  /// No description provided for @errorGeneric.
  ///
  /// In ar, this message translates to:
  /// **'حصل خطأ، حاول تاني'**
  String get errorGeneric;

  /// No description provided for @errorDeviceBusy.
  ///
  /// In ar, this message translates to:
  /// **'الجهاز ده عليه جلسة شغالة'**
  String get errorDeviceBusy;

  /// No description provided for @errorTargetBusy.
  ///
  /// In ar, this message translates to:
  /// **'الجهاز اللي اخترته عليه جلسة شغالة'**
  String get errorTargetBusy;

  /// No description provided for @errorSessionClosed.
  ///
  /// In ar, this message translates to:
  /// **'الجلسة دي اتحاسبت خلاص'**
  String get errorSessionClosed;

  /// No description provided for @errorNoOpenShift.
  ///
  /// In ar, this message translates to:
  /// **'افتح وردية الأول'**
  String get errorNoOpenShift;

  /// No description provided for @errorShiftClosed.
  ///
  /// In ar, this message translates to:
  /// **'الوردية دي اتقفلت'**
  String get errorShiftClosed;

  /// No description provided for @errorShiftAlreadyOpen.
  ///
  /// In ar, this message translates to:
  /// **'فيه وردية مفتوحة بالفعل'**
  String get errorShiftAlreadyOpen;

  /// No description provided for @errorPaidLess.
  ///
  /// In ar, this message translates to:
  /// **'المدفوع أقل من الإجمالي'**
  String get errorPaidLess;

  /// No description provided for @errorNonCashOver.
  ///
  /// In ar, this message translates to:
  /// **'الدفع بغير الكاش أكبر من الإجمالي'**
  String get errorNonCashOver;

  /// No description provided for @errorDiscountTooBig.
  ///
  /// In ar, this message translates to:
  /// **'الخصم أكبر من الحساب'**
  String get errorDiscountTooBig;

  /// No description provided for @errorPhoneTaken.
  ///
  /// In ar, this message translates to:
  /// **'الرقم ده متسجل قبل كده'**
  String get errorPhoneTaken;

  /// No description provided for @errorPhoneInvalid.
  ///
  /// In ar, this message translates to:
  /// **'رقم موبايل مصري غير صحيح'**
  String get errorPhoneInvalid;

  /// No description provided for @errorUnpriced.
  ///
  /// In ar, this message translates to:
  /// **'حدد سعر الجهاز للنظام ده الأول'**
  String get errorUnpriced;

  /// No description provided for @errorConflict.
  ///
  /// In ar, this message translates to:
  /// **'البيانات اتغيرت، حدّث وحاول تاني'**
  String get errorConflict;

  /// No description provided for @errorInvalid.
  ///
  /// In ar, this message translates to:
  /// **'في بيانات مش صحيحة، راجعها وحاول تاني'**
  String get errorInvalid;

  /// No description provided for @errorForbidden.
  ///
  /// In ar, this message translates to:
  /// **'مش مسموح لك تعمل ده'**
  String get errorForbidden;

  /// No description provided for @errorNotFound.
  ///
  /// In ar, this message translates to:
  /// **'العنصر ده مش موجود أو اتشال'**
  String get errorNotFound;

  /// No description provided for @errorTooMany.
  ///
  /// In ar, this message translates to:
  /// **'محاولات كتير، استنى دقيقة وحاول تاني'**
  String get errorTooMany;

  /// No description provided for @checkoutTitle.
  ///
  /// In ar, this message translates to:
  /// **'الحساب'**
  String get checkoutTitle;

  /// No description provided for @checkoutTime.
  ///
  /// In ar, this message translates to:
  /// **'وقت اللعب'**
  String get checkoutTime;

  /// No description provided for @checkoutItems.
  ///
  /// In ar, this message translates to:
  /// **'الطلبات'**
  String get checkoutItems;

  /// No description provided for @checkoutDiscount.
  ///
  /// In ar, this message translates to:
  /// **'خصم'**
  String get checkoutDiscount;

  /// No description provided for @checkoutTotal.
  ///
  /// In ar, this message translates to:
  /// **'الإجمالي'**
  String get checkoutTotal;

  /// No description provided for @checkoutPaid.
  ///
  /// In ar, this message translates to:
  /// **'المدفوع'**
  String get checkoutPaid;

  /// No description provided for @checkoutChange.
  ///
  /// In ar, this message translates to:
  /// **'الباقي للعميل'**
  String get checkoutChange;

  /// No description provided for @payCash.
  ///
  /// In ar, this message translates to:
  /// **'كاش'**
  String get payCash;

  /// No description provided for @payInstaPay.
  ///
  /// In ar, this message translates to:
  /// **'إنستاباي'**
  String get payInstaPay;

  /// No description provided for @payWallet.
  ///
  /// In ar, this message translates to:
  /// **'محفظة'**
  String get payWallet;

  /// No description provided for @checkoutConfirm.
  ///
  /// In ar, this message translates to:
  /// **'تأكيد الحساب'**
  String get checkoutConfirm;

  /// No description provided for @payPaidLess.
  ///
  /// In ar, this message translates to:
  /// **'المدفوع أقل من الإجمالي'**
  String get payPaidLess;

  /// No description provided for @payNonCashOver.
  ///
  /// In ar, this message translates to:
  /// **'الدفع الإلكتروني أكبر من الإجمالي'**
  String get payNonCashOver;

  /// No description provided for @payInvalidAmount.
  ///
  /// In ar, this message translates to:
  /// **'رقم غير صحيح'**
  String get payInvalidAmount;

  /// No description provided for @payDiscountOver.
  ///
  /// In ar, this message translates to:
  /// **'الخصم أكبر من الحساب'**
  String get payDiscountOver;

  /// No description provided for @checkoutDone.
  ///
  /// In ar, this message translates to:
  /// **'تم الحساب. الباقي {change}'**
  String checkoutDone(String change);

  /// No description provided for @openShiftPrompt.
  ///
  /// In ar, this message translates to:
  /// **'لازم تفتح وردية قبل الحساب'**
  String get openShiftPrompt;

  /// No description provided for @openShiftAction.
  ///
  /// In ar, this message translates to:
  /// **'فتح وردية'**
  String get openShiftAction;

  /// No description provided for @actionCheckout.
  ///
  /// In ar, this message translates to:
  /// **'الحساب'**
  String get actionCheckout;

  /// No description provided for @navFloor.
  ///
  /// In ar, this message translates to:
  /// **'الصالة'**
  String get navFloor;

  /// No description provided for @checkoutTotalChanged.
  ///
  /// In ar, this message translates to:
  /// **'الحساب اتحدّث، راجع الإجمالي'**
  String get checkoutTotalChanged;

  /// No description provided for @shiftTitle.
  ///
  /// In ar, this message translates to:
  /// **'الوردية'**
  String get shiftTitle;

  /// No description provided for @shiftNone.
  ///
  /// In ar, this message translates to:
  /// **'مفيش وردية مفتوحة'**
  String get shiftNone;

  /// No description provided for @shiftOpeningCash.
  ///
  /// In ar, this message translates to:
  /// **'رصيد البداية'**
  String get shiftOpeningCash;

  /// No description provided for @shiftExpectedCash.
  ///
  /// In ar, this message translates to:
  /// **'المفروض في الدرج'**
  String get shiftExpectedCash;

  /// No description provided for @shiftBarOpen.
  ///
  /// In ar, this message translates to:
  /// **'الوردية مفتوحة · المفروض في الدرج {amount}'**
  String shiftBarOpen(String amount);

  /// No description provided for @openingCashLabel.
  ///
  /// In ar, this message translates to:
  /// **'الفلوس اللي في الدرج دلوقتي'**
  String get openingCashLabel;

  /// No description provided for @openShiftSubmit.
  ///
  /// In ar, this message translates to:
  /// **'افتح الوردية'**
  String get openShiftSubmit;

  /// No description provided for @closeShiftAction.
  ///
  /// In ar, this message translates to:
  /// **'قفل الوردية'**
  String get closeShiftAction;

  /// No description provided for @countedCashLabel.
  ///
  /// In ar, this message translates to:
  /// **'عدّيت كام في الدرج؟'**
  String get countedCashLabel;

  /// No description provided for @closeShiftSubmit.
  ///
  /// In ar, this message translates to:
  /// **'اقفل الوردية'**
  String get closeShiftSubmit;

  /// No description provided for @closeShiftBlocked.
  ///
  /// In ar, this message translates to:
  /// **'لازم تحاسب كل الأجهزة الشغالة قبل قفل الوردية'**
  String get closeShiftBlocked;

  /// No description provided for @shiftSummaryTitle.
  ///
  /// In ar, this message translates to:
  /// **'ملخص الوردية'**
  String get shiftSummaryTitle;

  /// No description provided for @shiftCounted.
  ///
  /// In ar, this message translates to:
  /// **'اللي اتعدّ'**
  String get shiftCounted;

  /// No description provided for @shiftDifference.
  ///
  /// In ar, this message translates to:
  /// **'الفرق (المعدود − المفروض)'**
  String get shiftDifference;

  /// No description provided for @expenseAction.
  ///
  /// In ar, this message translates to:
  /// **'مصروف من الدرج'**
  String get expenseAction;

  /// No description provided for @expenseAmount.
  ///
  /// In ar, this message translates to:
  /// **'المبلغ'**
  String get expenseAmount;

  /// No description provided for @expenseNote.
  ///
  /// In ar, this message translates to:
  /// **'السبب'**
  String get expenseNote;

  /// No description provided for @expenseSubmit.
  ///
  /// In ar, this message translates to:
  /// **'سجّل المصروف'**
  String get expenseSubmit;

  /// No description provided for @expenseAmountPositive.
  ///
  /// In ar, this message translates to:
  /// **'المبلغ لازم يكون أكبر من صفر'**
  String get expenseAmountPositive;

  /// No description provided for @expenseNoteRequired.
  ///
  /// In ar, this message translates to:
  /// **'اكتب سبب المصروف'**
  String get expenseNoteRequired;

  /// No description provided for @done.
  ///
  /// In ar, this message translates to:
  /// **'تم'**
  String get done;

  /// No description provided for @dashRevenueToday.
  ///
  /// In ar, this message translates to:
  /// **'إيراد النهارده'**
  String get dashRevenueToday;

  /// No description provided for @dashDrawer.
  ///
  /// In ar, this message translates to:
  /// **'المفروض في الدرج'**
  String get dashDrawer;

  /// No description provided for @dashRunning.
  ///
  /// In ar, this message translates to:
  /// **'أجهزة شغّالة'**
  String get dashRunning;

  /// No description provided for @dashCashier.
  ///
  /// In ar, this message translates to:
  /// **'كاشير الوردية'**
  String get dashCashier;

  /// No description provided for @dashNoShift.
  ///
  /// In ar, this message translates to:
  /// **'مفيش وردية مفتوحة'**
  String get dashNoShift;

  /// No description provided for @dashLast7.
  ///
  /// In ar, this message translates to:
  /// **'إيراد آخر ٧ أيام'**
  String get dashLast7;

  /// No description provided for @dashLiveFloor.
  ///
  /// In ar, this message translates to:
  /// **'الصالة دلوقتي'**
  String get dashLiveFloor;

  /// No description provided for @branchLabel.
  ///
  /// In ar, this message translates to:
  /// **'الفرع'**
  String get branchLabel;

  /// No description provided for @staffTitle.
  ///
  /// In ar, this message translates to:
  /// **'الموظفين'**
  String get staffTitle;

  /// No description provided for @navStaff.
  ///
  /// In ar, this message translates to:
  /// **'الموظفين'**
  String get navStaff;

  /// No description provided for @staffRemaining.
  ///
  /// In ar, this message translates to:
  /// **'الباقي من المرتب'**
  String get staffRemaining;

  /// No description provided for @staffAdd.
  ///
  /// In ar, this message translates to:
  /// **'إضافة موظف'**
  String get staffAdd;

  /// No description provided for @staffName.
  ///
  /// In ar, this message translates to:
  /// **'الاسم'**
  String get staffName;

  /// No description provided for @roleCashier.
  ///
  /// In ar, this message translates to:
  /// **'كاشير'**
  String get roleCashier;

  /// No description provided for @roleManager.
  ///
  /// In ar, this message translates to:
  /// **'مدير'**
  String get roleManager;

  /// No description provided for @roleOwner.
  ///
  /// In ar, this message translates to:
  /// **'المالك'**
  String get roleOwner;

  /// No description provided for @staffRole.
  ///
  /// In ar, this message translates to:
  /// **'الوظيفة'**
  String get staffRole;

  /// No description provided for @staffSalary.
  ///
  /// In ar, this message translates to:
  /// **'المرتب الشهري'**
  String get staffSalary;

  /// No description provided for @staffCreate.
  ///
  /// In ar, this message translates to:
  /// **'إضافة'**
  String get staffCreate;

  /// No description provided for @payrollTitle.
  ///
  /// In ar, this message translates to:
  /// **'حساب الشهر'**
  String get payrollTitle;

  /// No description provided for @payrollSalary.
  ///
  /// In ar, this message translates to:
  /// **'المرتب'**
  String get payrollSalary;

  /// No description provided for @payrollAbsentDays.
  ///
  /// In ar, this message translates to:
  /// **'أيام الغياب'**
  String get payrollAbsentDays;

  /// No description provided for @payrollDeduction.
  ///
  /// In ar, this message translates to:
  /// **'خصم الغياب'**
  String get payrollDeduction;

  /// No description provided for @payrollAdvances.
  ///
  /// In ar, this message translates to:
  /// **'السلف'**
  String get payrollAdvances;

  /// No description provided for @payrollRemaining.
  ///
  /// In ar, this message translates to:
  /// **'الباقي'**
  String get payrollRemaining;

  /// No description provided for @attendanceTitle.
  ///
  /// In ar, this message translates to:
  /// **'الحضور — اضغط على اليوم لتسجيل غياب أو حضور'**
  String get attendanceTitle;

  /// No description provided for @advanceAction.
  ///
  /// In ar, this message translates to:
  /// **'سلفة'**
  String get advanceAction;

  /// No description provided for @advanceAmount.
  ///
  /// In ar, this message translates to:
  /// **'المبلغ'**
  String get advanceAmount;

  /// No description provided for @advanceNote.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة (اختياري)'**
  String get advanceNote;

  /// No description provided for @advanceFromDrawer.
  ///
  /// In ar, this message translates to:
  /// **'تتدفع من درج الوردية'**
  String get advanceFromDrawer;

  /// No description provided for @advanceSubmit.
  ///
  /// In ar, this message translates to:
  /// **'سجّل السلفة'**
  String get advanceSubmit;

  /// No description provided for @advanceNoShift.
  ///
  /// In ar, this message translates to:
  /// **'مفيش وردية مفتوحة في الفرع. افتح وردية أو ادفع السلفة من برّه الدرج'**
  String get advanceNoShift;

  /// No description provided for @staffNone.
  ///
  /// In ar, this message translates to:
  /// **'مفيش موظفين لسه'**
  String get staffNone;

  /// No description provided for @passwordMin.
  ///
  /// In ar, this message translates to:
  /// **'٨ حروف على الأقل'**
  String get passwordMin;

  /// No description provided for @reportsTitle.
  ///
  /// In ar, this message translates to:
  /// **'التقارير'**
  String get reportsTitle;

  /// No description provided for @navReports.
  ///
  /// In ar, this message translates to:
  /// **'التقارير'**
  String get navReports;

  /// No description provided for @rangeToday.
  ///
  /// In ar, this message translates to:
  /// **'النهارده'**
  String get rangeToday;

  /// No description provided for @range7.
  ///
  /// In ar, this message translates to:
  /// **'آخر ٧ أيام'**
  String get range7;

  /// No description provided for @rangeMonth.
  ///
  /// In ar, this message translates to:
  /// **'الشهر ده'**
  String get rangeMonth;

  /// No description provided for @rangeCustom.
  ///
  /// In ar, this message translates to:
  /// **'فترة تانية'**
  String get rangeCustom;

  /// No description provided for @tabByDay.
  ///
  /// In ar, this message translates to:
  /// **'باليوم'**
  String get tabByDay;

  /// No description provided for @tabByKind.
  ///
  /// In ar, this message translates to:
  /// **'بنوع الجهاز'**
  String get tabByKind;

  /// No description provided for @tabByMethod.
  ///
  /// In ar, this message translates to:
  /// **'بطريقة الدفع'**
  String get tabByMethod;

  /// No description provided for @tabShifts.
  ///
  /// In ar, this message translates to:
  /// **'الورديات'**
  String get tabShifts;

  /// No description provided for @reportsEmpty.
  ///
  /// In ar, this message translates to:
  /// **'مفيش مبيعات في الفترة دي'**
  String get reportsEmpty;

  /// No description provided for @reportsSessions.
  ///
  /// In ar, this message translates to:
  /// **'{count} جلسة'**
  String reportsSessions(String count);

  /// No description provided for @shiftsEmpty.
  ///
  /// In ar, this message translates to:
  /// **'مفيش ورديات مقفولة في الفترة دي'**
  String get shiftsEmpty;

  /// No description provided for @shiftLabel.
  ///
  /// In ar, this message translates to:
  /// **'وردية {n}'**
  String shiftLabel(String n);

  /// No description provided for @quickSale.
  ///
  /// In ar, this message translates to:
  /// **'بيع سريع'**
  String get quickSale;

  /// No description provided for @quickSalePayNow.
  ///
  /// In ar, this message translates to:
  /// **'ادفع دلوقتي'**
  String get quickSalePayNow;

  /// No description provided for @quickSaleAddToDevice.
  ///
  /// In ar, this message translates to:
  /// **'ضيف على جهاز'**
  String get quickSaleAddToDevice;

  /// No description provided for @quickSalePickDevice.
  ///
  /// In ar, this message translates to:
  /// **'اختار الجهاز'**
  String get quickSalePickDevice;

  /// No description provided for @quickSaleDone.
  ///
  /// In ar, this message translates to:
  /// **'تم البيع'**
  String get quickSaleDone;

  /// No description provided for @ordersTitle.
  ///
  /// In ar, this message translates to:
  /// **'الطلبات'**
  String get ordersTitle;

  /// No description provided for @ordersEmpty.
  ///
  /// In ar, this message translates to:
  /// **'مفيش طلبات جديدة'**
  String get ordersEmpty;

  /// No description provided for @ordersPendingSemantics.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =0{مفيش طلبات معلّقة} =1{طلب واحد معلّق} =2{طلبين معلّقين} few{{count} طلبات معلّقة} many{{count} طلب معلّق} other{{count} طلب معلّق}}'**
  String ordersPendingSemantics(int count);

  /// No description provided for @orderAccept.
  ///
  /// In ar, this message translates to:
  /// **'قبول'**
  String get orderAccept;

  /// No description provided for @orderReject.
  ///
  /// In ar, this message translates to:
  /// **'رفض'**
  String get orderReject;

  /// No description provided for @orderRejectReasonOutOfStock.
  ///
  /// In ar, this message translates to:
  /// **'خلص من عندنا'**
  String get orderRejectReasonOutOfStock;

  /// No description provided for @orderRejectReasonWrongOrder.
  ///
  /// In ar, this message translates to:
  /// **'الطلب غلط'**
  String get orderRejectReasonWrongOrder;

  /// No description provided for @orderRejectReasonDuplicate.
  ///
  /// In ar, this message translates to:
  /// **'الطلب مكرر'**
  String get orderRejectReasonDuplicate;

  /// No description provided for @orderRejectReasonOther.
  ///
  /// In ar, this message translates to:
  /// **'سبب تاني'**
  String get orderRejectReasonOther;

  /// No description provided for @orderRejectNoteHint.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة للمالك (لازم لو اخترت سبب تاني)'**
  String get orderRejectNoteHint;

  /// No description provided for @orderFromQr.
  ///
  /// In ar, this message translates to:
  /// **'طلب من الـQR'**
  String get orderFromQr;

  /// No description provided for @orderAgeNow.
  ///
  /// In ar, this message translates to:
  /// **'دلوقتي'**
  String get orderAgeNow;

  /// No description provided for @orderAgeMinutes.
  ///
  /// In ar, this message translates to:
  /// **'من {minutes} د'**
  String orderAgeMinutes(String minutes);

  /// No description provided for @orderNewNotificationTitle.
  ///
  /// In ar, this message translates to:
  /// **'طلب جديد'**
  String get orderNewNotificationTitle;

  /// No description provided for @orderNewNotificationBody.
  ///
  /// In ar, this message translates to:
  /// **'طلب جديد من {device}'**
  String orderNewNotificationBody(String device);

  /// No description provided for @checkoutPendingOrders.
  ///
  /// In ar, this message translates to:
  /// **'في طلبات لسه معلّقة على الجهاز ده'**
  String get checkoutPendingOrders;

  /// No description provided for @qrCodesTitle.
  ///
  /// In ar, this message translates to:
  /// **'أكواد الـQR'**
  String get qrCodesTitle;

  /// No description provided for @qrCreate.
  ///
  /// In ar, this message translates to:
  /// **'اعمل كود'**
  String get qrCreate;

  /// No description provided for @qrRotate.
  ///
  /// In ar, this message translates to:
  /// **'غيّر الكود'**
  String get qrRotate;

  /// No description provided for @qrRotateConfirm.
  ///
  /// In ar, this message translates to:
  /// **'الكود القديم هيبطل يشتغل. تكمل؟'**
  String get qrRotateConfirm;

  /// No description provided for @qrDisable.
  ///
  /// In ar, this message translates to:
  /// **'وقّف الكود'**
  String get qrDisable;

  /// No description provided for @qrDisableConfirm.
  ///
  /// In ar, this message translates to:
  /// **'الكود هيبطل يشتغل لحد ما تعمل واحد جديد. تكمل؟'**
  String get qrDisableConfirm;

  /// No description provided for @qrPrintSheet.
  ///
  /// In ar, this message translates to:
  /// **'اطبع ورقة الأكواد'**
  String get qrPrintSheet;

  /// No description provided for @qrPausedSwitch.
  ///
  /// In ar, this message translates to:
  /// **'إيقاف استقبال الطلبات مؤقتًا'**
  String get qrPausedSwitch;

  /// No description provided for @qrNoCode.
  ///
  /// In ar, this message translates to:
  /// **'مفيش كود للجهاز ده'**
  String get qrNoCode;

  /// No description provided for @qrLabelHint.
  ///
  /// In ar, this message translates to:
  /// **'امسح الكود واطلب من مكانك'**
  String get qrLabelHint;

  /// No description provided for @voidsTitle.
  ///
  /// In ar, this message translates to:
  /// **'المحذوفات'**
  String get voidsTitle;

  /// No description provided for @voidsRemovedItem.
  ///
  /// In ar, this message translates to:
  /// **'صنف اتشال'**
  String get voidsRemovedItem;

  /// No description provided for @voidsRejectedOrder.
  ///
  /// In ar, this message translates to:
  /// **'طلب مرفوض'**
  String get voidsRejectedOrder;

  /// No description provided for @voidsToday.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =0{مفيش محذوفات النهارده} =1{محذوف واحد النهارده} =2{محذوفين النهارده} few{{count} محذوفات النهارده} many{{count} محذوف النهارده} other{{count} محذوف النهارده}}'**
  String voidsToday(int count);

  /// No description provided for @revenueCounter.
  ///
  /// In ar, this message translates to:
  /// **'مبيعات الكاونتر'**
  String get revenueCounter;

  /// No description provided for @orderPageOrderingFor.
  ///
  /// In ar, this message translates to:
  /// **'بتطلب لـ {device}'**
  String orderPageOrderingFor(String device);

  /// No description provided for @orderPageSend.
  ///
  /// In ar, this message translates to:
  /// **'ابعت الطلب · {total}'**
  String orderPageSend(String total);

  /// No description provided for @orderPageNoteHint.
  ///
  /// In ar, this message translates to:
  /// **'ملاحظة (اختياري)'**
  String get orderPageNoteHint;

  /// No description provided for @orderPageStatusPending.
  ///
  /// In ar, this message translates to:
  /// **'مستني الكاشير يقبل الطلب'**
  String get orderPageStatusPending;

  /// No description provided for @orderPageStatusAccepted.
  ///
  /// In ar, this message translates to:
  /// **'الطلب اتقبل وهيوصلك'**
  String get orderPageStatusAccepted;

  /// No description provided for @orderPageStatusRejected.
  ///
  /// In ar, this message translates to:
  /// **'الطلب اترفض'**
  String get orderPageStatusRejected;

  /// No description provided for @orderPageStatusCancelled.
  ///
  /// In ar, this message translates to:
  /// **'الطلب اتلغى'**
  String get orderPageStatusCancelled;

  /// No description provided for @orderPageCancel.
  ///
  /// In ar, this message translates to:
  /// **'إلغاء الطلب'**
  String get orderPageCancel;

  /// No description provided for @orderPageOrderAgain.
  ///
  /// In ar, this message translates to:
  /// **'اطلب تاني'**
  String get orderPageOrderAgain;

  /// No description provided for @orderPageClosedNoSession.
  ///
  /// In ar, this message translates to:
  /// **'الطلب مش متاح دلوقتي. اطلب من الكاشير يشغّل جهازك.'**
  String get orderPageClosedNoSession;

  /// No description provided for @orderPageClosedPaused.
  ///
  /// In ar, this message translates to:
  /// **'استقبال الطلبات واقف مؤقتًا. اطلب من الكاشير.'**
  String get orderPageClosedPaused;

  /// No description provided for @orderPageTillAway.
  ///
  /// In ar, this message translates to:
  /// **'الكاشير مش متصل دلوقتي. اطلب من الكاونتر.'**
  String get orderPageTillAway;

  /// No description provided for @orderPageInvalidCode.
  ///
  /// In ar, this message translates to:
  /// **'الكود ده مش شغال. راجع الملصق أو اسأل الكاشير.'**
  String get orderPageInvalidCode;

  /// No description provided for @orderPageTooMany.
  ///
  /// In ar, this message translates to:
  /// **'طلبات كتير دلوقتي. استنى شوية وجرّب تاني.'**
  String get orderPageTooMany;

  /// No description provided for @orderPageRejectOutOfStock.
  ///
  /// In ar, this message translates to:
  /// **'الصنف خلص'**
  String get orderPageRejectOutOfStock;

  /// No description provided for @orderPageRejectWrongOrder.
  ///
  /// In ar, this message translates to:
  /// **'الطلب كان غلط'**
  String get orderPageRejectWrongOrder;

  /// No description provided for @orderPageRejectDuplicate.
  ///
  /// In ar, this message translates to:
  /// **'الطلب ده اتبعت قبل كده'**
  String get orderPageRejectDuplicate;

  /// No description provided for @orderPageRejectOther.
  ///
  /// In ar, this message translates to:
  /// **'الكاشير مقدرش ينفّذ الطلب'**
  String get orderPageRejectOther;

  /// No description provided for @orderPageError.
  ///
  /// In ar, this message translates to:
  /// **'حصلت مشكلة. جرّب تاني.'**
  String get orderPageError;

  /// No description provided for @orderPageCurrency.
  ///
  /// In ar, this message translates to:
  /// **'ج.م'**
  String get orderPageCurrency;

  /// No description provided for @tillOffline.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =0{مفيش اتصال بالسيرفر، كمّل شغلك عادي} =1{مفيش اتصال · عملية واحدة مستنية} =2{مفيش اتصال · عمليتين مستنيين} few{مفيش اتصال · {count} عمليات مستنية} many{مفيش اتصال · {count} عملية مستنية} other{مفيش اتصال · {count} عملية مستنية}}'**
  String tillOffline(int count);

  /// No description provided for @tillSending.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =1{بنبعت عملية واحدة…} =2{بنبعت عمليتين…} few{بنبعت {count} عمليات…} many{بنبعت {count} عملية…} other{بنبعت {count} عملية…}}'**
  String tillSending(int count);

  /// No description provided for @tillFailed.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =1{عملية اترفضت من السيرفر · اضغط للتفاصيل} =2{عمليتين اترفضوا من السيرفر · اضغط للتفاصيل} few{{count} عمليات اترفضت من السيرفر · اضغط للتفاصيل} many{{count} عملية اترفضت من السيرفر · اضغط للتفاصيل} other{{count} عملية اترفضت من السيرفر · اضغط للتفاصيل}}'**
  String tillFailed(int count);

  /// No description provided for @tillFailedTitle.
  ///
  /// In ar, this message translates to:
  /// **'عمليات اترفضت'**
  String get tillFailedTitle;

  /// No description provided for @tillFailedClear.
  ///
  /// In ar, this message translates to:
  /// **'تمام، شيلهم'**
  String get tillFailedClear;

  /// No description provided for @tillLogoutBlocked.
  ///
  /// In ar, this message translates to:
  /// **'في عمليات لسه ما وصلتش للسيرفر. وصّل النت واستنى شوية قبل ما تخرج.'**
  String get tillLogoutBlocked;

  /// No description provided for @tillAction.
  ///
  /// In ar, this message translates to:
  /// **'{type, select, openShift{فتح وردية} expense{مصروف} closeShift{قفل وردية} start{تشغيل جهاز} pause{إيقاف مؤقت} resume{استئناف} mode{تغيير الوضع} move{نقل جلسة} item{تعديل الطلبات} accept{قبول طلب} reject{رفض طلب} checkout{حساب} sale{بيع من الكاونتر} other{عملية}}'**
  String tillAction(String type);

  /// No description provided for @tillFlag.
  ///
  /// In ar, this message translates to:
  /// **'{flag, select, priceChanged{السعر اتغير} rateChanged{سعر الساعة اتغير} clockSuspect{ساعة الجهاز مشكوك فيها} futureTime{وقت في المستقبل} totalMismatch{الإجمالي مختلف عن إجمالي السيرفر} disabledDevice{جهاز متوقف} disabledProduct{صنف متوقف} cashierDiscount{خصم من كاشير} cancelledByPlayer{اللاعب كان لغى الطلب} autoRejectedOrders{طلبات اترفضت تلقائي} other{ملاحظة}}'**
  String tillFlag(String flag);

  /// No description provided for @flagsTitle.
  ///
  /// In ar, this message translates to:
  /// **'عمليات أوفلاين محتاجة مراجعة'**
  String get flagsTitle;

  /// No description provided for @flagRejected.
  ///
  /// In ar, this message translates to:
  /// **'اترفضت'**
  String get flagRejected;

  /// No description provided for @tillServerError.
  ///
  /// In ar, this message translates to:
  /// **'{count, plural, =0{السيرفر فيه مشكلة، كمّل شغلك عادي} =1{السيرفر فيه مشكلة · عملية واحدة مستنية} =2{السيرفر فيه مشكلة · عمليتين مستنيين} few{السيرفر فيه مشكلة · {count} عمليات مستنية} many{السيرفر فيه مشكلة · {count} عملية مستنية} other{السيرفر فيه مشكلة · {count} عملية مستنية}}'**
  String tillServerError(int count);

  /// No description provided for @tillLost.
  ///
  /// In ar, this message translates to:
  /// **'مقدرناش نقرا بيانات الكاشير المحفوظة، واتحفظت على جنب. بلّغ المالك، واضغط هنا للإخفاء.'**
  String get tillLost;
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
