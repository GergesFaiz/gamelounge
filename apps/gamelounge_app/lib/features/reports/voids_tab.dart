import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';
import '../orders/reject_sheet.dart';
import 'range_picker.dart';

final voidsReportProvider = FutureProvider.autoDispose.family<VoidsReport, DayRange>(
    (ref, r) => ref.watch(apiProvider).voids(from: r.from, to: r.to));

final flagsReportProvider = FutureProvider.autoDispose.family<List<FlagRow>, DayRange>(
    (ref, r) => ref.watch(apiProvider).flags(from: r.from, to: r.to));

/// Till actions the server flagged, then removed items and rejected orders, newest first as the server returns them.
class VoidsTab extends ConsumerWidget {
  const VoidsTab({super.key, required this.range});
  final DayRange range;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final flags = ref.watch(flagsReportProvider(range)).value ?? const <FlagRow>[];
    return switch (ref.watch(voidsReportProvider(range))) {
      AsyncValue(:final VoidsReport value) when value.rows.isEmpty && flags.isEmpty =>
        Center(child: Text(t.reportsEmpty, key: const Key('voids-empty'), style: const TextStyle(color: GlColors.textMuted))),
      AsyncValue(:final VoidsReport value) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (flags.isNotEmpty) ...[
              Text(t.flagsTitle, style: Theme.of(context).textTheme.titleSmall),
              for (var i = 0; i < flags.length; i++) _FlagCard(key: Key('flag-row-$i'), row: flags[i]),
              const SizedBox(height: 16),
            ],
            for (var i = 0; i < value.rows.length; i++) _VoidCard(key: Key('void-row-$i'), row: value.rows[i]),
          ],
        ),
      AsyncValue(:final Object error) => Center(
          child: TextButton(onPressed: () => ref.invalidate(voidsReportProvider(range)), child: Text('${errorText(error, t)} · ${t.retry}'))),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}

class _VoidCard extends StatelessWidget {
  const _VoidCard({super.key, required this.row});
  final VoidRow row;

  String? _reason(GlLocalizations t) {
    final r = row.reason;
    if (r == null) return null;
    try {
      return rejectReasonLabel(RejectReason.fromJson(r), t);
    } on Object {
      return r;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final rejected = row.kind == VoidKind.rejectedOrder;
    final at = row.at.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final when = localizeDigits('${at.day}/${at.month} ${two(at.hour)}:${two(at.minute)}', lang);
    final items = row.items.map((i) => '${i.name} × ${localizeDigits('${i.quantity}', lang)}').join('، ');
    final why = [?_reason(t), if (row.note != null && row.note!.isNotEmpty) row.note!].join(' · ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(rejected ? Icons.block_rounded : Icons.remove_shopping_cart_outlined, color: rejected ? GlColors.coral : GlColors.amber),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(rejected ? t.voidsRejectedOrder : t.voidsRemovedItem, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(row.deviceName),
                  Text('${row.byUserName} · $when', style: const TextStyle(color: GlColors.textMuted, fontSize: 12)),
                  const SizedBox(height: 4),
                  Text(items),
                  if (why.isNotEmpty) Text(why, style: const TextStyle(color: GlColors.textMuted)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            MoneyText(row.value, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

class _FlagCard extends StatelessWidget {
  const _FlagCard({super.key, required this.row});
  final FlagRow row;

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final at = row.atUtc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final when = localizeDigits('${at.day}/${at.month} ${two(at.hour)}:${two(at.minute)}', lang);
    final notes = [
      if (row.rejected) t.flagRejected,
      if (row.rejected && row.detail != null) codeText(row.detail!, t),
      for (final f in row.flags) t.tillFlag(f),
    ].join(' · ');
    return Card(
      child: ListTile(
        leading: Icon(Icons.flag_rounded, color: row.rejected ? GlColors.coral : GlColors.amber),
        title: Text('${t.tillAction(row.type)} · ${row.userName}'),
        subtitle: Text('$notes\n$when'),
        isThreeLine: true,
      ),
    );
  }
}
