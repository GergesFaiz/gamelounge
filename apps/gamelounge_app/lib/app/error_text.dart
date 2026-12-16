import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';

/// What to tell the user about [e], always from the ARB strings when the server's message is one we
/// know. The API speaks English; the Arabic UI never shows that text (unknown messages fall back to
/// a sentence for the status), while the English UI may show an unknown server message as is.
String errorText(Object e, GlLocalizations t) => switch (e) {
      ApiError() => _apiErrorText(e, t),
      ApiUnreachable() => t.errorUnreachable,
      _ => t.errorGeneric,
    };

String _apiErrorText(ApiError e, GlLocalizations t) {
  final server = e.message;
  final known = server == null ? null : _known(t)[server];
  if (known != null) return known;
  if (server != null && t.localeName != 'ar') return server;
  final coded = e.code == null ? null : _coded(t)[e.code];
  if (coded != null) return coded;
  return switch (e.status) {
    409 => t.errorConflict,
    400 || 422 => t.errorInvalid,
    403 => t.errorForbidden,
    404 => t.errorNotFound,
    429 => t.errorTooMany,
    _ => t.errorGeneric,
  };
}

/// What a till command's refusal [code] means; used where there is no server message.
String codeText(String code, GlLocalizations t) => _coded(t)[code] ?? t.errorConflict;

Map<String, String> _coded(GlLocalizations t) => {
      'error': t.errorGeneric,
      'deviceBusy': t.errorDeviceBusy,
      'sessionClosed': t.errorSessionClosed,
      'noShift': t.errorNoOpenShift,
      'shiftOpen': t.errorShiftAlreadyOpen,
      'activeSessions': t.closeShiftBlocked,
      'pendingOrders': t.checkoutPendingOrders,
      'unpriced': t.errorUnpriced,
      'forbidden': t.errorForbidden,
      'notFound': t.errorNotFound,
      'invalid': t.errorInvalid,
    };

// Server messages (src/GameLounge.Api) that a cashier or owner can meet in this app.
Map<String, String> _known(GlLocalizations t) => {
      'Device already has an active session.': t.errorDeviceBusy,
      'Target device already has an active session.': t.errorTargetBusy,
      'Session is already checked out.': t.errorSessionClosed,
      'Session is closed.': t.errorSessionClosed,
      'Open a shift before checking out.': t.errorNoOpenShift,
      'Shift is closed.': t.errorShiftClosed,
      'A shift is already open.': t.errorShiftAlreadyOpen,
      'Check out all running and paused sessions before closing the shift.': t.closeShiftBlocked,
      'Paid amount is less than the total.': t.errorPaidLess,
      'Non-cash payments cannot exceed the total.': t.errorNonCashOver,
      'Discount is larger than the bill.': t.errorDiscountTooBig,
      'Phone number already registered.': t.errorPhoneTaken,
      'Invalid Egyptian mobile number.': t.errorPhoneInvalid,
      "Set this device's rate for this mode first.": t.errorUnpriced,
    };
