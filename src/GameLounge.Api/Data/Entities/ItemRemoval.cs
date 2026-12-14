namespace GameLounge.Api.Data.Entities;

/// <summary>A product line slice taken off a session's bill. A removal spanning two price lines writes two rows.</summary>
public class ItemRemoval : TenantEntity
{
    public Guid SessionId { get; set; }
    public Guid DeviceId { get; set; }
    public Guid ProductId { get; set; }
    public required string Name { get; set; }
    public decimal UnitPrice { get; set; }
    public int Quantity { get; set; }
    public Guid RemovedByUserId { get; set; }
    public DateTimeOffset AtUtc { get; set; }
}
