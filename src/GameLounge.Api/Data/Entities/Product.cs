namespace GameLounge.Api.Data.Entities;

public class Product : TenantEntity
{
    public required string Name { get; set; }
    public decimal Price { get; set; }
    public string? Category { get; set; }
    public bool IsActive { get; set; } = true;
}

/// <summary>A product line on a session. Name and price are snapshots taken when first added.</summary>
public class SessionItem : TenantEntity
{
    public Guid SessionId { get; set; }
    public Guid ProductId { get; set; }
    public required string Name { get; set; }
    public decimal UnitPrice { get; set; }
    public int Quantity { get; set; }

    /// <summary>True when the line came from an accepted QR order; kept apart from counter lines of the same product.</summary>
    public bool FromOrder { get; set; }
}
