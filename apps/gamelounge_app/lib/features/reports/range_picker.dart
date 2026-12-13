import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Both ends are shop-local calendar dates, inclusive.
typedef DayRange = ({DateTime from, DateTime to});

enum RangePreset { today, last7, month, custom }

DayRange rangeFor(RangePreset p, DateTime today) => switch (p) {
      RangePreset.today => (from: today, to: today),
      RangePreset.month => (from: DateTime(today.year, today.month), to: today),
      RangePreset.last7 || RangePreset.custom => (from: DateTime(today.year, today.month, today.day - 6), to: today),
    };

class RangePicker extends StatelessWidget {
  const RangePicker({super.key, required this.preset, required this.range, required this.today, required this.onChanged});
  final RangePreset preset;
  final DayRange range;
  final DateTime today;
  final void Function(RangePreset preset, DayRange range) onChanged;

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    String d(DateTime x) => localizeDigits('${x.day}/${x.month}/${x.year}', lang);

    Widget chip(RangePreset p, String label) => ChoiceChip(
          key: Key(switch (p) {
            RangePreset.today => 'range-today',
            RangePreset.last7 => 'range-7',
            RangePreset.month => 'range-month',
            RangePreset.custom => 'range-custom',
          }),
          label: Text(label),
          selected: preset == p,
          onSelected: (_) async {
            if (p != RangePreset.custom) return onChanged(p, rangeFor(p, today));
            final picked = await showDateRangePicker(
              context: context,
              firstDate: DateTime(today.year - 3),
              lastDate: today,
              initialDateRange: DateTimeRange(start: range.from, end: range.to),
            );
            if (picked != null) onChanged(p, (from: picked.start, to: picked.end));
          },
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(spacing: 8, runSpacing: 8, children: [
          chip(RangePreset.today, t.rangeToday),
          chip(RangePreset.last7, t.range7),
          chip(RangePreset.month, t.rangeMonth),
          chip(RangePreset.custom, t.rangeCustom),
        ]),
        const SizedBox(height: 6),
        Text(range.from == range.to ? d(range.from) : '${d(range.from)} – ${d(range.to)}',
            style: const TextStyle(color: GlColors.textMuted)),
      ],
    );
  }
}
