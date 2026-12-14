using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Features.Sessions;
using GameLounge.Api.Features.Shifts;
using GameLounge.Api.Realtime;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Floor;

public enum DeviceStatus { Available, Running, Paused, Disabled }

public sealed record DeviceStateDto(Guid DeviceId, string Name, string Kind, string Status, ActiveSessionDto? Session, int PendingOrders);
public sealed record FloorDto(DateTimeOffset ServerNowUtc, IReadOnlyList<DeviceStateDto> Devices);

public static class FloorService
{
    public static DeviceStateDto ToState(Device d, Session? active, int pendingOrders)
    {
        var status = active?.Status switch
        {
            SessionStatus.Running => DeviceStatus.Running,
            SessionStatus.Paused => DeviceStatus.Paused,
            _ => d.IsActive ? DeviceStatus.Available : DeviceStatus.Disabled,
        };
        return new DeviceStateDto(d.Id, d.Name, d.Kind.ToString(), status.ToString(),
            active is null ? null : SessionService.ToActiveDto(active), pendingOrders);
    }

    public static async Task<FloorDto> SnapshotAsync(AppDbContext db, Guid branchId)
    {
        var devices = await db.Devices.Where(d => d.BranchId == branchId).OrderBy(d => d.Name).ToListAsync();
        var active = await db.Sessions.Include(s => s.Segments)
            .Where(s => s.BranchId == branchId && s.Status != SessionStatus.Closed)
            .ToDictionaryAsync(s => s.DeviceId);
        // Pending orders count against the session's current device, so a moved session takes its badge along.
        var pending = await db.Orders.Where(o => o.BranchId == branchId && o.Status == OrderStatus.Pending)
            .GroupBy(o => o.SessionId).Select(g => new { SessionId = g.Key, Count = g.Count() })
            .ToDictionaryAsync(x => x.SessionId, x => x.Count);
        return new FloorDto(db.Clock.GetUtcNow(), devices.Select(d =>
        {
            var session = active.GetValueOrDefault(d.Id);
            return ToState(d, session, session is null ? 0 : pending.GetValueOrDefault(session.Id));
        }).ToList());
    }

    /// <summary>Re-reads the devices' current state and pushes it to the branch group.</summary>
    public static async Task PublishDevicesAsync(AppDbContext db, IFloorNotifier notifier, params Guid[] deviceIds)
    {
        foreach (var id in deviceIds.Distinct())
        {
            var d = await db.Devices.AsNoTracking().SingleOrDefaultAsync(x => x.Id == id);
            if (d is null) continue;
            var active = await db.Sessions.AsNoTracking().Include(s => s.Segments)
                .SingleOrDefaultAsync(s => s.DeviceId == id && s.Status != SessionStatus.Closed);
            var pending = active is null ? 0
                : await db.Orders.CountAsync(o => o.SessionId == active.Id && o.Status == OrderStatus.Pending);
            await notifier.DeviceChanged(d.ShopId, d.BranchId, ToState(d, active, pending));
        }
    }

    /// <summary>Pushes the branch's open-shift summary, or null when no shift is open.</summary>
    public static async Task PublishShiftAsync(AppDbContext db, IFloorNotifier notifier, Guid branchId)
    {
        var branch = await db.Branches.AsNoTracking().SingleOrDefaultAsync(b => b.Id == branchId);
        if (branch is null) return;
        var open = await ShiftService.OpenShiftAsync(db, branchId);
        await notifier.ShiftChanged(branch.ShopId, branchId, open is null ? null : await ShiftService.SummaryAsync(db, open));
    }
}
