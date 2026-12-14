import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/export_order_page_strings.dart';

void main() {
  const required = [
    'orderPageOrderingFor',
    'orderPageSend',
    'orderPageNoteHint',
    'orderPageStatusPending',
    'orderPageStatusAccepted',
    'orderPageStatusRejected',
    'orderPageStatusCancelled',
    'orderPageCancel',
    'orderPageOrderAgain',
    'orderPageClosedNoSession',
    'orderPageClosedPaused',
    'orderPageInvalidCode',
    'orderPageTooMany',
    'orderPageRejectOutOfStock',
    'orderPageRejectWrongOrder',
    'orderPageRejectDuplicate',
    'orderPageRejectOther',
    'orderPageError',
    'orderPageCurrency',
  ];

  test('order_page_strings_match_arb', () {
    final exported = buildOrderPageStrings('lib/l10n');

    expect(exported.keys, ['ar', 'en']);
    expect(exported['ar']!.keys.toSet(), exported['en']!.keys.toSet());
    expect(exported['ar']!.keys, containsAll(required));
    for (final lang in exported.values) {
      expect(lang.values.every((v) => v.trim().isNotEmpty), isTrue);
    }

    final committed = jsonDecode(File(orderPageStringsPath).readAsStringSync());
    expect(committed, exported);
  });
}
