namespace GameLounge.Api.Tests.Support;

public sealed record DeviceDto(Guid Id, Guid BranchId, string Name, string Kind, bool IsActive, decimal SingleRatePerHour, decimal MultiRatePerHour);
