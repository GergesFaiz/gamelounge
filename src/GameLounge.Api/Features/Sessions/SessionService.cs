using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Domain.Billing;

namespace GameLounge.Api.Features.Sessions;

public sealed record SegmentDto(Guid DeviceId, string Mode, decimal RatePerHour, DateTimeOffset StartedAtUtc, DateTimeOffset? EndedAtUtc);
public sealed record SessionDto(Guid Id, Guid DeviceId, Guid BranchId, string Status, string Mode, int Controllers, DateTimeOffset StartedAtUtc, SegmentDto[] Segments);
public sealed record ActiveSessionDto(Guid SessionId, string Status, string Mode, int Controllers, SegmentDto[] Segments);
public sealed record BillDto(Guid SessionId, decimal TimeCost, decimal ItemsTotal, decimal Discount, decimal Total, DateTimeOffset ServerNowUtc);

/// <summary>Segment bookkeeping and mapping shared by session endpoints, checkout and the floor.</summary>
public static class SessionService
{
    /// <summary>A zero rate would bill nothing for any amount of play, so sessions refuse it.</summary>
    public const string UnpricedMessage = "Set this device's rate for this mode first.";

    public const int MaxControllers = 8;

    public static decimal RateFor(Device device, DeviceMode mode) =>
        mode == DeviceMode.Multi ? device.MultiRatePerHour : device.SingleRatePerHour;

    public static SessionSegment? OpenSegment(Session s) => s.Segments.SingleOrDefault(x => x.EndedAtUtc is null);

    public static void CloseOpenSegment(Session s, DateTimeOffset now)
    {
        if (OpenSegment(s) is { } open) open.EndedAtUtc = now;
    }

    /// <summary>Opens a segment. Added to the context explicitly: its pre-set Guid key would otherwise make EF treat it as an existing row.</summary>
    public static SessionSegment AddSegment(AppDbContext db, Session s, Guid deviceId, decimal rate, DateTimeOffset now)
    {
        var seg = new SessionSegment
        {
            ShopId = s.ShopId,
            SessionId = s.Id,
            DeviceId = deviceId,
            Mode = s.Mode,
            RatePerHour = rate,
            StartedAtUtc = now,
        };
        s.Segments.Add(seg);
        db.SessionSegments.Add(seg);
        return seg;
    }

    /// <summary>Bill as of <paramref name="now"/>; a closed session is measured to its close time.</summary>
    public static BillDto ComputeBill(Session s, IEnumerable<SessionItem> items, decimal discount, DateTimeOffset now)
    {
        var time = TimeCost(s, s.ClosedAtUtc ?? now);
        var itemsTotal = items.Sum(i => i.UnitPrice * i.Quantity);
        return new BillDto(s.Id, time, itemsTotal, discount, time + itemsTotal - discount, now);
    }

    public static decimal TimeCost(Session s, DateTimeOffset now) =>
        BillingCalculator.TimeCost(s.Segments.Select(ToDomain).ToList(), now);

    private static Segment ToDomain(SessionSegment x) => new(x.DeviceId, x.Mode, x.RatePerHour, x.StartedAtUtc, x.EndedAtUtc);

    private static SegmentDto[] Segments(Session s) =>
        s.Segments.OrderBy(x => x.StartedAtUtc)
            .Select(x => new SegmentDto(x.DeviceId, x.Mode.ToString(), x.RatePerHour, x.StartedAtUtc, x.EndedAtUtc))
            .ToArray();

    public static SessionDto ToDto(Session s) =>
        new(s.Id, s.DeviceId, s.BranchId, s.Status.ToString(), s.Mode.ToString(), s.Controllers, s.StartedAtUtc, Segments(s));

    public static ActiveSessionDto ToActiveDto(Session s) =>
        new(s.Id, s.Status.ToString(), s.Mode.ToString(), s.Controllers, Segments(s));
}
