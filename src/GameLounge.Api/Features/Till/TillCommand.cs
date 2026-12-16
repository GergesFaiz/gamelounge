using GameLounge.Api.Features.Payments;

namespace GameLounge.Api.Features.Till;

public sealed record TillLine(Guid ProductId, int Quantity, decimal? UnitPrice = null);

/// <summary>One thing the cashier did. <c>Type</c> says which of the optional fields it uses.</summary>
/// <param name="Live">Set on a first, immediate send: what the till has not yet shown as done may still be refused.</param>
public sealed record TillCommand(
    Guid Id, string Type, DateTimeOffset AtUtc, Guid ByUserId, bool ClockSuspect = false, bool Live = false,
    Guid? SessionId = null, Guid? DeviceId = null, Guid? OrderId = null, Guid? SaleId = null, Guid? ShiftId = null, Guid? ProductId = null,
    string? Mode = null, int? Controllers = null, int? Quantity = null, decimal? UnitPrice = null, decimal? RatePerHour = null,
    decimal? Amount = null, string? Note = null, string? Reason = null, decimal? Discount = null, decimal? Total = null,
    TillLine[]? Lines = null, PaymentLine[]? Payments = null);

/// <param name="Outcome">applied, duplicate (applied before) or rejected.</param>
public sealed record CommandResult(Guid Id, string Outcome, string? Code, string? Detail);

public sealed record TillCommandsRequest(TillCommand[] Commands);
public sealed record TillCommandsResponse(CommandResult[] Results, TillSnapshotDto Snapshot);
