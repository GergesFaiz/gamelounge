import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/app/error_text.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final ar = lookupGlLocalizations(const Locale('ar'));
  final en = lookupGlLocalizations(const Locale('en'));
  final latin = RegExp('[A-Za-z]');

  test('known_server_conflict_reads_in_arabic', () {
    expect(errorText(const ApiError(409, title: 'Conflict', detail: 'Device already has an active session.'), ar), 'الجهاز ده عليه جلسة شغالة');
  });

  test('known_validation_message_reads_in_arabic', () {
    const e = ApiError(422, errors: {'payments': ['Paid amount is less than the total.']});
    expect(errorText(e, ar), 'المدفوع أقل من الإجمالي');
  });

  test('unknown_server_text_never_shows_english_in_arabic', () {
    for (final status in [400, 403, 404, 409, 422, 429, 500]) {
      final text = errorText(ApiError(status, title: 'Problem', detail: 'Something new happened.'), ar);
      expect(text, isNot(contains(latin)), reason: 'status $status → $text');
    }
  });

  test('english_ui_keeps_the_server_message', () {
    expect(errorText(const ApiError(409, detail: 'Something new happened.'), en), 'Something new happened.');
    expect(errorText(const ApiError(409, detail: 'Device already has an active session.'), en), 'This device already has a running session');
  });
}
