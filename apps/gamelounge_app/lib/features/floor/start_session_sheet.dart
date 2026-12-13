import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import 'action_error.dart';
import 'floor_controller.dart';
import 'live.dart';

Future<void> showStartSessionSheet(BuildContext context, {required String branchId, required DeviceStateDto device}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => StartSessionSheet(branchId: branchId, device: device),
    );

class StartSessionSheet extends ConsumerStatefulWidget {
  const StartSessionSheet({super.key, required this.branchId, required this.device});
  final String branchId;
  final DeviceStateDto device;

  @override
  ConsumerState<StartSessionSheet> createState() => _StartSessionSheetState();
}

class _StartSessionSheetState extends ConsumerState<StartSessionSheet> {
  /// One id per sheet: a retry after a lost answer sends the same id, so the server starts at most one session.
  final _sessionId = newGuid();
  var _mode = DeviceMode.single;
  var _controllers = 2;
  var _busy = false;
  String? _error;

  Future<void> _start() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await runAction(context, ref, () async {
      await ref.read(apiProvider).startSession(
            deviceId: widget.device.deviceId,
            sessionId: _sessionId,
            mode: _mode,
            controllers: _controllers,
          );
      await ref.read(floorControllerProvider(widget.branchId).notifier).reload();
    });
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    return Padding(
      key: const Key('start-session-sheet'),
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${t.startSessionTitle} · ${widget.device.name}', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          SegmentedButton<DeviceMode>(
            segments: [
              for (final m in DeviceMode.values)
                ButtonSegment(value: m, label: Text(modeLabel(m, t), key: Key('mode-${m.name}'))),
            ],
            selected: {_mode},
            onSelectionChanged: _busy ? null : (s) => setState(() => _mode = s.single),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: Text(t.controllersLabel)),
              IconButton(
                key: const Key('controllers-dec'),
                onPressed: _busy || _controllers <= 1 ? null : () => setState(() => _controllers--),
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text(localizeDigits('$_controllers', lang), key: const Key('controllers-count'), style: Theme.of(context).textTheme.titleMedium),
              IconButton(
                key: const Key('controllers-inc'),
                onPressed: _busy || _controllers >= 4 ? null : () => setState(() => _controllers++),
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
          if (_error != null) ErrorLine(_error!, key: const Key('start-session-error')),
          const SizedBox(height: 16),
          PrimaryButton(key: const Key('start-session-submit'), label: t.startSessionSubmit, busy: _busy, onPressed: _start),
        ],
      ),
    );
  }
}
