import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';
import 'action_error.dart';
import 'floor_controller.dart';
import 'live.dart';

Future<void> showSessionActionsSheet(BuildContext context, {required String branchId, required String deviceId}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SessionActionsSheet(branchId: branchId, deviceId: deviceId),
    );

final activeProductsProvider = FutureProvider.autoDispose<List<Product>>(
    (ref) async => (await ref.watch(apiProvider).products()).where((p) => p.isActive).toList());

enum _View { actions, move, items }

/// Actions on a running or paused session. Reads the device live from the floor, so it never acts on stale state.
class SessionActionsSheet extends ConsumerStatefulWidget {
  const SessionActionsSheet({super.key, required this.branchId, required this.deviceId});
  final String branchId;
  final String deviceId;

  @override
  ConsumerState<SessionActionsSheet> createState() => _SessionActionsSheetState();
}

class _SessionActionsSheetState extends ConsumerState<SessionActionsSheet> {
  var _view = _View.actions;
  var _busy = false;
  String? _error;
  String? _notice;
  // Units of each product on the session, read when the sheet opens and after every add or remove.
  Map<String, int> _itemCounts = const {};
  // Products with units that came from an accepted QR order.
  Set<String> _qrItems = const {};

  @override
  void initState() {
    super.initState();
    unawaited(_loadItems());
  }

  void _setItems(List<SessionItem> items) {
    final counts = <String, int>{};
    for (final i in items) {
      counts[i.productId] = (counts[i.productId] ?? 0) + i.quantity;
    }
    _itemCounts = counts;
    _qrItems = {for (final i in items) if (i.fromOrder) i.productId};
  }

  Future<void> _loadItems() async {
    final sessionId = ref.read(floorControllerProvider(widget.branchId)).value?.devices
        .where((d) => d.deviceId == widget.deviceId)
        .firstOrNull
        ?.session
        ?.sessionId;
    if (sessionId == null) return;
    try {
      final items = await ref.read(apiProvider).sessionItems(sessionId);
      if (mounted) setState(() => _setItems(items));
    } on Exception {
      // The marks are an extra; adding or removing an item shows the counts anyway.
    }
  }

