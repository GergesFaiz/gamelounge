using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Reports;

public sealed record VoidItemDto(string Name, int Quantity);
public sealed record VoidRow(string Kind, DateTimeOffset AtUtc, string DeviceName, string ByUserName, IReadOnlyList<VoidItemDto> Items,
    decimal Value, string? Reason, string? Note);
public sealed record VoidsReport(IReadOnlyList<VoidRow> Rows, int RemovedUnits, decimal RemovedValue, int RejectedOrders);

/// <summary>Every item taken off a bill and every order the staff rejected, in a UTC range.</summary>
public static class VoidsReportBuilder
{
    public const string RemovedItem = "removedItem";
    public const string RejectedOrder = "rejectedOrder";

    public static async Task<VoidsReport> BuildAsync(AppDbContext db, DateTimeOffset startUtc, DateTimeOffset endUtc)
    {
        var removals = await db.ItemRemovals.Where(r => r.AtUtc >= startUtc && r.AtUtc < endUtc).ToListAsync();
        var orders = await db.Orders.Include(o => o.Lines)
            .Where(o => o.Status == OrderStatus.Rejected && o.DecidedAtUtc >= startUtc && o.DecidedAtUtc < endUtc).ToListAsync();

        var userIds = removals.Select(r => r.RemovedByUserId).Concat(orders.Where(o => o.DecidedByUserId != null).Select(o => o.DecidedByUserId!.Value)).Distinct().ToList();
        var users = await db.Users.Where(u => userIds.Contains(u.Id)).ToDictionaryAsync(u => u.Id, u => u.Name);
        var sessionIds = orders.Select(o => o.SessionId).Distinct().ToList();
        var sessionDevices = await db.Sessions.Where(s => sessionIds.Contains(s.Id)).ToDictionaryAsync(s => s.Id, s => s.DeviceId);
        var deviceIds = removals.Select(r => r.DeviceId).Concat(orders.Select(o => sessionDevices.GetValueOrDefault(o.SessionId, o.DeviceId))).Distinct().ToList();
        var devices = await db.Devices.Where(d => deviceIds.Contains(d.Id)).ToDictionaryAsync(d => d.Id, d => d.Name);

        string UserName(Guid? id) => id is { } k && users.TryGetValue(k, out var n) ? n : "";
        string DeviceName(Guid id) => devices.GetValueOrDefault(id, "");

        var rows = removals.Select(r => new VoidRow(RemovedItem, r.AtUtc, DeviceName(r.DeviceId), UserName(r.RemovedByUserId),
                [new VoidItemDto(r.Name, r.Quantity)], r.UnitPrice * r.Quantity, null, null))
            .Concat(orders.Select(o => new VoidRow(RejectedOrder, o.DecidedAtUtc!.Value,
                DeviceName(sessionDevices.GetValueOrDefault(o.SessionId, o.DeviceId)), UserName(o.DecidedByUserId),
                o.Lines.Select(l => new VoidItemDto(l.Name, l.Quantity)).ToList(), o.Lines.Sum(l => l.UnitPrice * l.Quantity), o.RejectReason, o.RejectNote)))
            .OrderByDescending(r => r.AtUtc).ToList();
        return new VoidsReport(rows, removals.Sum(r => r.Quantity), removals.Sum(r => r.UnitPrice * r.Quantity), orders.Count);
    }
}
