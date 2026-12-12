namespace GameLounge.Api.Data.Entities;

public enum AttendanceStatus { Present, Absent }

public class AttendanceRecord : TenantEntity
{
    public Guid UserId { get; set; }
    /// <summary>The shop-local calendar date.</summary>
    public DateOnly Date { get; set; }
    public AttendanceStatus Status { get; set; }
    public TimeOnly? CheckIn { get; set; }
    public TimeOnly? CheckOut { get; set; }
    public Guid RecordedByUserId { get; set; }
}

public class Advance : TenantEntity
{
    public Guid UserId { get; set; }
    public decimal Amount { get; set; }
    public string? Note { get; set; }
    /// <summary>Shop-local date the advance was given; payroll groups by it.</summary>
    public DateOnly Date { get; set; }
    public DateTimeOffset CreatedAtUtc { get; set; }
    public Guid CreatedByUserId { get; set; }
    /// <summary>Set when the cash came out of a shift's drawer.</summary>
    public Guid? ShiftId { get; set; }
}
