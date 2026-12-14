using GameLounge.Api.Features.Floor;
using GameLounge.Api.Features.Orders;
using GameLounge.Api.Features.Shifts;

namespace GameLounge.Api.Realtime;

public interface IFloorNotifier
{
    Task DeviceChanged(Guid shopId, Guid branchId, DeviceStateDto state);
    /// <summary><paramref name="shift"/> is null when the branch has no open shift any more.</summary>
    Task ShiftChanged(Guid shopId, Guid branchId, ShiftSummaryDto? shift);
    /// <summary>A player sent a new order to the branch.</summary>
    Task OrderPlaced(Guid shopId, Guid branchId, OrderDto order);
    /// <summary>An order left the pending state (cancelled by the player, accepted or rejected by staff).</summary>
    Task OrderUpdated(Guid shopId, Guid branchId, OrderDto order);
}
