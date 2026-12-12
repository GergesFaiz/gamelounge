namespace GameLounge.Domain.Billing;

public static class BillingCalculator
{
    /// <summary>
    /// Time cost in whole EGP: ceil(Σ rate × seconds / 3600), and 0 only when no time elapsed.
    /// An open segment is measured up to <paramref name="nowUtc"/>; negative durations count as 0.
    /// </summary>
    public static decimal TimeCost(IReadOnlyList<Segment> segments, DateTimeOffset nowUtc)
    {
        long totalSeconds = 0;
        decimal raw = 0m;

        foreach (var s in segments)
        {
            var end = s.EndedAtUtc ?? nowUtc;
            var seconds = Math.Max(0L, (long)(end - s.StartedAtUtc).TotalSeconds);
            totalSeconds += seconds;
            raw += s.RatePerHour * seconds / 3600m;
        }

        return totalSeconds == 0 ? 0m : Math.Ceiling(raw);
    }
}
