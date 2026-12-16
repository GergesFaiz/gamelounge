import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/offline/local_store_io.dart';
import 'package:gamelounge_app/offline/till_projection.dart';
import 'package:gl_core/gl_core.dart';

import 'support/fake_till.dart';

void main() {
  test('change_comes_out_of_cash_only', () {
    final paid = netPayments({
      'total': 70,
      'payments': [
        {'method': 'InstaPay', 'amount': 50},
        {'method': 'Cash', 'amount': 50},
      ],
    });

    expect(paid, {'InstaPay': const Money(5000), 'Cash': const Money(2000)});
  });

  test('removing_takes_the_line_at_todays_price_first', () {
    final snapshot = tillSnapshot(devices: [busyDevice('d1', 's1')])
      ..['sessions'] = [
        {
          'sessionId': 's1',
          'items': [
            {'productId': 'tea', 'name': 'Tea', 'unitPrice': 4, 'quantity': 1, 'fromOrder': false},
            {'productId': 'tea', 'name': 'Tea', 'unitPrice': 5, 'quantity': 2, 'fromOrder': false},
          ],
        },
      ];

    final after = applyCommand(snapshot, {
      'type': 'item',
      'atUtc': noon.toIso8601String(),
      'sessionId': 's1',
      'productId': 'tea',
      'quantity': -2,
    });

    expect(itemsOf(after, 's1').map((i) => (i['unitPrice'], i['quantity'])), [(4, 1)]);
    expect(itemsOf(snapshot, 's1'), hasLength(2), reason: 'the snapshot itself is untouched');
  });

  test('the_file_store_keeps_the_last_state_and_sets_a_broken_one_aside', () async {
    final dir = await Directory.systemTemp.createTemp('till');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/till.json');
    final store = FileLocalStore(() async => file);

    expect(await store.read(), isNull);
    await store.write({'n': 1});
    await store.write({'n': 2});
    expect(await FileLocalStore(() async => file).read(), {'n': 2});

    await file.writeAsString('{"n":');
    expect(await store.read(), {'lost': true});
    expect(dir.listSync().map((f) => f.path), contains(contains('till.json.bad')));
  });
}
