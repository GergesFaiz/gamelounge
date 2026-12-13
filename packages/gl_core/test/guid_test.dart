import 'dart:math';

import 'package:gl_core/gl_core.dart';
import 'package:test/test.dart';

void main() {
  test('new_guid_is_rfc4122_v4_and_unique', () {
    final re = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    final ids = {for (var i = 0; i < 1000; i++) newGuid()};

    expect(ids, hasLength(1000));
    expect(ids.every(re.hasMatch), isTrue);
  });

  test('new_guid_uses_the_given_random', () {
    expect(newGuid(Random(1)), newGuid(Random(1)));
  });
}
