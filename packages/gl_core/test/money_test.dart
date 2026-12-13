import 'package:gl_core/gl_core.dart';
import 'package:test/test.dart';

void main() {
  test('format_ar', () => expect(const Money(3550).format('ar'), '٣٥٫٥٠ ج.م'));
  test('format_en', () => expect(const Money(3550).format('en'), '35.50 EGP'));
  test('format_groups_thousands', () {
    expect(const Money(125000050).format('en'), '1,250,000.50 EGP');
    expect(const Money(125000).format('ar'), '١٬٢٥٠٫٠٠ ج.م');
  });
  test('format_negative', () => expect(const Money(-1000).format('en'), '-10.00 EGP'));
  test('json_round_trip', () {
    expect(Money.fromJson(35.55), const Money(3555));
    expect(Money.fromJson(20), const Money(2000));
    expect(const Money(3555).toJson(), 35.55);
  });
  test('arithmetic', () {
    expect(const Money(100) + const Money(250), const Money(350));
    expect(const Money(500) - const Money(200), const Money(300));
    expect(const Money(100) < const Money(200), isTrue);
    expect(Money.zero.isZero, isTrue);
  });
  test('enums_parse_server_names', () {
    expect(DeviceKind.fromJson('Ps5'), DeviceKind.ps5);
    expect(DeviceMode.fromJson('Multi'), DeviceMode.multi);
    expect(DeviceMode.fromJson('single'), DeviceMode.single);
  });
}
