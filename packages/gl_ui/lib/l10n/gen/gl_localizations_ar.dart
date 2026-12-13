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
  String get noProducts => 'مفيش منتجات. المالك يقدر يضيفها.';

  @override
  String get back => 'رجوع';

  @override
  String get errorGeneric => 'حصل خطأ، حاول تاني';
}
