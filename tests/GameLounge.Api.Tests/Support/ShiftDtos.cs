namespace GameLounge.Api.Tests.Support;

public sealed record ShiftDto(Guid Id, Guid BranchId, Guid OpenedByUserId, DateTimeOffset OpenedAtUtc, decimal OpeningCash, decimal ExpectedCash, DateTimeOffset? ClosedAtUtc);
public sealed record ShiftSummaryDto(Guid ShiftId, decimal OpeningCash, decimal ExpectedCash, decimal? CountedCash, decimal? Difference, Dictionary<string, decimal> PaymentsByMethod);
