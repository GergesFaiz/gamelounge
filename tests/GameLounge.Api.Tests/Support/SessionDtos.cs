namespace GameLounge.Api.Tests.Support;

public sealed record SegmentDto(Guid DeviceId, string Mode, decimal RatePerHour, DateTimeOffset StartedAtUtc, DateTimeOffset? EndedAtUtc);
public sealed record SessionDto(Guid Id, Guid DeviceId, Guid BranchId, string Status, string Mode, int Controllers, DateTimeOffset StartedAtUtc, SegmentDto[] Segments);
public sealed record BillDto(Guid SessionId, decimal TimeCost, decimal ItemsTotal, decimal Discount, decimal Total, DateTimeOffset ServerNowUtc);
