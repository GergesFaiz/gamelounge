import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';

import '../../app/providers.dart';
import '../floor/floor_controller.dart';
import '../shift/shift_providers.dart';

class QuickSaleLine {
  const QuickSaleLine(this.product, this.quantity);
  final Product product;
  final int quantity;

  Money get total => Money(product.price.piasters * quantity);
}

class QuickSaleState {
  const QuickSaleState({this.lines = const [], this.busy = false, this.error, this.needsOpenShift = false, this.done = false, this.retryLocked = false});

  final List<QuickSaleLine> lines;
  final bool busy;

  /// The last failure (an [ApiError] or [ApiUnreachable]); the sheet turns it into text.
  final Object? error;
  final bool needsOpenShift;

  /// The sale was paid or its lines were added to a device.
  final bool done;

  /// A sale request got no definite answer, so the server may have stored it: lines and payments stay
  /// as sent and the only way on is retrying the same sale or closing the sheet.
  final bool retryLocked;

  Money get subtotal => lines.fold(Money.zero, (a, l) => a + l.total);

  QuickSaleState copyWith({List<QuickSaleLine>? lines, bool? busy, Object? error, bool? needsOpenShift, bool? done, bool? retryLocked}) => QuickSaleState(
        lines: lines ?? this.lines,
        busy: busy ?? this.busy,
        error: error,
        needsOpenShift: needsOpenShift ?? this.needsOpenShift,
        done: done ?? this.done,
        retryLocked: retryLocked ?? this.retryLocked,
      );
}

final quickSaleControllerProvider =
    NotifierProvider.autoDispose.family<QuickSaleController, QuickSaleState, String>(QuickSaleController.new);

/// One counter sale being built. The sale id is made once per sheet and reused on every retry, so a lost
/// answer never sells twice.
class QuickSaleController extends Notifier<QuickSaleState> {
  QuickSaleController(this.branchId);
  final String branchId;

  late final String _saleId = newGuid();

  @override
  QuickSaleState build() => const QuickSaleState();

  void add(Product p) {
    if (state.retryLocked) return;
    final lines = [...state.lines];
    final i = lines.indexWhere((l) => l.product.id == p.id);
    if (i < 0) {
      lines.add(QuickSaleLine(p, 1));
    } else {
      lines[i] = QuickSaleLine(p, lines[i].quantity + 1);
    }
    state = state.copyWith(lines: lines);
  }

  void remove(Product p) {
    if (state.retryLocked) return;
    final lines = [
      for (final l in state.lines)
        if (l.product.id != p.id) l else if (l.quantity > 1) QuickSaleLine(p, l.quantity - 1),
    ];
    state = state.copyWith(lines: lines);
  }

  /// Sells the lines at the counter; null when it failed (see [QuickSaleState.error] and `needsOpenShift`).
  Future<SaleDto?> payNow(List<PaymentLine> payments, {Money discount = Money.zero}) async {
    if (state.busy || state.done || state.lines.isEmpty) return null;
    state = state.copyWith(busy: true, needsOpenShift: false);
    final api = ref.read(apiProvider);
    try {
      final sale = await api.createSale(
        branchId,
        saleId: _saleId,
        lines: [for (final l in state.lines) (productId: l.product.id, quantity: l.quantity)],
        discount: discount,
        payments: payments,
      );
      state = state.copyWith(busy: false, done: true);
      ref.invalidate(currentShiftProvider(branchId));
      return sale;
    } on SessionExpired {
      state = state.copyWith(busy: false);
      ref.read(authControllerProvider.notifier).sessionExpired();
    } on ApiError catch (e) {
      if (e.status == 409 && await _noOpenShift(api)) {
        state = state.copyWith(busy: false, needsOpenShift: true);
      } else {
        // A 5xx may have stored the sale; a 4xx stored nothing.
        state = state.copyWith(busy: false, error: e, retryLocked: e.status >= 500);
      }
    } on ApiUnreachable catch (e) {
      state = state.copyWith(busy: false, error: e, retryLocked: true);
    }
    return null;
  }

  /// Adds each line to the device's running bill. A line that went through leaves the sheet at once, so a
  /// retry after a failure sends only what is still missing.
  Future<void> addToDevice(String sessionId) async {
    if (state.busy || state.done || state.lines.isEmpty) return;
    state = state.copyWith(busy: true);
    final api = ref.read(apiProvider);
    try {
      for (final line in [...state.lines]) {
        await api.addItem(sessionId, productId: line.product.id, quantity: line.quantity);
        state = state.copyWith(lines: [
          for (final l in state.lines)
            if (l.product.id != line.product.id) l,
        ]);
      }
      state = state.copyWith(busy: false, done: true);
    } on SessionExpired {
      state = state.copyWith(busy: false);
      ref.read(authControllerProvider.notifier).sessionExpired();
      return;
    } on ApiError catch (e) {
      state = state.copyWith(busy: false, error: e);
    } on ApiUnreachable catch (e) {
      state = state.copyWith(busy: false, error: e);
    }
    await ref.read(floorControllerProvider(branchId).notifier).reload();
  }

  Future<bool> _noOpenShift(GlApi api) async {
    try {
      return await api.currentShift(branchId) == null;
    } on Exception {
      return false;
    }
  }
}
