import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';
import '../floor/floor_controller.dart';
import '../orders/orders_controller.dart';
import '../shift/shift_providers.dart';

/// What the cashier typed, kept per session for the life of the app: a sign-in in the middle of a checkout
/// (expired session) must not lose it.
class CheckoutDraft {
  final amounts = <PaymentMethod, String>{};
  var discount = '';
}

final checkoutDraftsProvider = Provider<Map<String, CheckoutDraft>>((ref) => {});

enum PayProblem { invalidAmount, discountOverBill, nonCashOverTotal, paidLess }

/// The checkout arithmetic, mirroring the server's rules.
class PayCheck {
  PayCheck._(this.total, this.paid, this.change, this.problem);

  factory PayCheck.of({required Money subtotal, required Money? discount, required Map<PaymentMethod, Money?> amounts}) {
    if (discount == null || amounts.values.any((a) => a == null)) return PayCheck._(subtotal, Money.zero, Money.zero, PayProblem.invalidAmount);
    if (discount > subtotal) return PayCheck._(subtotal, Money.zero, Money.zero, PayProblem.discountOverBill);
    final total = subtotal - discount;
    var nonCash = Money.zero;
    var cash = Money.zero;
    amounts.forEach((m, a) => m == PaymentMethod.cash ? cash += a! : nonCash += a!);
    final paid = cash + nonCash;
    final problem = nonCash > total
        ? PayProblem.nonCashOverTotal
        : paid < total
            ? PayProblem.paidLess
            : null;
    return PayCheck._(total, paid, problem == null ? paid - total : Money.zero, problem);
  }

  final Money total;
  final Money paid;
  final Money change;
  final PayProblem? problem;

  String? message(GlLocalizations t) => switch (problem) {
        PayProblem.invalidAmount => t.payInvalidAmount,
        PayProblem.discountOverBill => t.payDiscountOver,
        PayProblem.nonCashOverTotal => t.payNonCashOver,
        PayProblem.paidLess => t.payPaidLess,
        null => null,
      };
}

/// Empty means zero; anything unparseable is null.
Money? amountOf(String text) => text.trim().isEmpty ? Money.zero : parseMoney(text);

class CheckoutArgs {
  const CheckoutArgs(this.branchId, this.sessionId);
  final String branchId;
  final String sessionId;

  @override
  bool operator ==(Object other) => other is CheckoutArgs && other.branchId == branchId && other.sessionId == sessionId;
  @override
  int get hashCode => Object.hash(branchId, sessionId);
}

class CheckoutState {
  const CheckoutState(
      {this.bill, this.loadError, this.submitting = false, this.error, this.needsOpenShift = false, this.pendingOrders = false, this.receipt});

  /// Items total and discount come from here; time cost is recomputed locally every second.
  final BillDto? bill;
  final Object? loadError;
  final bool submitting;
  final String? error;
  final bool needsOpenShift;

  /// The server refused because the session still has orders waiting for a decision.
  final bool pendingOrders;
  final ReceiptDto? receipt;

  CheckoutState copyWith(
          {BillDto? bill, Object? loadError, bool? submitting, String? error, bool? needsOpenShift, bool? pendingOrders, ReceiptDto? receipt}) =>
      CheckoutState(
        bill: bill ?? this.bill,
        loadError: loadError,
        submitting: submitting ?? this.submitting,
        error: error,
        needsOpenShift: needsOpenShift ?? this.needsOpenShift,
        pendingOrders: pendingOrders ?? this.pendingOrders,
        receipt: receipt ?? this.receipt,
      );
}

final checkoutControllerProvider =
    NotifierProvider.autoDispose.family<CheckoutController, CheckoutState, CheckoutArgs>(CheckoutController.new);

class CheckoutController extends Notifier<CheckoutState> {
  CheckoutController(this.args);
  final CheckoutArgs args;

  CheckoutDraft get draft => ref.read(checkoutDraftsProvider).putIfAbsent(args.sessionId, CheckoutDraft.new);

