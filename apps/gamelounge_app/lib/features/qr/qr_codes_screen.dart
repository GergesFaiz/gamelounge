import 'dart:typed_data';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';
import 'qr_sheet_pdf.dart';

/// Hands a finished PDF to the platform's print or share dialog.
typedef QrSheetPrinter = Future<void> Function(Uint8List pdf);

final qrSheetPrinterProvider = Provider<QrSheetPrinter>((ref) => (pdf) => Printing.layoutPdf(onLayout: (_) => pdf, name: 'qr-codes.pdf'));

typedef QrData = ({List<Device> devices, Map<String, OrderCodeDto> codes, bool paused});

final qrDataProvider = FutureProvider.autoDispose.family<QrData, String>((ref, branchId) async {
  final api = ref.watch(apiProvider);
  final results = await Future.wait([api.devices(branchId), api.orderCodes(branchId), api.branches()]);
  final branches = results[2] as List<Branch>;
  return (
    devices: (results[0] as List<Device>).where((d) => d.isActive).toList(),
    codes: {for (final c in results[1] as List<OrderCodeDto>) c.deviceId: c},
    paused: branches.where((b) => b.id == branchId).any((b) => b.qrOrderingPaused),
  );
});

/// Owner and manager: print, replace and turn off the order QR code of each device, and pause ordering.
class QrCodesScreen extends ConsumerStatefulWidget {
  const QrCodesScreen({super.key});

  @override
  ConsumerState<QrCodesScreen> createState() => _QrCodesScreenState();
}

class _QrCodesScreenState extends ConsumerState<QrCodesScreen> {
  var _busy = false;

  /// Runs [action], then reloads; failures show as a snack bar.
  Future<void> _run(String branchId, Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final t = GlLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      ref.invalidate(qrDataProvider(branchId));
      await ref.read(qrDataProvider(branchId).future);
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e, t))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rotate(String branchId, String deviceId) async {
    final t = GlLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(t.qrRotateConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.back)),
          FilledButton(key: const Key('qr-rotate-confirm'), onPressed: () => Navigator.pop(ctx, true), child: Text(t.qrRotate)),
        ],
      ),
    );
    if (ok == true && mounted) await _run(branchId, () => ref.read(apiProvider).createOrderCode(deviceId));
  }

  Future<void> _disable(String branchId, String deviceId) async {
    final t = GlLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(t.qrDisableConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.back)),
          FilledButton(key: const Key('qr-disable-confirm'), onPressed: () => Navigator.pop(ctx, true), child: Text(t.qrDisable)),
        ],
      ),
    );
    if (ok == true && mounted) await _run(branchId, () => ref.read(apiProvider).deleteOrderCode(deviceId));
  }

  Future<void> _print(QrData data, String shopName) async {
    final t = GlLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final printer = ref.read(qrSheetPrinterProvider);
    try {
      final codes = [for (final d in data.devices) ?data.codes[d.id]];
      await printer(await buildQrSheetPdf(codes, shopName: shopName, t: t));
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e, t))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final auth = ref.watch(authControllerProvider).value;
    final branchId = auth?.branchId;
    final shopName = auth?.branches.where((b) => b.id == branchId).map((b) => b.name).firstOrNull ?? t.appTitle;
    return Scaffold(
      key: const Key('qr-screen'),
      appBar: AppBar(title: Text(t.qrCodesTitle)),
      body: branchId == null
          ? Center(child: Text(t.floorNoBranch))
          : switch (ref.watch(qrDataProvider(branchId))) {
              AsyncValue(:final QrData value) => ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    SwitchListTile(
                      key: const Key('qr-paused-switch'),
                      title: Text(t.qrPausedSwitch),
                      value: value.paused,
                      onChanged: _busy ? null : (v) => _run(branchId, () => ref.read(apiProvider).setQrOrderingPaused(branchId, v)),
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilledButton.icon(
                        key: const Key('qr-print'),
                        icon: const Icon(Icons.print_outlined),
                        label: Text(t.qrPrintSheet),
                        onPressed: value.codes.isEmpty ? null : () => _print(value, shopName),
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final d in value.devices)
                      _DeviceCodeCard(
                        device: d,
                        code: value.codes[d.id],
                        busy: _busy,
                        onCreate: () => _run(branchId, () => ref.read(apiProvider).createOrderCode(d.id)),
                        onRotate: () => _rotate(branchId, d.id),
                        onDisable: () => _disable(branchId, d.id),
                      ),
                  ],
                ),
              AsyncValue(:final Object error) => Center(
                  child: TextButton(
                      onPressed: () => ref.invalidate(qrDataProvider(branchId)), child: Text('${errorText(error, t)} · ${t.retry}'))),
              _ => const Center(child: CircularProgressIndicator()),
            },
    );
  }
}

class _DeviceCodeCard extends StatelessWidget {
  const _DeviceCodeCard({
    required this.device,
    required this.code,
    required this.busy,
    required this.onCreate,
    required this.onRotate,
    required this.onDisable,
  });
  final Device device;
  final OrderCodeDto? code;
  final bool busy;
  final VoidCallback onCreate;
  final VoidCallback onRotate;
  final VoidCallback onDisable;

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final c = code;
    return Card(
      key: Key('qr-device-${device.id}'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            if (c != null)
              Container(
                color: Colors.white,
                padding: const EdgeInsets.all(6),
                child: BarcodeWidget(key: Key('qr-image-${device.id}'), barcode: Barcode.qrCode(), data: c.url, width: 110, height: 110),
              ),
            if (c != null) const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(device.name, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (c == null) ...[
                    Text(t.qrNoCode, style: const TextStyle(color: GlColors.textMuted)),
                    const SizedBox(height: 8),
                    FilledButton(key: Key('qr-create-${device.id}'), onPressed: busy ? null : onCreate, child: Text(t.qrCreate)),
                  ] else
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      OutlinedButton(key: Key('qr-rotate-${device.id}'), onPressed: busy ? null : onRotate, child: Text(t.qrRotate)),
                      TextButton(key: Key('qr-disable-${device.id}'), onPressed: busy ? null : onDisable, child: Text(t.qrDisable)),
                    ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
