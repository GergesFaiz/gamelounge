namespace GameLounge.Api.Data.Entities;

/// <summary>Base for every row that belongs to one shop. Filtered and stamped by <see cref="AppDbContext"/>.</summary>
public abstract class TenantEntity
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public Guid ShopId { get; set; }
}
