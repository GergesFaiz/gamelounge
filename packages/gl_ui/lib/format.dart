import 'package:gl_core/gl_core.dart';

/// `HH:MM:SS` (hours keep counting past 24), in the locale's digits.
String formatElapsed(Duration d, String languageCode) {
  final total = d.isNegative ? 0 : d.inSeconds;
  String two(int n) => n.toString().padLeft(2, '0');
  return localizeDigits('${two(total ~/ 3600)}:${two(total % 3600 ~/ 60)}:${two(total % 60)}', languageCode);
}
