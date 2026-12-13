import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';

import '../../app/providers.dart';

typedef PayrollKey = ({String staffId, int year, int month});

final staffListProvider = FutureProvider.autoDispose<List<Staff>>((ref) => ref.watch(apiProvider).staff());

final payrollProvider = FutureProvider.autoDispose.family<Payroll, PayrollKey>(
    (ref, k) => ref.watch(apiProvider).payroll(k.staffId, year: k.year, month: k.month));

String roleLabel(Role r, GlLocalizations t) => switch (r) {
      Role.owner => t.roleOwner,
      Role.manager => t.roleManager,
      Role.cashier => t.roleCashier,
    };
