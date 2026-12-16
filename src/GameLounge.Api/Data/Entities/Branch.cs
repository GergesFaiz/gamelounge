namespace GameLounge.Api.Data.Entities;

public class Branch : TenantEntity
{
    public required string Name { get; set; }
    public bool QrOrderingPaused { get; set; }

    /// <summary>Last heartbeat from the branch's till; null until one has ever connected.</summary>
    public DateTimeOffset? TillSeenAtUtc { get; set; }
}
