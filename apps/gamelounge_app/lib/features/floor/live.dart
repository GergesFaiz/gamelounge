import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';

/// Ticks once a second while anything on screen shows a running timer.
final secondTickerProvider = StreamProvider.autoDispose<int>((ref) => Stream.periodic(const Duration(seconds: 1), (i) => i));

DeviceVisualState visualStateOf(DeviceStatus s) => switch (s) {
      DeviceStatus.available => DeviceVisualState.available,
      DeviceStatus.running => DeviceVisualState.running,
      DeviceStatus.paused => DeviceVisualState.paused,
      DeviceStatus.disabled => DeviceVisualState.disabled,
    };

/// Time cost so far, as the server would bill it now.
Money accruedOf(ActiveSession s, DateTime serverNowUtc) => Money(timeCostEgp(s.segments, serverNowUtc) * 100);

String modeLabel(DeviceMode m, GlLocalizations t) => switch (m) {
      DeviceMode.single => t.modeSingle,
      DeviceMode.multi => t.modeMulti,
    };
