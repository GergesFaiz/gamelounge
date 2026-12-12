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
    public List<SessionSegment> Segments { get; set; } = [];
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
