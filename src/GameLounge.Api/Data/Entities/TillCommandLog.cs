namespace GameLounge.Api.Data.Entities;

/// <summary>Every command a till sent, once. The id is the till's, so a resend finds it and applies nothing.</summary>
public class TillCommandLog : TenantEntity
{
    public Guid BranchId { get; set; }
    public required string Type { get; set; }
    /// <summary>When it happened at the till (never later than the server's time).</summary>
    public DateTimeOffset AtUtc { get; set; }
    public DateTimeOffset ReceivedAtUtc { get; set; }
    public Guid ByUserId { get; set; }
    public Guid SentByUserId { get; set; }
    public required string Outcome { get; set; }
    public string? Code { get; set; }
    public string? Detail { get; set; }
    /// <summary>Comma-separated; empty when nothing was odd.</summary>
    public string Flags { get; set; } = "";
}
