import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import 'orders_controller.dart';

/// Keeps the branch's orders loaded while someone is signed in, so a new order chimes on every screen
/// (the dashboard included), not only while the floor is open.
class OrderAlertsHost extends ConsumerWidget {
  const OrderAlertsHost({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branchId = ref.watch(authControllerProvider.select((a) => a.value?.branchId));
    if (branchId != null) ref.watch(ordersControllerProvider(branchId));
    return child;
  }
}