  @override
  CheckoutState build() {
    // Deciding one of this session's orders (here or on another till) changes its items: re-read the bill.
    ref.listen(
      ordersControllerProvider(args.branchId).select((o) => o.value?.where((x) => x.sessionId == args.sessionId).length),
      (before, after) {
        if (before != null && after != null && after < before) unawaited(load());
      },
    );
    unawaited(Future.microtask(load));
    return const CheckoutState();
  }

  Future<void> load() async {
    try {
      final bill = await ref.read(apiProvider).bill(args.sessionId);
      state = state.copyWith(bill: bill, error: state.error);
    } on SessionExpired {
      ref.read(authControllerProvider.notifier).sessionExpired(returnTo: '/checkout/${args.sessionId}');
    } on Exception catch (e) {
      state = state.copyWith(loadError: e);
    }
  }

  /// The session's time cost as of the floor's server clock.
  Money? timeCost() {
    final floor = ref.read(floorControllerProvider(args.branchId)).value;
    final session = floor?.devices.map((d) => d.session).nonNulls.where((s) => s.sessionId == args.sessionId).firstOrNull;
    if (floor == null || session == null) return state.bill?.timeCost;
    return Money(timeCostEgp(session.segments, floor.clock.nowUtc()) * 100);
  }

  PayCheck check({required bool canDiscount}) {
    final bill = state.bill;
    final subtotal = (timeCost() ?? Money.zero) + (bill?.itemsTotal ?? Money.zero);
    return PayCheck.of(
      subtotal: subtotal,
      discount: canDiscount ? amountOf(draft.discount) : Money.zero,
      amounts: {for (final m in PaymentMethod.values) m: amountOf(draft.amounts[m] ?? '')},
    );
  }

  /// Sends the checkout once; on failure the form keeps everything typed.
  Future<void> submit({required bool canDiscount, required GlLocalizations t}) async {
    if (state.submitting || state.receipt != null || state.bill == null) return;
    final c = check(canDiscount: canDiscount);
    if (c.problem != null) {
      state = state.copyWith(error: c.message(t));
      return;
    }
    state = state.copyWith(submitting: true, needsOpenShift: false, pendingOrders: false);
    final api = ref.read(apiProvider);
    try {
      final receipt = await api.checkout(
        args.sessionId,
        discount: canDiscount ? amountOf(draft.discount)! : Money.zero,
        payments: [
          for (final m in PaymentMethod.values)
            if (amountOf(draft.amounts[m] ?? '')! > Money.zero) PaymentLine(m, amountOf(draft.amounts[m]!)!),
        ],
      );
      ref.read(checkoutDraftsProvider).remove(args.sessionId);
      state = state.copyWith(submitting: false, receipt: receipt);
      unawaited(ref.read(floorControllerProvider(args.branchId).notifier).reload());
      ref.invalidate(currentShiftProvider(args.branchId));
    } on SessionExpired {
      state = state.copyWith(submitting: false);
      ref.read(authControllerProvider.notifier).sessionExpired(returnTo: '/checkout/${args.sessionId}');
    } on ApiError catch (e) {
      if (e.status == 409 && e.code == 'pendingOrders') {
        state = state.copyWith(submitting: false, pendingOrders: true);
        unawaited(ref.read(ordersControllerProvider(args.branchId).notifier).reload()); // the list may be behind
        return;
      }
      if (e.status == 409 && await _noOpenShift(api)) {
        state = state.copyWith(submitting: false, needsOpenShift: true);
        return;
      }
      state = state.copyWith(submitting: false, error: e.status == 422 ? '${errorText(e, t)} — ${t.checkoutTotalChanged}' : errorText(e, t));
      // The server's total moved on (time passed) or the bill changed: show the current one.
      if (e.status == 422) await load();
    } on ApiUnreachable catch (e) {
      state = state.copyWith(submitting: false, error: errorText(e, t));
    }
  }

  Future<bool> _noOpenShift(GlApi api) async {
    try {
      return await api.currentShift(args.branchId) == null;
    } on Exception {
      return false;
    }
  }
}
