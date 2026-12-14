using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Orders;

public sealed record OrderLineDto(Guid ProductId, string Name, decimal UnitPrice, int Quantity);

/// <summary>An order as staff see it: what the tills receive by push and what the order list returns.</summary>
public sealed record OrderDto(
    Guid Id, Guid DeviceId, string DeviceName, Guid SessionId, string Status, string? Note, string? RejectReason, string? RejectNote,
    decimal Total, DateTimeOffset CreatedAtUtc, DateTimeOffset? DecidedAtUtc, OrderLineDto[] Lines);

public static class OrderService
{
    /// <summary>The staff view names the session's current device (<paramref name="deviceId"/>), which differs from the placing one after a move.</summary>
    public static OrderDto ToDto(Order o, string deviceName, Guid? deviceId = null) => new(
        o.Id, deviceId ?? o.DeviceId, deviceName, o.SessionId, o.Status.ToString(), o.Note, o.RejectReason, o.RejectNote,
        Total(o), o.CreatedAtUtc, o.DecidedAtUtc,
        o.Lines.OrderBy(l => l.Name, StringComparer.Ordinal).ThenBy(l => l.UnitPrice)
            .Select(l => new OrderLineDto(l.ProductId, l.Name, l.UnitPrice, l.Quantity)).ToArray());

    /// <summary>The device the order's session is on now (the placing device if the session is gone).</summary>
    public static async Task<(Guid Id, string Name)> CurrentDeviceAsync(AppDbContext db, Order o)
    {
        var current = await (from s in db.Sessions
                             join d in db.Devices on s.DeviceId equals d.Id
                             where s.Id == o.SessionId
                             select new { d.Id, d.Name }).SingleOrDefaultAsync();
        if (current is not null) return (current.Id, current.Name);
        var placing = await db.Devices.Where(d => d.Id == o.DeviceId).Select(d => d.Name).SingleOrDefaultAsync();
        return (o.DeviceId, placing ?? "");
    }

    public static async Task<OrderDto> ToStaffDtoAsync(AppDbContext db, Order o)
    {
        var (id, name) = await CurrentDeviceAsync(db, o);
        return ToDto(o, name, id);
    }

    public static decimal Total(Order o) => o.Lines.Sum(l => l.UnitPrice * l.Quantity);
}
