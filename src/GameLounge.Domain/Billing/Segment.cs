namespace GameLounge.Domain.Billing;

public enum DeviceMode
{
    Single,
    Multi,
}

/// <summary>A continuous stretch of play on one device in one mode, priced at a snapshot rate.</summary>
public sealed record Segment(
    Guid DeviceId,
    DeviceMode Mode,
    decimal RatePerHour,
    DateTimeOffset StartedAtUtc,
    DateTimeOffset? EndedAtUtc);
