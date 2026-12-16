// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'gl_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class GlLocalizationsEn extends GlLocalizations {
  GlLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get deviceAvailable => 'Available';

  @override
  String get deviceRunning => 'Running';

  @override
  String get devicePaused => 'Paused';

  @override
  String get deviceDisabled => 'Disabled';

  @override
  String get kindPs3 => 'PS3';

  @override
  String get kindPs4 => 'PS4';

  @override
  String get kindPs5 => 'PS5';

  @override
  String get kindPc => 'PC';

  @override
  String get kindBilliard => 'Billiard';

  @override
  String get kindRoom => 'Room';

  @override
  String get amountPadDelete => 'Delete';

  @override
  String get amountHint => 'Amount';

  @override
  String get appTitle => 'GameLounge';

  @override
  String get loginTitle => 'Sign in';

  @override
  String get loginPhone => 'Mobile number';

  @override
  String get loginPassword => 'Password';

  @override
  String get loginSubmit => 'Sign in';

  @override
  String get loginWrongCredentials => 'Wrong mobile number or password';

  @override
  String get errorUnreachable =>
      'Can\'t reach the server. Check the connection and try again';

  @override
  String get errorRequired => 'Required';

  @override
  String get logout => 'Sign out';

  @override
  String get floorTitle => 'Floor';

  @override
  String get dashboardTitle => 'Dashboard';

  @override
  String get floorReconnecting =>
      'Reconnecting… the floor refreshes every 5 seconds';

  @override
  String get floorNoBranch => 'No branches yet. Ask the owner to add one.';

  @override
  String get floorEmpty => 'No devices in this branch yet.';

  @override
  String get retry => 'Try again';

  @override
  String get startSessionTitle => 'Start session';

  @override
  String get modeSingle => 'Single';

  @override
  String get modeMulti => 'Multi';

  @override
  String get controllersLabel => 'Controllers';

  @override
  String get startSessionSubmit => 'Start';

  @override
  String get actionPause => 'Pause';

  @override
  String get actionResume => 'Resume';

  @override
  String actionChangeModeTo(String mode) {
    return 'Switch to $mode';
  }

  @override
  String get actionMove => 'Move to another device';

  @override
  String get actionAddItems => 'Add items';

  @override
  String get moveTitle => 'Choose a device';

  @override
  String get moveNoTargets => 'No device is free right now';

  @override
  String get itemsTitle => 'Items';

  @override
  String itemAdded(String name) {
    return 'Added $name';
  }

  @override
  String itemRemoved(String name) {
    return 'Removed $name';
  }

  @override
  String get removeOneItem => 'Remove one';

  @override
  String get noProducts => 'No products yet. The owner can add them.';

  @override
  String get back => 'Back';

  @override
  String get errorGeneric => 'Something went wrong. Try again';

  @override
  String get errorDeviceBusy => 'This device already has a running session';

  @override
  String get errorTargetBusy =>
      'The device you picked already has a running session';

  @override
  String get errorSessionClosed => 'This session is already checked out';

  @override
  String get errorNoOpenShift => 'Open a shift first';

  @override
  String get errorShiftClosed => 'This shift is closed';

  @override
  String get errorShiftAlreadyOpen => 'A shift is already open';

  @override
  String get errorPaidLess => 'The amount paid is less than the total';

  @override
  String get errorNonCashOver => 'Non-cash payments are more than the total';

  @override
  String get errorDiscountTooBig => 'The discount is larger than the bill';

  @override
  String get errorPhoneTaken => 'This phone number is already registered';

  @override
  String get errorPhoneInvalid => 'Not a valid Egyptian mobile number';

  @override
  String get errorUnpriced => 'Set this device\'s rate for this mode first';

  @override
  String get errorConflict => 'Something changed; refresh and try again';

  @override
  String get errorInvalid =>
      'Some details are not valid; check them and try again';

  @override
  String get errorForbidden => 'You are not allowed to do this';

  @override
  String get errorNotFound => 'This item no longer exists';

  @override
  String get errorTooMany => 'Too many attempts; wait a minute and try again';

  @override
  String get checkoutTitle => 'Checkout';

  @override
  String get checkoutTime => 'Play time';

  @override
  String get checkoutItems => 'Items';

  @override
  String get checkoutDiscount => 'Discount';

  @override
  String get checkoutTotal => 'Total';

  @override
  String get checkoutPaid => 'Paid';

  @override
  String get checkoutChange => 'Change due';

  @override
  String get payCash => 'Cash';

  @override
  String get payInstaPay => 'InstaPay';

  @override
  String get payWallet => 'Wallet';

  @override
  String get checkoutConfirm => 'Confirm checkout';

  @override
  String get payPaidLess => 'Paid is less than the total';

  @override
  String get payNonCashOver => 'Electronic payments exceed the total';

  @override
  String get payInvalidAmount => 'Invalid number';

  @override
  String get payDiscountOver => 'Discount is larger than the bill';

  @override
  String checkoutDone(String change) {
    return 'Checked out. Change: $change';
  }

  @override
  String get openShiftPrompt => 'Open a shift before checking out';

  @override
  String get openShiftAction => 'Open shift';

  @override
  String get actionCheckout => 'Checkout';

  @override
  String get navFloor => 'Floor';

  @override
  String get checkoutTotalChanged => 'The bill was updated; check the total';

  @override
  String get shiftTitle => 'Shift';

  @override
  String get shiftNone => 'No open shift';

  @override
  String get shiftOpeningCash => 'Opening cash';

  @override
  String get shiftExpectedCash => 'Expected in drawer';

  @override
  String shiftBarOpen(String amount) {
    return 'Shift open · expected in drawer $amount';
  }

  @override
  String get openingCashLabel => 'Cash in the drawer now';

  @override
  String get openShiftSubmit => 'Open shift';

  @override
  String get closeShiftAction => 'Close shift';

  @override
  String get countedCashLabel => 'How much did you count?';

  @override
  String get closeShiftSubmit => 'Close shift';

  @override
  String get closeShiftBlocked =>
      'Check out every running device before closing the shift';

  @override
  String get shiftSummaryTitle => 'Shift summary';

  @override
  String get shiftCounted => 'Counted';

  @override
  String get shiftDifference => 'Difference (counted − expected)';

  @override
  String get expenseAction => 'Drawer expense';

  @override
  String get expenseAmount => 'Amount';

  @override
  String get expenseNote => 'Reason';

  @override
  String get expenseSubmit => 'Record expense';

  @override
  String get expenseAmountPositive => 'Amount must be more than zero';

  @override
  String get expenseNoteRequired => 'Write the reason';

  @override
  String get done => 'Done';

  @override
  String get dashRevenueToday => 'Today\'s revenue';

  @override
  String get dashDrawer => 'Expected in drawer';

  @override
  String get dashRunning => 'Devices in use';

  @override
  String get dashCashier => 'Shift cashier';

  @override
  String get dashNoShift => 'No open shift';

  @override
  String get dashLast7 => 'Revenue, last 7 days';

  @override
  String get dashLiveFloor => 'Live floor';

  @override
  String get branchLabel => 'Branch';

  @override
  String get staffTitle => 'Staff';

  @override
  String get navStaff => 'Staff';

  @override
  String get staffRemaining => 'Salary left';

  @override
  String get staffAdd => 'Add staff';

  @override
  String get staffName => 'Name';

  @override
  String get roleCashier => 'Cashier';

  @override
  String get roleManager => 'Manager';

  @override
  String get roleOwner => 'Owner';

  @override
  String get staffRole => 'Role';

  @override
  String get staffSalary => 'Monthly salary';

  @override
  String get staffCreate => 'Add';

  @override
  String get payrollTitle => 'This month';

  @override
  String get payrollSalary => 'Salary';

  @override
  String get payrollAbsentDays => 'Absent days';

  @override
  String get payrollDeduction => 'Absence deduction';

  @override
  String get payrollAdvances => 'Advances';

  @override
  String get payrollRemaining => 'Left to pay';

  @override
  String get attendanceTitle =>
      'Attendance — tap a day to mark absent or present';

  @override
  String get advanceAction => 'Advance';

  @override
  String get advanceAmount => 'Amount';

  @override
  String get advanceNote => 'Note (optional)';

  @override
  String get advanceFromDrawer => 'Pay from the shift drawer';

  @override
  String get advanceSubmit => 'Record advance';

  @override
  String get advanceNoShift =>
      'No open shift in this branch. Open one or pay the advance outside the drawer';

  @override
  String get staffNone => 'No staff yet';

  @override
  String get passwordMin => 'At least 8 characters';

  @override
  String get reportsTitle => 'Reports';

  @override
  String get navReports => 'Reports';

  @override
  String get rangeToday => 'Today';

  @override
  String get range7 => 'Last 7 days';

  @override
  String get rangeMonth => 'This month';

  @override
  String get rangeCustom => 'Other range';

  @override
  String get tabByDay => 'By day';

  @override
  String get tabByKind => 'By device';

  @override
  String get tabByMethod => 'By payment';

  @override
  String get tabShifts => 'Shifts';

  @override
  String get reportsEmpty => 'No sales in this range';

  @override
  String reportsSessions(String count) {
    return '$count sessions';
  }

  @override
  String get shiftsEmpty => 'No closed shifts in this range';

  @override
  String shiftLabel(String n) {
    return 'Shift $n';
  }

  @override
  String get quickSale => 'Quick sale';

  @override
  String get quickSalePayNow => 'Pay now';

  @override
  String get quickSaleAddToDevice => 'Add to a device';

  @override
  String get quickSalePickDevice => 'Pick a device';

  @override
  String get quickSaleDone => 'Sale done';

  @override
  String get ordersTitle => 'Orders';

  @override
  String get ordersEmpty => 'No new orders';

  @override
  String ordersPendingSemantics(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pending orders',
      one: '1 pending order',
      zero: 'No pending orders',
    );
    return '$_temp0';
  }

  @override
  String get orderAccept => 'Accept';

  @override
  String get orderReject => 'Reject';

  @override
  String get orderRejectReasonOutOfStock => 'Out of stock';

  @override
  String get orderRejectReasonWrongOrder => 'Wrong order';

  @override
  String get orderRejectReasonDuplicate => 'Duplicate order';

  @override
  String get orderRejectReasonOther => 'Other reason';

  @override
  String get orderRejectNoteHint => 'Note for the owner (required for Other)';

  @override
  String get orderFromQr => 'QR order';

  @override
  String get orderAgeNow => 'Just now';

  @override
  String orderAgeMinutes(String minutes) {
    return '$minutes min ago';
  }

  @override
  String get orderNewNotificationTitle => 'New order';

  @override
  String orderNewNotificationBody(String device) {
    return 'New order from $device';
  }

  @override
  String get checkoutPendingOrders => 'This device still has pending orders';

  @override
  String get qrCodesTitle => 'QR codes';

  @override
  String get qrCreate => 'Create code';

  @override
  String get qrRotate => 'Replace code';

  @override
  String get qrRotateConfirm => 'The old code will stop working. Continue?';

  @override
  String get qrDisable => 'Turn off code';

  @override
  String get qrDisableConfirm =>
      'This code will stop working until you create a new one. Continue?';

  @override
  String get qrPrintSheet => 'Print code sheet';

  @override
  String get qrPausedSwitch => 'Pause incoming orders';

  @override
  String get qrNoCode => 'No code for this device';

  @override
  String get qrLabelHint => 'Scan to order from where you sit';

  @override
  String get voidsTitle => 'Removed items';

  @override
  String get voidsRemovedItem => 'Item removed';

  @override
  String get voidsRejectedOrder => 'Order rejected';

  @override
  String voidsToday(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count removals today',
      one: '1 removal today',
      zero: 'Nothing removed today',
    );
    return '$_temp0';
  }

  @override
  String get revenueCounter => 'Counter sales';

  @override
  String orderPageOrderingFor(String device) {
    return 'Ordering for $device';
  }

  @override
  String orderPageSend(String total) {
    return 'Send order · $total';
  }

  @override
  String get orderPageNoteHint => 'Note (optional)';

  @override
  String get orderPageStatusPending => 'Waiting for the cashier to accept';

  @override
  String get orderPageStatusAccepted => 'Order accepted, it is on its way';

  @override
  String get orderPageStatusRejected => 'Order rejected';

  @override
  String get orderPageStatusCancelled => 'Order cancelled';

  @override
  String get orderPageCancel => 'Cancel order';

  @override
  String get orderPageOrderAgain => 'Order again';

  @override
  String get orderPageClosedNoSession =>
      'Ordering is not available yet. Ask the cashier to start your device.';

  @override
  String get orderPageClosedPaused =>
      'Orders are paused for now. Please ask the cashier.';

  @override
  String get orderPageTillAway =>
      'The cashier is offline right now. Please order at the counter.';

  @override
  String get orderPageInvalidCode =>
      'This code does not work. Check the sticker or ask the cashier.';

  @override
  String get orderPageTooMany =>
      'Too many requests right now. Wait a moment and try again.';

  @override
  String get orderPageRejectOutOfStock => 'Out of stock';

  @override
  String get orderPageRejectWrongOrder => 'Wrong order';

  @override
  String get orderPageRejectDuplicate => 'This order was already sent';

  @override
  String get orderPageRejectOther => 'The cashier could not fill this order';

  @override
  String get orderPageError => 'Something went wrong. Please try again.';

  @override
  String get orderPageCurrency => 'EGP';

  @override
  String tillOffline(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Offline · $count actions waiting',
      one: 'Offline · 1 action waiting',
      zero: 'No connection to the server. Keep working.',
    );
    return '$_temp0';
  }

  @override
  String tillSending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sending $count actions…',
      one: 'Sending 1 action…',
    );
    return '$_temp0';
  }

  @override
  String tillFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The server refused $count actions · tap for details',
      one: 'The server refused 1 action · tap for details',
    );
    return '$_temp0';
  }

  @override
  String get tillFailedTitle => 'Refused actions';

  @override
  String get tillFailedClear => 'OK, clear them';

  @override
  String get tillLogoutBlocked =>
      'Some actions have not reached the server yet. Reconnect and wait a moment before signing out.';

  @override
  String tillAction(String type) {
    String _temp0 = intl.Intl.selectLogic(type, {
      'openShift': 'Open shift',
      'expense': 'Expense',
      'closeShift': 'Close shift',
      'start': 'Start device',
      'pause': 'Pause',
      'resume': 'Resume',
      'mode': 'Change mode',
      'move': 'Move session',
      'item': 'Change items',
      'accept': 'Accept order',
      'reject': 'Reject order',
      'checkout': 'Checkout',
      'sale': 'Counter sale',
      'other': 'Action',
    });
    return '$_temp0';
  }

  @override
  String tillFlag(String flag) {
    String _temp0 = intl.Intl.selectLogic(flag, {
      'priceChanged': 'Price changed',
      'rateChanged': 'Hourly rate changed',
      'clockSuspect': 'Device clock in doubt',
      'futureTime': 'Time in the future',
      'totalMismatch': 'Total differs from the server\'s',
      'disabledDevice': 'Disabled device',
      'disabledProduct': 'Disabled product',
      'cashierDiscount': 'Discount by a cashier',
      'cancelledByPlayer': 'Player had cancelled the order',
      'autoRejectedOrders': 'Orders rejected automatically',
      'other': 'Note',
    });
    return '$_temp0';
  }

  @override
  String get flagsTitle => 'Offline actions to review';

  @override
  String get flagRejected => 'Refused';

  @override
  String tillServerError(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Server problem · $count actions waiting',
      one: 'Server problem · 1 action waiting',
      zero: 'The server has a problem. Keep working.',
    );
    return '$_temp0';
  }

  @override
  String get tillLost =>
      'The saved till could not be read and was set aside. Tell the owner, then tap to hide.';
}
