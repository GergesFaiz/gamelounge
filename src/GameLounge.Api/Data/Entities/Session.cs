using GameLounge.Domain.Billing;

namespace GameLounge.Api.Data.Entities;

public enum SessionStatus
{
    Running,
    Paused,
    Closed,
}

public class Session : TenantEntity
{
    public Guid BranchId { get; set; }
    public Guid DeviceId { get; set; }
    public SessionStatus Status { get; set; }
    public DeviceMode Mode { get; set; }
    public int Controllers { get; set; }
    public Guid StartedByUserId { get; set; }
    public DateTimeOffset StartedAtUtc { get; set; }
    public DateTimeOffset? ClosedAtUtc { get; set; }
    public Guid? ClosedByUserId { get; set; }
    public Guid? ShiftId { get; set; }
    public decimal Discount { get; set; }
    public decimal? TotalAtClose { get; set; }
    public List<SessionSegment> Segments { get; set; } = [];

    /// <summary>PostgreSQL xmin; makes concurrent writes to one session fail instead of both succeeding.</summary>
    public uint Version { get; set; }
}

public class SessionSegment : TenantEntity
{
    public Guid SessionId { get; set; }
    public Guid DeviceId { get; set; }
    public DeviceMode Mode { get; set; }
    public decimal RatePerHour { get; set; }
    public DateTimeOffset StartedAtUtc { get; set; }
    public DateTimeOffset? EndedAtUtc { get; set; }
}