  /// Runs [call], reloads the floor, and closes the sheet unless [stay].
  Future<void> _act(Future<void> Function(GlApi api) call, {bool stay = false, String? notice}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    final api = ref.read(apiProvider);
    final error = await runAction(context, ref, () async {
      await call(api);
      await ref.read(floorControllerProvider(widget.branchId).notifier).reload();
    });
    if (!mounted) return;
    if (error == null && !stay) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
      _notice = error == null ? notice : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final floor = ref.watch(floorControllerProvider(widget.branchId)).value;
    final device = floor?.devices.where((d) => d.deviceId == widget.deviceId).firstOrNull;
    final session = device?.session;
    if (floor == null || device == null || session == null) {
      // Checked out or moved elsewhere meanwhile.
      return const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()));
    }

    final body = switch (_view) {
      _View.actions => _actions(t, session),
      _View.move => _move(t, session, floor.devices),
      _View.items => _items(t, session),
    };
    return Padding(
      key: const Key('session-actions-sheet'),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: _view == _View.actions
                ? Icon(DeviceCard.iconFor(device.kind))
                : IconButton(
                    tooltip: t.back,
                    icon: const BackButtonIcon(),
                    onPressed: () => setState(() => _view = _View.actions),
                  ),
            title: Text(device.name, style: Theme.of(context).textTheme.titleLarge),
            subtitle: _LiveTimer(branchId: widget.branchId, session: session),
          ),
          const Divider(),
          Flexible(child: body),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) ErrorLine(_error!, key: const Key('session-action-error')),
          if (_notice != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_notice!, key: const Key('session-action-notice'), style: const TextStyle(color: GlColors.teal)),
            ),
        ],
      ),
    );
  }

  Widget _actions(GlLocalizations t, ActiveSession s) {
    final other = s.mode == DeviceMode.single ? DeviceMode.multi : DeviceMode.single;
    final paused = s.status == SessionStatus.paused;
    return ListView(
      shrinkWrap: true,
      children: [
        if (paused)
          ListTile(
            key: const Key('action-resume'),
            leading: const Icon(Icons.play_arrow_rounded),
            title: Text(t.actionResume),
            enabled: !_busy,
            onTap: () => _act((api) => api.resume(s.sessionId)),
          )
        else
          ListTile(
            key: const Key('action-pause'),
            leading: const Icon(Icons.pause_rounded),
            title: Text(t.actionPause),
            enabled: !_busy,
            onTap: () => _act((api) => api.pause(s.sessionId)),
          ),
        ListTile(
          key: const Key('action-mode'),
          leading: const Icon(Icons.swap_horiz_rounded),
          title: Text(t.actionChangeModeTo(modeLabel(other, t))),
          enabled: !_busy && !paused,
          onTap: () => _act((api) => api.changeMode(s.sessionId, other)),
        ),
        ListTile(
          key: const Key('action-move'),
          leading: const Icon(Icons.open_with_rounded),
          title: Text(t.actionMove),
          enabled: !_busy,
          onTap: () => setState(() => _view = _View.move),
        ),
        ListTile(
          key: const Key('action-checkout'),
          leading: const Icon(Icons.point_of_sale_rounded, color: GlColors.teal),
          title: Text(t.actionCheckout),
          enabled: !_busy,
          onTap: () {
            final router = GoRouter.of(context);
            Navigator.of(context).pop();
            router.push('/checkout/${s.sessionId}');
          },
        ),
        ListTile(
          key: const Key('action-items'),
          leading: const Icon(Icons.local_cafe_outlined),
          title: Text(t.actionAddItems),
          enabled: !_busy,
          onTap: () => setState(() => _view = _View.items),
        ),
      ],
    );
  }

  Widget _move(GlLocalizations t, ActiveSession s, List<DeviceStateDto> devices) {
    final targets = devices.where((d) => d.status == DeviceStatus.available && d.deviceId != widget.deviceId).toList();
    if (targets.isEmpty) return Padding(padding: const EdgeInsets.all(16), child: Text(t.moveNoTargets));
    return ListView(
      shrinkWrap: true,
      children: [
        ListTile(title: Text(t.moveTitle, style: const TextStyle(color: GlColors.textMuted))),
        for (final d in targets)
          ListTile(
            key: Key('move-target-${d.deviceId}'),
            leading: Icon(DeviceCard.iconFor(d.kind)),
            title: Text(d.name),
            subtitle: Text(DeviceCard.kindLabel(d.kind, t)),
            enabled: !_busy,
            onTap: () => _act((api) => api.move(s.sessionId, d.deviceId)),
          ),
      ],
    );
  }

  /// Adds ([delta] > 0) or removes units; the server never goes below zero, so removing an item
  /// that is not on the session changes nothing.
  Future<void> _changeItem(ActiveSession s, Product p, int delta, String notice) => _act((api) async {
        _setItems(await api.addItem(s.sessionId, productId: p.id, quantity: delta));
      }, stay: true, notice: notice);

  Widget _items(GlLocalizations t, ActiveSession s) => switch (ref.watch(activeProductsProvider)) {
        AsyncValue(:final List<Product> value) when value.isEmpty => Padding(padding: const EdgeInsets.all(16), child: Text(t.noProducts)),
        AsyncValue(:final List<Product> value) => ListView(
            shrinkWrap: true,
            children: [
              for (final p in value)
                ListTile(
                  key: Key('product-${p.id}'),
                  title: Text(p.name),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if ((_itemCounts[p.id] ?? 0) > 0)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: Text('×${localizeDigits('${_itemCounts[p.id]}', Localizations.localeOf(context).languageCode)}',
                              style: const TextStyle(color: GlColors.teal, fontWeight: FontWeight.w600)),
                        ),
                      if (_qrItems.contains(p.id))
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: Icon(Icons.qr_code_2_rounded, key: Key('qr-mark-${p.id}'), size: 18, color: GlColors.teal, semanticLabel: t.orderFromQr),
                        ),
                      MoneyText(p.price),
                      IconButton(
                        key: Key('product-remove-${p.id}'),
                        tooltip: t.removeOneItem,
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                        onPressed: _busy ? null : () => _changeItem(s, p, -1, t.itemRemoved(p.name)),
                      ),
                    ],
                  ),
                  enabled: !_busy,
                  onTap: () => _changeItem(s, p, 1, t.itemAdded(p.name)),
                ),
            ],
          ),
        AsyncValue(:final Object error, hasValue: false) => ErrorLine(errorText(error, t)),
        _ => const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
      };
}

class _LiveTimer extends ConsumerWidget {
  const _LiveTimer({required this.branchId, required this.session});
  final String branchId;
  final ActiveSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(secondTickerProvider);
    final clock = ref.watch(floorControllerProvider(branchId).select((f) => f.value?.clock));
    if (clock == null) return const SizedBox.shrink();
    final now = clock.nowUtc();
    final lang = Localizations.localeOf(context).languageCode;
    return Row(
      children: [
        Text(formatElapsed(session.elapsed(now), lang), textDirection: TextDirection.ltr),
        const Spacer(),
        MoneyText(accruedOf(session, now)),
      ],
    );
  }
}
