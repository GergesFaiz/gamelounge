using GameLounge.Domain.Drawer;

namespace GameLounge.Api.Data.Entities;

/// <summary>Money applied to a session's bill or a counter sale (exactly one owner). Cash is stored net of change given back.</summary>
public class Payment : TenantEntity
{
    public Guid? SessionId { get; set; }
    public Guid? SaleId { get; set; }
    public Guid ShiftId { get; set; }
    public PaymentMethod Method { get; set; }
    public decimal Amount { get; set; }
    public DateTimeOffset CreatedAtUtc { get; set; }
}
