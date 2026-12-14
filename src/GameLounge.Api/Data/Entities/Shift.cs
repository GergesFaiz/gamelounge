using GameLounge.Domain.Drawer;

namespace GameLounge.Api.Data.Entities;

public class Shift : TenantEntity
{
    public Guid BranchId { get; set; }
    public Guid OpenedByUserId { get; set; }
    public DateTimeOffset OpenedAtUtc { get; set; }
    public decimal OpeningCash { get; set; }
    public DateTimeOffset? ClosedAtUtc { get; set; }
    public Guid? ClosedByUserId { get; set; }
    public decimal? CountedCash { get; set; }
    public decimal? ExpectedCashAtClose { get; set; }
}

public class DrawerEntryRow : TenantEntity
{
    public Guid ShiftId { get; set; }
    public DrawerEntryKind Kind { get; set; }
    public decimal Amount { get; set; }
    public string? Note { get; set; }
    public Guid CreatedByUserId { get; set; }
    public DateTimeOffset CreatedAtUtc { get; set; }
    public Guid? SessionId { get; set; }
    public Guid? SaleId { get; set; }
}
