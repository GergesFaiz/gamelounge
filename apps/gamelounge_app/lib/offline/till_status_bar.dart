import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../app/error_text.dart';
import '../app/providers.dart';
import '../features/shift/shift_providers.dart';
import 'till_api.dart';

/// How often the till sends what waits and tells the server it is here.
const tillTickInterval = Duration(seconds: 10);

/// Runs the till behind every screen: ticks it, reloads what a sync may have changed, and shows the status
/// bar above [child]. With a plain [GlApi] it shows [child] only.
class TillHost extends ConsumerStatefulWidget {
  const TillHost({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<TillHost> createState() => _TillHostState();
}

class _TillHostState extends ConsumerState<TillHost> {
  TillApi? _till;
  Timer? _timer;
  var _version = 0;

  @override
  void initState() {
    super.initState();
    final api = ref.read(apiProvider);
    if (api is! TillApi) return;
    _till = api;
    api.status.addListener(_onStatus);
    _timer = Timer.periodic(tillTickInterval, (_) => unawaited(_tick()));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _till?.status.removeListener(_onStatus);
    super.dispose();
  }

  Future<void> _tick() async {
    if (ref.read(authControllerProvider).value == null) return;
    try {
      await _till!.tick();
    } on SessionExpired {
      if (mounted) ref.read(authControllerProvider.notifier).sessionExpired();
    } on Exception {
      // A server error; the next tick tries again.
    }
  }

  void _onStatus() {
    final version = _till!.status.value.version;
    if (version == _version || !mounted) return;
    _version = version;
    ref.read(tillSyncProvider.notifier).bump();
    ref.invalidate(currentShiftProvider);
  }

  @override
  Widget build(BuildContext context) {
    final till = _till;
    if (till == null) return widget.child;
    final signedIn = ref.watch(authControllerProvider.select((a) => a.value != null));
    return ValueListenableBuilder(
      valueListenable: till.status,
      builder: (context, status, _) {
        final shown = signedIn && (status.offline || status.lost || status.pending > 0 || status.failed > 0);
        return Column(
          children: [
            if (shown) _TillBar(status: status, onFailedTap: _showFailed, onLostTap: () => unawaited(till.clearLost())),
            Expanded(
              // A container of its own: a route blocks the semantics of everything painted before it,
              // which would otherwise silence the bar. The bar also already covers the top system padding.
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                child: MediaQuery.removePadding(context: context, removeTop: shown, child: widget.child),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showFailed() async {
    final till = _till!;
    final failed = await till.failedActions();
    // The bar sits above the navigator, so the dialog needs the navigator's own context.
    final dialogContext = ref.read(routerProvider).routerDelegate.navigatorKey.currentContext;
    if (dialogContext == null || !dialogContext.mounted) return;
    final clear = await showDialog<bool>(
      context: dialogContext,
      builder: (_) => _FailedDialog(failed: failed),
    );
    if (clear == true) await till.clearFailed();
  }
}

class _TillBar extends StatelessWidget {
  const _TillBar({required this.status, required this.onFailedTap, required this.onLostTap});
  final TillStatus status;
  final VoidCallback onFailedTap;
  final VoidCallback onLostTap;

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    // Each line is a node of its own, announced when it changes, never the label of the whole page.
    Widget line(IconData icon, String text, Color color, {VoidCallback? onTap}) => Semantics(
      container: true,
      liveRegion: true,
      button: onTap != null,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text, style: TextStyle(color: color)),
              ),
            ],
          ),
        ),
      ),
    );
    return Material(
      key: const Key('till-bar'),
      color: GlColors.surface,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (status.lost) line(Icons.warning_amber_rounded, t.tillLost, GlColors.coral, onTap: onLostTap),
            if (status.serverError)
              line(Icons.cloud_off_rounded, t.tillServerError(status.pending), GlColors.coral)
            else if (status.offline)
              line(Icons.cloud_off_rounded, t.tillOffline(status.pending), GlColors.amber)
            else if (status.pending > 0)
              line(Icons.cloud_upload_rounded, t.tillSending(status.pending), GlColors.teal),
            if (status.failed > 0) line(Icons.error_outline_rounded, t.tillFailed(status.failed), GlColors.coral, onTap: onFailedTap),
          ],
        ),
      ),
    );
  }
}

class _FailedDialog extends StatelessWidget {
  const _FailedDialog({required this.failed});
  final List<FailedAction> failed;

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    String two(int n) => n.toString().padLeft(2, '0');
    String when(DateTime at) => localizeDigits('${at.day}/${at.month} ${two(at.hour)}:${two(at.minute)}', lang);
    return AlertDialog(
      title: Text(t.tillFailedTitle),
      content: SizedBox(
        width: 360,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final f in failed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${t.tillAction(f.type)} · ${when(f.atUtc.toLocal())}'),
                subtitle: Text(codeText(f.code, t)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(key: const Key('till-clear-failed'), onPressed: () => Navigator.of(context).pop(true), child: Text(t.tillFailedClear)),
      ],
    );
  }
}
