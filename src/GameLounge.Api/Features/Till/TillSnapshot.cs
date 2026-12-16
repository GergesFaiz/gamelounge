using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Features.Floor;
using GameLounge.Api.Features.Orders;
using GameLounge.Api.Features.Products;
using GameLounge.Api.Features.Shifts;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Till;

public sealed record DeviceRatesDto(Guid DeviceId, decimal Single, decimal Multi);
public sealed record TillSessionDto(Guid SessionId, SessionItemDto[] Items);

/// <summary>Everything a till needs to keep working with no server.</summary>
public sealed record TillSnapshotDto(
    DateTimeOffset ServerNowUtc, IReadOnlyList<DeviceStateDto> Devices, DeviceRatesDto[] Rates, ProductDto[] Products,
    ShiftDto? Shift, Dictionary<string, decimal> Payments, TillSessionDto[] Sessions, OrderDto[] Orders);

public static class TillSnapshotService
{
    public static async Task<TillSnapshotDto> BuildAsync(AppDbContext db, Guid branchId)
    {
        var floor = await FloorService.SnapshotAsync(db, branchId);
        var rates = await db.Devices.Where(d => d.BranchId == branchId)
            .Select(d => new DeviceRatesDto(d.Id, d.SingleRatePerHour, d.MultiRatePerHour)).ToArrayAsync();
        var products = await db.Products.Where(p => p.IsActive).OrderBy(p => p.Category).ThenBy(p => p.Name)
            .Select(p => new ProductDto(p.Id, p.Name, p.Price, p.Category, p.IsActive)).ToArrayAsync();
        var shift = await ShiftService.OpenShiftAsync(db, branchId);

        var sessions = await db.Sessions.Where(s => s.BranchId == branchId && s.Status != SessionStatus.Closed)
            .Select(s => new { s.Id, s.DeviceId }).ToListAsync();
        var sessionIds = sessions.Select(s => s.Id).ToList();
        var items = (await db.SessionItems.Where(i => sessionIds.Contains(i.SessionId)).ToListAsync())
            .ToLookup(i => i.SessionId);
        var orders = await db.Orders.Include(o => o.Lines)
            .Where(o => o.BranchId == branchId && o.Status == OrderStatus.Pending)
            .OrderBy(o => o.CreatedAtUtc).ThenBy(o => o.Id).ToListAsync();
        var names = floor.Devices.ToDictionary(d => d.DeviceId, d => d.Name);
        var sessionDevice = sessions.ToDictionary(s => s.Id, s => s.DeviceId);

        return new TillSnapshotDto(
            floor.ServerNowUtc, floor.Devices, rates, products,
            shift is null ? null : await ShiftService.ToDtoAsync(db, shift),
            shift is null ? [] : await ShiftService.PaymentsByMethodAsync(db, shift),
            sessions.Select(s => new TillSessionDto(s.Id, items[s.Id]
                .OrderBy(i => i.Name, StringComparer.Ordinal).ThenBy(i => i.UnitPrice)
                .Select(ProductEndpoints.ToDto).ToArray())).ToArray(),
            orders.Select(o =>
            {
                var deviceId = sessionDevice.GetValueOrDefault(o.SessionId, o.DeviceId);
                return OrderService.ToDto(o, names.GetValueOrDefault(deviceId, ""), deviceId);
            }).ToArray());
    }
}
