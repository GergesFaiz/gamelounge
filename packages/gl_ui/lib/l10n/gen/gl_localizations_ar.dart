// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'gl_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class GlLocalizationsAr extends GlLocalizations {
  GlLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get deviceAvailable => 'متاح';

  @override
  String get deviceRunning => 'شغّال';

  @override
  String get devicePaused => 'متوقف مؤقتًا';

  @override
  String get deviceDisabled => 'معطّل';

  @override
  String get kindPs3 => 'PS3';

  @override
  String get kindPs4 => 'PS4';

  @override
  String get kindPs5 => 'PS5';

  @override
  String get kindPc => 'كمبيوتر';

  @override
  String get kindBilliard => 'بلياردو';

  @override
  String get kindRoom => 'غرفة';

  @override
  String get amountPadDelete => 'مسح';

  @override
  String get amountHint => 'المبلغ';

  @override
  String get appTitle => 'جيم لاونج';

  @override
  String get loginTitle => 'تسجيل الدخول';

  @override
  String get loginPhone => 'رقم الموبايل';

  @override
  String get loginPassword => 'كلمة المرور';

  @override
  String get loginSubmit => 'دخول';

  @override
  String get loginWrongCredentials => 'رقم الموبايل أو كلمة المرور غير صحيحة';

  @override
  String get errorUnreachable =>
      'تعذّر الاتصال بالخادم، تأكد من الإنترنت وحاول تاني';

  @override
  String get errorRequired => 'مطلوب';

  @override
  String get logout => 'تسجيل الخروج';

  @override
  String get floorTitle => 'الصالة';

  @override
  String get dashboardTitle => 'لوحة التحكم';

  @override
  String get floorReconnecting =>
      'جاري إعادة الاتصال… البيانات بتتحدّث كل ٥ ثواني';

  @override
  String get floorNoBranch => 'مفيش فروع لسه. اطلب من المالك يضيف فرع.';

  @override
  String get floorEmpty => 'مفيش أجهزة في الفرع ده لسه.';

  @override
  String get retry => 'حاول تاني';

  @override
  String get startSessionTitle => 'بدء جلسة';

  @override
  String get modeSingle => 'سينجل';

  @override
  String get modeMulti => 'مالتي';

  @override
  String get controllersLabel => 'عدد الدراعات';

  @override
  String get startSessionSubmit => 'ابدأ';

  @override
  String get actionPause => 'إيقاف مؤقت';

  @override
  String get actionResume => 'استكمال';

  @override
  String actionChangeModeTo(String mode) {
    return 'تحويل إلى $mode';
  }

  @override
  String get actionMove => 'نقل لجهاز تاني';

  @override
  String get actionAddItems => 'إضافة طلبات';

  @override
  String get moveTitle => 'اختار الجهاز';

  @override
  String get moveNoTargets => 'مفيش أجهزة متاحة دلوقتي';

  @override
  String get itemsTitle => 'الطلبات';

  @override
  String itemAdded(String name) {
    return 'اتضاف $name';
  }

  @override
  String itemRemoved(String name) {
    return 'اتشال $name';
  }

  @override
  String get removeOneItem => 'شيل واحد';

  @override
  String get noProducts => 'مفيش منتجات. المالك يقدر يضيفها.';

  @override
  String get back => 'رجوع';

  @override
  String get errorGeneric => 'حصل خطأ، حاول تاني';

  @override
  String get errorDeviceBusy => 'الجهاز ده عليه جلسة شغالة';

  @override
  String get errorTargetBusy => 'الجهاز اللي اخترته عليه جلسة شغالة';

  @override
  String get errorSessionClosed => 'الجلسة دي اتحاسبت خلاص';

  @override
  String get errorNoOpenShift => 'افتح وردية الأول';

  @override
  String get errorShiftClosed => 'الوردية دي اتقفلت';

  @override
  String get errorShiftAlreadyOpen => 'فيه وردية مفتوحة بالفعل';

  @override
  String get errorPaidLess => 'المدفوع أقل من الإجمالي';

  @override
  String get errorNonCashOver => 'الدفع بغير الكاش أكبر من الإجمالي';

  @override
  String get errorDiscountTooBig => 'الخصم أكبر من الحساب';

  @override
  String get errorPhoneTaken => 'الرقم ده متسجل قبل كده';

  @override
  String get errorPhoneInvalid => 'رقم موبايل مصري غير صحيح';

  @override
  String get errorUnpriced => 'حدد سعر الجهاز للنظام ده الأول';

  @override
  String get errorConflict => 'البيانات اتغيرت، حدّث وحاول تاني';

  @override
  String get errorInvalid => 'في بيانات مش صحيحة، راجعها وحاول تاني';

  @override
  String get errorForbidden => 'مش مسموح لك تعمل ده';

  @override
  String get errorNotFound => 'العنصر ده مش موجود أو اتشال';

  @override
  String get errorTooMany => 'محاولات كتير، استنى دقيقة وحاول تاني';

  @override
  String get checkoutTitle => 'الحساب';

  @override
  String get checkoutTime => 'وقت اللعب';

  @override
  String get checkoutItems => 'الطلبات';

  @override
  String get checkoutDiscount => 'خصم';

  @override
  String get checkoutTotal => 'الإجمالي';

  @override
  String get checkoutPaid => 'المدفوع';

  @override
  String get checkoutChange => 'الباقي للعميل';

  @override
  String get payCash => 'كاش';

  @override
  String get payInstaPay => 'إنستاباي';

  @override
  String get payWallet => 'محفظة';

  @override
  String get checkoutConfirm => 'تأكيد الحساب';

  @override
  String get payPaidLess => 'المدفوع أقل من الإجمالي';

  @override
  String get payNonCashOver => 'الدفع الإلكتروني أكبر من الإجمالي';

  @override
  String get payInvalidAmount => 'رقم غير صحيح';

  @override
  String get payDiscountOver => 'الخصم أكبر من الحساب';

  @override
  String checkoutDone(String change) {
    return 'تم الحساب. الباقي $change';
  }

  @override
  String get openShiftPrompt => 'لازم تفتح وردية قبل الحساب';

  @override
  String get openShiftAction => 'فتح وردية';

  @override
  String get actionCheckout => 'الحساب';

  @override
  String get navFloor => 'الصالة';

  @override
  String get checkoutTotalChanged => 'الحساب اتحدّث، راجع الإجمالي';

  @override
  String get shiftTitle => 'الوردية';

  @override
  String get shiftNone => 'مفيش وردية مفتوحة';

  @override
  String get shiftOpeningCash => 'رصيد البداية';

  @override
  String get shiftExpectedCash => 'المفروض في الدرج';

  @override
  String shiftBarOpen(String amount) {
    return 'الوردية مفتوحة · المفروض في الدرج $amount';
  }

  @override
  String get openingCashLabel => 'الفلوس اللي في الدرج دلوقتي';

  @override
  String get openShiftSubmit => 'افتح الوردية';

  @override
  String get closeShiftAction => 'قفل الوردية';

  @override
  String get countedCashLabel => 'عدّيت كام في الدرج؟';

  @override
  String get closeShiftSubmit => 'اقفل الوردية';

  @override
  String get closeShiftBlocked =>
      'لازم تحاسب كل الأجهزة الشغالة قبل قفل الوردية';

  @override
  String get shiftSummaryTitle => 'ملخص الوردية';

  @override
  String get shiftCounted => 'اللي اتعدّ';

  @override
  String get shiftDifference => 'الفرق (المعدود − المفروض)';

  @override
  String get expenseAction => 'مصروف من الدرج';

  @override
  String get expenseAmount => 'المبلغ';

  @override
  String get expenseNote => 'السبب';

  @override
  String get expenseSubmit => 'سجّل المصروف';

  @override
  String get expenseAmountPositive => 'المبلغ لازم يكون أكبر من صفر';

  @override
  String get expenseNoteRequired => 'اكتب سبب المصروف';

  @override
  String get done => 'تم';

  @override
  String get dashRevenueToday => 'إيراد النهارده';

  @override
  String get dashDrawer => 'المفروض في الدرج';

  @override
  String get dashRunning => 'أجهزة شغّالة';

  @override
  String get dashCashier => 'كاشير الوردية';

  @override
  String get dashNoShift => 'مفيش وردية مفتوحة';

  @override
  String get dashLast7 => 'إيراد آخر ٧ أيام';

  @override
  String get dashLiveFloor => 'الصالة دلوقتي';

  @override
  String get branchLabel => 'الفرع';

  @override
  String get staffTitle => 'الموظفين';

  @override
  String get navStaff => 'الموظفين';

  @override
  String get staffRemaining => 'الباقي من المرتب';

  @override
  String get staffAdd => 'إضافة موظف';

  @override
  String get staffName => 'الاسم';

  @override
  String get roleCashier => 'كاشير';

  @override
  String get roleManager => 'مدير';

  @override
  String get roleOwner => 'المالك';

  @override
  String get staffRole => 'الوظيفة';

  @override
  String get staffSalary => 'المرتب الشهري';

  @override
  String get staffCreate => 'إضافة';

  @override
  String get payrollTitle => 'حساب الشهر';

  @override
  String get payrollSalary => 'المرتب';

  @override
  String get payrollAbsentDays => 'أيام الغياب';

  @override
  String get payrollDeduction => 'خصم الغياب';

  @override
  String get payrollAdvances => 'السلف';

  @override
  String get payrollRemaining => 'الباقي';

  @override
  String get attendanceTitle => 'الحضور — اضغط على اليوم لتسجيل غياب أو حضور';

  @override
  String get advanceAction => 'سلفة';

  @override
  String get advanceAmount => 'المبلغ';

  @override
  String get advanceNote => 'ملاحظة (اختياري)';

  @override
  String get advanceFromDrawer => 'تتدفع من درج الوردية';

  @override
  String get advanceSubmit => 'سجّل السلفة';

  @override
  String get advanceNoShift =>
      'مفيش وردية مفتوحة في الفرع. افتح وردية أو ادفع السلفة من برّه الدرج';

  @override
  String get staffNone => 'مفيش موظفين لسه';

  @override
  String get passwordMin => '٨ حروف على الأقل';

  @override
  String get reportsTitle => 'التقارير';

  @override
  String get navReports => 'التقارير';

  @override
  String get rangeToday => 'النهارده';

  @override
  String get range7 => 'آخر ٧ أيام';

  @override
  String get rangeMonth => 'الشهر ده';

  @override
  String get rangeCustom => 'فترة تانية';

  @override
  String get tabByDay => 'باليوم';

  @override
  String get tabByKind => 'بنوع الجهاز';

  @override
  String get tabByMethod => 'بطريقة الدفع';

  @override
  String get tabShifts => 'الورديات';

  @override
  String get reportsEmpty => 'مفيش مبيعات في الفترة دي';

  @override
  String reportsSessions(String count) {
    return '$count جلسة';
  }

  @override
  String get shiftsEmpty => 'مفيش ورديات مقفولة في الفترة دي';

  @override
  String shiftLabel(String n) {
    return 'وردية $n';
  }

  @override
  String get quickSale => 'بيع سريع';

  @override
  String get quickSalePayNow => 'ادفع دلوقتي';

  @override
  String get quickSaleAddToDevice => 'ضيف على جهاز';

  @override
  String get quickSalePickDevice => 'اختار الجهاز';

  @override
  String get quickSaleDone => 'تم البيع';

  @override
  String get ordersTitle => 'الطلبات';

  @override
  String get ordersEmpty => 'مفيش طلبات جديدة';

  @override
  String ordersPendingSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count طلب معلّق',
      many: '$count طلب معلّق',
      few: '$count طلبات معلّقة',
      two: 'طلبين معلّقين',
      one: 'طلب واحد معلّق',
      zero: 'مفيش طلبات معلّقة',
    );
    return '$_temp0';
  }

  @override
  String get orderAccept => 'قبول';

  @override
  String get orderReject => 'رفض';

  @override
  String get orderRejectReasonOutOfStock => 'خلص من عندنا';

  @override
  String get orderRejectReasonWrongOrder => 'الطلب غلط';

  @override
  String get orderRejectReasonDuplicate => 'الطلب مكرر';

  @override
  String get orderRejectReasonOther => 'سبب تاني';

  @override
  String get orderRejectNoteHint => 'ملاحظة للمالك (لازم لو اخترت سبب تاني)';

  @override
  String get orderFromQr => 'طلب من الـQR';

  @override
  String get orderAgeNow => 'دلوقتي';

  @override
  String orderAgeMinutes(String minutes) {
    return 'من $minutes د';
  }

  @override
  String get orderNewNotificationTitle => 'طلب جديد';

  @override
  String orderNewNotificationBody(String device) {
    return 'طلب جديد من $device';
  }

  @override
  String get checkoutPendingOrders => 'في طلبات لسه معلّقة على الجهاز ده';

  @override
  String get qrCodesTitle => 'أكواد الـQR';

  @override
  String get qrCreate => 'اعمل كود';

  @override
  String get qrRotate => 'غيّر الكود';

  @override
  String get qrRotateConfirm => 'الكود القديم هيبطل يشتغل. تكمل؟';

  @override
  String get qrDisable => 'وقّف الكود';

  @override
  String get qrDisableConfirm =>
      'الكود هيبطل يشتغل لحد ما تعمل واحد جديد. تكمل؟';

  @override
  String get qrPrintSheet => 'اطبع ورقة الأكواد';

  @override
  String get qrPausedSwitch => 'إيقاف استقبال الطلبات مؤقتًا';

  @override
  String get qrNoCode => 'مفيش كود للجهاز ده';

  @override
  String get qrLabelHint => 'امسح الكود واطلب من مكانك';

  @override
  String get voidsTitle => 'المحذوفات';

  @override
  String get voidsRemovedItem => 'صنف اتشال';

  @override
  String get voidsRejectedOrder => 'طلب مرفوض';

  @override
  String voidsToday(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count محذوف النهارده',
      many: '$count محذوف النهارده',
      few: '$count محذوفات النهارده',
      two: 'محذوفين النهارده',
      one: 'محذوف واحد النهارده',
      zero: 'مفيش محذوفات النهارده',
    );
    return '$_temp0';
  }

  @override
  String get revenueCounter => 'مبيعات الكاونتر';

  @override
  String orderPageOrderingFor(String device) {
    return 'بتطلب لـ $device';
  }

  @override
  String orderPageSend(String total) {
    return 'ابعت الطلب · $total';
  }

  @override
  String get orderPageNoteHint => 'ملاحظة (اختياري)';

  @override
  String get orderPageStatusPending => 'مستني الكاشير يقبل الطلب';

  @override
  String get orderPageStatusAccepted => 'الطلب اتقبل وهيوصلك';

  @override
  String get orderPageStatusRejected => 'الطلب اترفض';

  @override
  String get orderPageStatusCancelled => 'الطلب اتلغى';

  @override
  String get orderPageCancel => 'إلغاء الطلب';

  @override
  String get orderPageOrderAgain => 'اطلب تاني';

  @override
  String get orderPageClosedNoSession =>
      'الطلب مش متاح دلوقتي. اطلب من الكاشير يشغّل جهازك.';

  @override
  String get orderPageClosedPaused =>
      'استقبال الطلبات واقف مؤقتًا. اطلب من الكاشير.';

  @override
  String get orderPageTillAway => 'الكاشير مش متصل دلوقتي. اطلب من الكاونتر.';

  @override
  String get orderPageInvalidCode =>
      'الكود ده مش شغال. راجع الملصق أو اسأل الكاشير.';

  @override
  String get orderPageTooMany => 'طلبات كتير دلوقتي. استنى شوية وجرّب تاني.';

  @override
  String get orderPageRejectOutOfStock => 'الصنف خلص';

  @override
  String get orderPageRejectWrongOrder => 'الطلب كان غلط';

  @override
  String get orderPageRejectDuplicate => 'الطلب ده اتبعت قبل كده';

  @override
  String get orderPageRejectOther => 'الكاشير مقدرش ينفّذ الطلب';

  @override
  String get orderPageError => 'حصلت مشكلة. جرّب تاني.';

  @override
  String get orderPageCurrency => 'ج.م';

  @override
  String tillOffline(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'مفيش اتصال · $count عملية مستنية',
      many: 'مفيش اتصال · $count عملية مستنية',
      few: 'مفيش اتصال · $count عمليات مستنية',
      two: 'مفيش اتصال · عمليتين مستنيين',
      one: 'مفيش اتصال · عملية واحدة مستنية',
      zero: 'مفيش اتصال بالسيرفر، كمّل شغلك عادي',
    );
    return '$_temp0';
  }

  @override
  String tillSending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'بنبعت $count عملية…',
      many: 'بنبعت $count عملية…',
      few: 'بنبعت $count عمليات…',
      two: 'بنبعت عمليتين…',
      one: 'بنبعت عملية واحدة…',
    );
    return '$_temp0';
  }

  @override
  String tillFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عملية اترفضت من السيرفر · اضغط للتفاصيل',
      many: '$count عملية اترفضت من السيرفر · اضغط للتفاصيل',
      few: '$count عمليات اترفضت من السيرفر · اضغط للتفاصيل',
      two: 'عمليتين اترفضوا من السيرفر · اضغط للتفاصيل',
      one: 'عملية اترفضت من السيرفر · اضغط للتفاصيل',
    );
    return '$_temp0';
  }

  @override
  String get tillFailedTitle => 'عمليات اترفضت';

  @override
  String get tillFailedClear => 'تمام، شيلهم';

  @override
  String get tillLogoutBlocked =>
      'في عمليات لسه ما وصلتش للسيرفر. وصّل النت واستنى شوية قبل ما تخرج.';

  @override
  String tillAction(String type) {
    String _temp0 = intl.Intl.selectLogic(type, {
      'openShift': 'فتح وردية',
      'expense': 'مصروف',
      'closeShift': 'قفل وردية',
      'start': 'تشغيل جهاز',
      'pause': 'إيقاف مؤقت',
      'resume': 'استئناف',
      'mode': 'تغيير الوضع',
      'move': 'نقل جلسة',
      'item': 'تعديل الطلبات',
      'accept': 'قبول طلب',
      'reject': 'رفض طلب',
      'checkout': 'حساب',
      'sale': 'بيع من الكاونتر',
      'other': 'عملية',
    });
    return '$_temp0';
  }

  @override
  String tillFlag(String flag) {
    String _temp0 = intl.Intl.selectLogic(flag, {
      'priceChanged': 'السعر اتغير',
      'rateChanged': 'سعر الساعة اتغير',
      'clockSuspect': 'ساعة الجهاز مشكوك فيها',
      'futureTime': 'وقت في المستقبل',
      'totalMismatch': 'الإجمالي مختلف عن إجمالي السيرفر',
      'disabledDevice': 'جهاز متوقف',
      'disabledProduct': 'صنف متوقف',
      'cashierDiscount': 'خصم من كاشير',
      'cancelledByPlayer': 'اللاعب كان لغى الطلب',
      'autoRejectedOrders': 'طلبات اترفضت تلقائي',
      'other': 'ملاحظة',
    });
    return '$_temp0';
  }

  @override
  String get flagsTitle => 'عمليات أوفلاين محتاجة مراجعة';

  @override
  String get flagRejected => 'اترفضت';

  @override
  String tillServerError(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'السيرفر فيه مشكلة · $count عملية مستنية',
      many: 'السيرفر فيه مشكلة · $count عملية مستنية',
      few: 'السيرفر فيه مشكلة · $count عمليات مستنية',
      two: 'السيرفر فيه مشكلة · عمليتين مستنيين',
      one: 'السيرفر فيه مشكلة · عملية واحدة مستنية',
      zero: 'السيرفر فيه مشكلة، كمّل شغلك عادي',
    );
    return '$_temp0';
  }

  @override
  String get tillLost =>
      'مقدرناش نقرا بيانات الكاشير المحفوظة، واتحفظت على جنب. بلّغ المالك، واضغط هنا للإخفاء.';
}
