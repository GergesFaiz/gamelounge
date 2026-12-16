import 'package:gl_core/gl_core.dart';

// Wire models for the GameLounge API (contracts/openapi.v1.json). Money is EGP on the wire, piasters here.

typedef Json = Map<String, dynamic>;

DateTime _utc(Object? v) => DateTime.parse(v as String).toUtc();
DateTime? _utcOrNull(Object? v) => v == null ? null : _utc(v);
Money _money(Object? v) => Money.fromJson(v as num);
Money? _moneyOrNull(Object? v) => v == null ? null : _money(v);
List<T> _list<T>(Object? v, T Function(Json) f) => (v as List<dynamic>).map((e) => f(e as Json)).toList();

/// A calendar date as the API sends it (`YYYY-MM-DD`), with no time zone.
DateTime parseApiDate(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String formatApiDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

T _enum<T extends Enum>(List<T> values, Object? v) {
  final s = (v as String).toLowerCase();
  return values.firstWhere((e) => e.name.toLowerCase() == s);
}

String _pascal(Enum e) => e.name[0].toUpperCase() + e.name.substring(1);

enum Role {
  owner,
  manager,
  cashier;

  static Role fromJson(Object? v) => _enum(values, v);
  String toJson() => _pascal(this);
  bool get canManage => this != cashier;
}

enum PaymentMethod {
  cash,
  instaPay,
  wallet;

  static PaymentMethod fromJson(Object? v) => _enum(values, v);
  String toJson() => _pascal(this);
}

enum DeviceStatus {
  available,
  running,
  paused,
  disabled;

  static DeviceStatus fromJson(Object? v) => _enum(values, v);
}

enum SessionStatus {
  running,
  paused,
  closed;

  static SessionStatus fromJson(Object? v) => _enum(values, v);
}

enum AttendanceStatus {
  present,
  absent;

  static AttendanceStatus fromJson(Object? v) => _enum(values, v);
  String toJson() => _pascal(this);
}

enum RevenueGroupBy { day, deviceKind, paymentMethod }

class AuthTokens {
  const AuthTokens({required this.accessToken, required this.refreshToken, this.expiresInSeconds = 900});

  factory AuthTokens.fromJson(Json j) => AuthTokens(
        accessToken: j['accessToken'] as String,
        refreshToken: j['refreshToken'] as String,
        expiresInSeconds: j['expiresInSeconds'] as int? ?? 900,
      );

  final String accessToken;
  final String refreshToken;
  final int expiresInSeconds;

  Json toJson() => {'accessToken': accessToken, 'refreshToken': refreshToken, 'expiresInSeconds': expiresInSeconds};
}

class Me {
  const Me({required this.userId, required this.shopId, required this.name, required this.role});

  factory Me.fromJson(Json j) =>
      Me(userId: j['userId'] as String, shopId: j['shopId'] as String, name: j['name'] as String, role: Role.fromJson(j['role']));

  final String userId;
  final String shopId;
  final String name;
  final Role role;
}

class Branch {
  const Branch({required this.id, required this.name, this.qrOrderingPaused = false});
  factory Branch.fromJson(Json j) =>
      Branch(id: j['id'] as String, name: j['name'] as String, qrOrderingPaused: j['qrOrderingPaused'] as bool? ?? false);
  final String id;
  final String name;
  final bool qrOrderingPaused;
}

/// A device's printable order code. [url] is what the QR sticker encodes.
class OrderCodeDto {
  const OrderCodeDto({required this.deviceId, required this.deviceName, required this.code, required this.url});
  factory OrderCodeDto.fromJson(Json j) => OrderCodeDto(
      deviceId: j['deviceId'] as String, deviceName: j['deviceName'] as String, code: j['code'] as String, url: j['url'] as String);
  final String deviceId;
  final String deviceName;
  final String code;
  final String url;
}

enum OrderStatus {
  pending,
  accepted,
  rejected,
  cancelled;

  static OrderStatus fromJson(Object? v) => _enum(values, v);
}

enum RejectReason {
  outOfStock,
  wrongOrder,
  duplicate,
  other;

  static RejectReason fromJson(Object? v) => _enum(values, v);
  String toJson() => name;
}

/// One product line of an order; name and price are what the player saw.
class OrderLineDto {
  const OrderLineDto({required this.productId, required this.name, required this.unitPrice, required this.quantity});

  factory OrderLineDto.fromJson(Json j) => OrderLineDto(
      productId: j['productId'] as String, name: j['name'] as String, unitPrice: _money(j['unitPrice']), quantity: j['quantity'] as int);

  final String productId;
  final String name;
  final Money unitPrice;
  final int quantity;
}

/// A QR order as the tills see it (list, push).
class OrderDto {
  const OrderDto({
    required this.id,
    required this.deviceId,
    required this.deviceName,
    required this.sessionId,
    required this.status,
    this.note,
    this.rejectReason,
    this.rejectNote,
    required this.total,
    required this.createdAtUtc,
    this.decidedAtUtc,
    required this.lines,
  });

  factory OrderDto.fromJson(Json j) => OrderDto(
        id: j['id'] as String,
        deviceId: j['deviceId'] as String,
        deviceName: j['deviceName'] as String,
        sessionId: j['sessionId'] as String,
        status: OrderStatus.fromJson(j['status']),
        note: j['note'] as String?,
        rejectReason: j['rejectReason'] == null ? null : RejectReason.fromJson(j['rejectReason']),
        rejectNote: j['rejectNote'] as String?,
        total: _money(j['total']),
        createdAtUtc: _utc(j['createdAtUtc']),
        decidedAtUtc: _utcOrNull(j['decidedAtUtc']),
        lines: _list(j['lines'], OrderLineDto.fromJson),
      );

  final String id;
  final String deviceId;
  final String deviceName;
  final String sessionId;
  final OrderStatus status;
  final String? note;
  final RejectReason? rejectReason;
  final String? rejectNote;
  final Money total;
  final DateTime createdAtUtc;
  final DateTime? decidedAtUtc;
  final List<OrderLineDto> lines;
}

class Staff {
  const Staff({required this.id, required this.name, required this.phone, required this.role, required this.monthlySalary, required this.isActive});

  factory Staff.fromJson(Json j) => Staff(
        id: j['id'] as String,
        name: j['name'] as String,
        phone: j['phone'] as String,
        role: Role.fromJson(j['role']),
        monthlySalary: _money(j['monthlySalary']),
        isActive: j['isActive'] as bool,
      );

  final String id;
  final String name;
  final String phone;
  final Role role;
  final Money monthlySalary;
  final bool isActive;
}

class Device {
  const Device({
    required this.id,
    required this.branchId,
    required this.name,
    required this.kind,
    required this.isActive,
    required this.singleRatePerHour,
    required this.multiRatePerHour,
  });

  factory Device.fromJson(Json j) => Device(
        id: j['id'] as String,
        branchId: j['branchId'] as String,
        name: j['name'] as String,
        kind: DeviceKind.fromJson(j['kind'] as String),
        isActive: j['isActive'] as bool,
        singleRatePerHour: _money(j['singleRatePerHour']),
        multiRatePerHour: _money(j['multiRatePerHour']),
      );

  final String id;
  final String branchId;
  final String name;
  final DeviceKind kind;
  final bool isActive;
  final Money singleRatePerHour;
  final Money multiRatePerHour;
}

class SessionDto {
  const SessionDto({
    required this.id,
    required this.deviceId,
    required this.branchId,
    required this.status,
    required this.mode,
    required this.controllers,
    required this.startedAtUtc,
    required this.segments,
  });

  factory SessionDto.fromJson(Json j) => SessionDto(
        id: j['id'] as String,
        deviceId: j['deviceId'] as String,
        branchId: j['branchId'] as String,
        status: SessionStatus.fromJson(j['status']),
        mode: DeviceMode.fromJson(j['mode'] as String),
        controllers: j['controllers'] as int,
        startedAtUtc: _utc(j['startedAtUtc']),
        segments: _list(j['segments'], Segment.fromJson),
      );

  final String id;
  final String deviceId;
  final String branchId;
  final SessionStatus status;
  final DeviceMode mode;
  final int controllers;
  final DateTime startedAtUtc;
  final List<Segment> segments;
}

/// The running or paused session shown on the floor (every segment, so any client can recompute the bill).
class ActiveSession {
  const ActiveSession({required this.sessionId, required this.status, required this.mode, required this.controllers, required this.segments});

  factory ActiveSession.fromJson(Json j) => ActiveSession(
        sessionId: j['sessionId'] as String,
        status: SessionStatus.fromJson(j['status']),
        mode: DeviceMode.fromJson(j['mode'] as String),
        controllers: j['controllers'] as int,
        segments: _list(j['segments'], Segment.fromJson),
      );

  final String sessionId;
  final SessionStatus status;
  final DeviceMode mode;
  final int controllers;
  final List<Segment> segments;

  /// Seconds actually played (pauses excluded) as of [nowUtc].
  Duration elapsed(DateTime nowUtc) {
    var seconds = 0;
    for (final s in segments) {
      final d = (s.endedAtUtc ?? nowUtc).difference(s.startedAtUtc).inSeconds;
      if (d > 0) seconds += d;
    }
    return Duration(seconds: seconds);
  }
}

class DeviceStateDto {
  const DeviceStateDto({required this.deviceId, required this.name, required this.kind, required this.status, this.session, this.pendingOrders = 0});

  factory DeviceStateDto.fromJson(Json j) => DeviceStateDto(
        deviceId: j['deviceId'] as String,
        name: j['name'] as String,
        kind: DeviceKind.fromJson(j['kind'] as String),
        status: DeviceStatus.fromJson(j['status']),
        session: j['session'] == null ? null : ActiveSession.fromJson(j['session'] as Json),
        pendingOrders: j['pendingOrders'] as int? ?? 0,
      );

  final String deviceId;
  final String name;
  final DeviceKind kind;
  final DeviceStatus status;
  final ActiveSession? session;
  /// Orders from the device's QR page that wait for a decision.
  final int pendingOrders;
}

class FloorDto {
  const FloorDto({required this.serverNowUtc, required this.devices});

  factory FloorDto.fromJson(Json j) =>
      FloorDto(serverNowUtc: _utc(j['serverNowUtc']), devices: _list(j['devices'], DeviceStateDto.fromJson));

  final DateTime serverNowUtc;
  final List<DeviceStateDto> devices;
}

class BillDto {
  const BillDto({required this.sessionId, required this.timeCost, required this.itemsTotal, required this.discount, required this.total, required this.serverNowUtc});

  factory BillDto.fromJson(Json j) => BillDto(
        sessionId: j['sessionId'] as String,
        timeCost: _money(j['timeCost']),
        itemsTotal: _money(j['itemsTotal']),
        discount: _money(j['discount']),
        total: _money(j['total']),
        serverNowUtc: _utc(j['serverNowUtc']),
      );

  final String sessionId;
  final Money timeCost;
  final Money itemsTotal;
  final Money discount;
  final Money total;
  final DateTime serverNowUtc;
}

class PaymentLine {
  const PaymentLine(this.method, this.amount);
  final PaymentMethod method;
  final Money amount;
  Json toJson() => {'method': method.toJson(), 'amount': amount.toJson()};
}

class ReceiptDto {
  const ReceiptDto({required this.sessionId, required this.total, required this.paid, required this.change, required this.closedAtUtc});

  factory ReceiptDto.fromJson(Json j) => ReceiptDto(
        sessionId: j['sessionId'] as String,
        total: _money(j['total']),
        paid: _money(j['paid']),
        change: _money(j['change']),
        closedAtUtc: _utc(j['closedAtUtc']),
      );

  final String sessionId;
  final Money total;
  final Money paid;
  final Money change;
  final DateTime closedAtUtc;
}

class SaleLineDto {
  const SaleLineDto({required this.productId, required this.name, required this.unitPrice, required this.quantity});

  factory SaleLineDto.fromJson(Json j) => SaleLineDto(
        productId: j['productId'] as String,
        name: j['name'] as String,
        unitPrice: _money(j['unitPrice']),
        quantity: j['quantity'] as int,
      );

  final String productId;
  final String name;
  final Money unitPrice;
  final int quantity;
}

class SaleDto {
  const SaleDto({
    required this.id,
    required this.branchId,
    required this.total,
    required this.paid,
    required this.change,
    required this.createdAtUtc,
    required this.lines,
  });

  factory SaleDto.fromJson(Json j) => SaleDto(
        id: j['id'] as String,
        branchId: j['branchId'] as String,
        total: _money(j['total']),
        paid: _money(j['paid']),
        change: _money(j['change']),
        createdAtUtc: _utc(j['createdAtUtc']),
        lines: _list(j['lines'], SaleLineDto.fromJson),
      );

  final String id;
  final String branchId;
  final Money total;
  final Money paid;
  final Money change;
  final DateTime createdAtUtc;
  final List<SaleLineDto> lines;
}

class Product {
  const Product({required this.id, required this.name, required this.price, this.category, required this.isActive});

  factory Product.fromJson(Json j) => Product(
        id: j['id'] as String,
        name: j['name'] as String,
        price: _money(j['price']),
        category: j['category'] as String?,
        isActive: j['isActive'] as bool,
      );

  final String id;
  final String name;
  final Money price;
  final String? category;
  final bool isActive;
}

class SessionItem {
  const SessionItem({required this.productId, required this.name, required this.unitPrice, required this.quantity, this.fromOrder = false});

  factory SessionItem.fromJson(Json j) => SessionItem(
        productId: j['productId'] as String,
        name: j['name'] as String,
        unitPrice: _money(j['unitPrice']),
        quantity: j['quantity'] as int,
        fromOrder: j['fromOrder'] as bool? ?? false,
      );

  final String productId;
  final String name;
  final Money unitPrice;
  final int quantity;
  /// True when the line came from an accepted QR order.
  final bool fromOrder;
}

class ShiftDto {
  const ShiftDto({
    required this.id,
    required this.branchId,
    required this.openedByUserId,
    required this.openedAtUtc,
    required this.openingCash,
    required this.expectedCash,
    this.closedAtUtc,
  });

  factory ShiftDto.fromJson(Json j) => ShiftDto(
        id: j['id'] as String,
        branchId: j['branchId'] as String,
        openedByUserId: j['openedByUserId'] as String,
        openedAtUtc: _utc(j['openedAtUtc']),
        openingCash: _money(j['openingCash']),
        expectedCash: _money(j['expectedCash']),
        closedAtUtc: _utcOrNull(j['closedAtUtc']),
      );

  final String id;
  final String branchId;
  final String openedByUserId;
  final DateTime openedAtUtc;
  final Money openingCash;
  final Money expectedCash;
  final DateTime? closedAtUtc;
}

class ShiftSummaryDto {
  const ShiftSummaryDto({
    required this.shiftId,
    required this.openingCash,
    required this.expectedCash,
    this.countedCash,
    this.difference,
    required this.paymentsByMethod,
  });

  factory ShiftSummaryDto.fromJson(Json j) => ShiftSummaryDto(
        shiftId: j['shiftId'] as String,
        openingCash: _money(j['openingCash']),
        expectedCash: _money(j['expectedCash']),
        countedCash: _moneyOrNull(j['countedCash']),
        difference: _moneyOrNull(j['difference']),
        paymentsByMethod: {
          for (final e in (j['paymentsByMethod'] as Json? ?? const {}).entries) PaymentMethod.fromJson(e.key): _money(e.value),
        },
      );

  final String shiftId;
  final Money openingCash;
  final Money expectedCash;
  /// Null while the shift is open.
  final Money? countedCash;
  /// counted − expected; null while the shift is open.
  final Money? difference;
  final Map<PaymentMethod, Money> paymentsByMethod;
}

class Attendance {
  const Attendance({required this.id, required this.userId, required this.date, required this.status, this.checkIn, this.checkOut});

  factory Attendance.fromJson(Json j) => Attendance(
        id: j['id'] as String,
        userId: j['userId'] as String,
        date: parseApiDate(j['date'] as String),
        status: AttendanceStatus.fromJson(j['status']),
        checkIn: j['checkIn'] as String?,
        checkOut: j['checkOut'] as String?,
      );

  final String id;
  final String userId;
  final DateTime date;
  final AttendanceStatus status;
  final String? checkIn;
  final String? checkOut;
}

class Advance {
  const Advance({required this.id, required this.userId, required this.amount, this.note, required this.date, this.shiftId});

  factory Advance.fromJson(Json j) => Advance(
        id: j['id'] as String,
        userId: j['userId'] as String,
        amount: _money(j['amount']),
        note: j['note'] as String?,
        date: parseApiDate(j['date'] as String),
        shiftId: j['shiftId'] as String?,
      );

  final String id;
  final String userId;
  final Money amount;
  final String? note;
  final DateTime date;
  final String? shiftId;
}

class Payroll {
  const Payroll({
    required this.month,
    required this.monthlySalary,
    required this.absentDays,
    required this.dailyRate,
    required this.absenceDeduction,
    required this.advancesTotal,
    required this.remaining,
    required this.attendance,
    required this.advances,
  });

  factory Payroll.fromJson(Json j) => Payroll(
        month: j['month'] as String,
        monthlySalary: _money(j['monthlySalary']),
        absentDays: j['absentDays'] as int,
        dailyRate: _money(j['dailyRate']),
        absenceDeduction: _money(j['absenceDeduction']),
        advancesTotal: _money(j['advancesTotal']),
        remaining: _money(j['remaining']),
        attendance: _list(j['attendance'], Attendance.fromJson),
        advances: _list(j['advances'], Advance.fromJson),
      );

  final String month;
  final Money monthlySalary;
  final int absentDays;
  final Money dailyRate;
  final Money absenceDeduction;
  final Money advancesTotal;
  final Money remaining;
  final List<Attendance> attendance;
  final List<Advance> advances;
}

class RevenueRow {
  const RevenueRow({required this.key, required this.total, required this.sessions, required this.sales});
  factory RevenueRow.fromJson(Json j) =>
      RevenueRow(key: j['key'] as String, total: _money(j['total']), sessions: j['sessions'] as int, sales: j['sales'] as int);
  final String key;
  final Money total;
  final int sessions;
  final int sales;
}

class RevenueReport {
  const RevenueReport({required this.rows, required this.grandTotal});
  factory RevenueReport.fromJson(Json j) =>
      RevenueReport(rows: _list(j['rows'], RevenueRow.fromJson), grandTotal: _money(j['grandTotal']));
  final List<RevenueRow> rows;
  final Money grandTotal;
}

class VoidItemDto {
  const VoidItemDto({required this.name, required this.quantity});
  factory VoidItemDto.fromJson(Json j) => VoidItemDto(name: j['name'] as String, quantity: j['quantity'] as int);
  final String name;
  final int quantity;
}

enum VoidKind { removedItem, rejectedOrder }

class VoidRow {
  const VoidRow({
    required this.kind,
    required this.at,
    required this.deviceName,
    required this.byUserName,
    required this.items,
    required this.value,
    this.reason,
    this.note,
  });
  factory VoidRow.fromJson(Json j) => VoidRow(
        kind: VoidKind.values.firstWhere((k) => k.name == j['kind'] as String),
        at: _utc(j['atUtc']),
        deviceName: j['deviceName'] as String,
        byUserName: j['byUserName'] as String,
        items: _list(j['items'], VoidItemDto.fromJson),
        value: _money(j['value']),
        reason: j['reason'] as String?,
        note: j['note'] as String?,
      );
  final VoidKind kind;
  final DateTime at;
  final String deviceName;
  final String byUserName;
  final List<VoidItemDto> items;
  final Money value;
  final String? reason;
  final String? note;
}

class VoidsReport {
  const VoidsReport({required this.rows, required this.removedUnits, required this.removedValue, required this.rejectedOrders});
  factory VoidsReport.fromJson(Json j) => VoidsReport(
        rows: _list(j['rows'], VoidRow.fromJson),
        removedUnits: j['removedUnits'] as int,
        removedValue: _money(j['removedValue']),
        rejectedOrders: j['rejectedOrders'] as int,
      );
  final List<VoidRow> rows;
  final int removedUnits;
  final Money removedValue;
  final int rejectedOrders;
}

/// A till action the owner should look at. [detail] is the refusal code of a rejected one.
class FlagRow {
  const FlagRow({required this.atUtc, required this.type, required this.userName, required this.rejected, required this.flags, this.detail});

  factory FlagRow.fromJson(Json j) => FlagRow(
        atUtc: _utc(j['atUtc']),
        type: j['type'] as String,
        userName: j['userName'] as String,
        rejected: j['outcome'] == 'rejected',
        flags: [for (final f in j['flags'] as List<dynamic>) f as String],
        detail: j['detail'] as String?,
      );

  final DateTime atUtc;
  final String type;
  final String userName;
  final bool rejected;
  final List<String> flags;
  final String? detail;
}
