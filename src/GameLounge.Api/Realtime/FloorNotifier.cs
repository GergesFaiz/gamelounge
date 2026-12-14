using GameLounge.Api.Features.Floor;
using GameLounge.Api.Features.Orders;
using GameLounge.Api.Features.Shifts;
using Microsoft.AspNetCore.SignalR;

namespace GameLounge.Api.Realtime;

/// <summary>Pushes to the branch group. A failed push is logged, never surfaced: the write already committed.</summary>
public sealed class FloorNotifier(IHubContext<FloorHub> hub, ILogger<FloorNotifier> log) : IFloorNotifier
{
    public Task DeviceChanged(Guid shopId, Guid branchId, DeviceStateDto state) =>
        Send(shopId, branchId, "DeviceStateChanged", state);

    public Task ShiftChanged(Guid shopId, Guid branchId, ShiftSummaryDto? shift) =>
        Send(shopId, branchId, "ShiftChanged", shift);

    public Task OrderPlaced(Guid shopId, Guid branchId, OrderDto order) =>
        Send(shopId, branchId, "OrderPlaced", order);

    public Task OrderUpdated(Guid shopId, Guid branchId, OrderDto order) =>
        Send(shopId, branchId, "OrderUpdated", order);

    private async Task Send(Guid shopId, Guid branchId, string method, object? payload)
    {
        try { await hub.Clients.Group(FloorHub.Group(shopId, branchId)).SendAsync(method, payload); }
        catch (Exception e) { log.LogWarning(e, "Floor push {Method} to branch {BranchId} failed", method, branchId); }
    }
}
