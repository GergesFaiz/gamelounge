import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../floor/action_error.dart';
import '../floor/floor_controller.dart';
import '../floor/live.dart';
import 'orders_controller.dart';
import 'reject_sheet.dart';

Future<void> showOrdersPanel(BuildContext context, {required String branchId}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => OrdersPanel(branchId: branchId),
    );

/// Every order of the branch that waits for a decision, oldest first.
class OrdersPanel extends ConsumerWidget {
  const OrdersPanel({super.key, required this.branchId});
  final String branchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final orders = ref.watch(ordersControllerProvider(branchId));
    return Padding(
      key: const Key('orders-panel'),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t.ordersTitle, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Flexible(
            child: switch (orders) {
              AsyncValue(:final List<OrderDto> value) when value.isEmpty =>
                Padding(key: const Key('orders-empty'), padding: const EdgeInsets.all(24), child: Center(child: Text(t.ordersEmpty))),
              AsyncValue(:final List<OrderDto> value) => ListView(
                  shrinkWrap: true,
                  children: [for (final o in value) OrderCard(key: Key('order-${o.id}'), branchId: branchId, order: o)],
                ),
              AsyncValue(:final Object error, hasValue: false) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(children: [
                    Text(errorText(error, t)),
                    TextButton(onPressed: () => ref.invalidate(ordersControllerProvider(branchId)), child: Text(t.retry)),
                  ]),
                ),
              _ => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
            },
          ),
        ],
      ),
    );
  }
}

/// One order with its lines and the accept / reject buttons. Also used by the checkout guard.
class OrderCard extends ConsumerStatefulWidget {
  const OrderCard({super.key, required this.branchId, required this.order});
  final String branchId;
  final OrderDto order;

  @override
  ConsumerState<OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends ConsumerState<OrderCard> {
  var _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function(OrdersController ctl) call) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ctl = ref.read(ordersControllerProvider(widget.branchId).notifier);
    final error = await runAction(context, ref, () => call(ctl));
    if (!mounted) return; // decided: the card left the list
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  Future<void> _reject() async {
    final choice = await showRejectSheet(context);
    if (choice == null || !mounted) return;
    await _run((ctl) => ctl.reject(widget.order.id, choice.reason, choice.note));
  }

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final o = widget.order;
    ref.watch(secondTickerProvider); // rebuild every second, so the age keeps counting
    final clock = ref.watch(floorControllerProvider(widget.branchId).select((f) => f.value?.clock));
    final minutes = clock?.nowUtc().difference(o.createdAtUtc).inMinutes;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text(o.deviceName, style: Theme.of(context).textTheme.titleMedium)),
                if (minutes != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: Text(
                      minutes < 1 ? t.orderAgeNow : t.orderAgeMinutes(localizeDigits('$minutes', lang)),
                      key: Key('order-age-${o.id}'),
                      style: const TextStyle(color: GlColors.textMuted),
                    ),
                  ),
                Icon(Icons.qr_code_2_rounded, size: 18, semanticLabel: t.orderFromQr),
              ],
            ),
            const SizedBox(height: 6),
            for (final l in o.lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(child: Text('${localizeDigits('${l.quantity}', lang)} × ${l.name}')),
                    MoneyText(Money(l.unitPrice.piasters * l.quantity)),
                  ],
                ),
              ),
            if (o.note != null && o.note!.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text(o.note!, style: const TextStyle(color: GlColors.textMuted))),
            const Divider(height: 20),
            Row(children: [const Spacer(), MoneyText(o.total, style: const TextStyle(fontWeight: FontWeight.w700))]),
            if (_error != null) ErrorLine(_error!, key: const Key('order-error')),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(key: Key('order-reject-${o.id}'), onPressed: _busy ? null : _reject, child: Text(t.orderReject)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: Key('order-accept-${o.id}'),
                    onPressed: _busy ? null : () => _run((ctl) => ctl.accept(o.id)),
                    child: Text(t.orderAccept),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
