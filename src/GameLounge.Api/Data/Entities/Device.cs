namespace GameLounge.Api.Data.Entities;

public enum DeviceKind
{
    Ps3,
    Ps4,
    Ps5,
    Pc,
    Billiard,
    Room,
}

public class Device : TenantEntity
{
    public Guid BranchId { get; set; }
    public required string Name { get; set; }
    public DeviceKind Kind { get; set; }
    public bool IsActive { get; set; } = true;
    public decimal SingleRatePerHour { get; set; }
    public decimal MultiRatePerHour { get; set; }

    /// <summary>Printed on the device's QR sticker; stored as is so owners can reprint without rotating.</summary>
    public string? OrderCode { get; set; }
    public DateTimeOffset? OrderCodeCreatedAtUtc { get; set; }
}
