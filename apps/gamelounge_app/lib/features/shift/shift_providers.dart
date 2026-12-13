import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';

import '../../app/providers.dart';

/// The branch's open shift, or null. Invalidate after anything that moves the drawer.
final currentShiftProvider =
    FutureProvider.autoDispose.family<ShiftDto?, String>((ref, branchId) => ref.watch(apiProvider).currentShift(branchId));
