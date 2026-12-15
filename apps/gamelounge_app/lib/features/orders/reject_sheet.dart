import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

typedef RejectChoice = ({RejectReason reason, String? note});

/// The server's limit on the note.
const rejectNoteMaxLength = 100;

/// Asks why an order is rejected; null when dismissed.
Future<RejectChoice?> showRejectSheet(BuildContext context) => showModalBottomSheet<RejectChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const RejectSheet(),
    );

String rejectReasonLabel(RejectReason r, GlLocalizations t) => switch (r) {
      RejectReason.outOfStock => t.orderRejectReasonOutOfStock,
      RejectReason.wrongOrder => t.orderRejectReasonWrongOrder,
      RejectReason.duplicate => t.orderRejectReasonDuplicate,
      RejectReason.other => t.orderRejectReasonOther,
    };

/// A reason is required; the note is required for "other" and optional otherwise.
class RejectSheet extends StatefulWidget {
  const RejectSheet({super.key});

  @override
  State<RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends State<RejectSheet> {
  final _note = TextEditingController();
  RejectReason? _reason;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  bool get _valid => _reason != null && (_reason != RejectReason.other || _note.text.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    return Padding(
      key: const Key('reject-sheet'),
      padding: EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in RejectReason.values)
                ChoiceChip(
                  key: Key('reject-reason-${r.name}'),
                  label: Text(rejectReasonLabel(r, t)),
                  selected: _reason == r,
                  onSelected: (_) => setState(() => _reason = r),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('reject-note'),
            controller: _note,
            maxLength: rejectNoteMaxLength,
            decoration: InputDecoration(hintText: t.orderRejectNoteHint),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          PrimaryButton(
            key: const Key('reject-confirm'),
            label: t.orderReject,
            onPressed: _valid ? () => Navigator.of(context).pop<RejectChoice>((reason: _reason!, note: _note.text.trim().isEmpty ? null : _note.text.trim())) : null,
          ),
        ],
      ),
    );
  }
}
