using GameLounge.Api.Features.Floor;
using GameLounge.Api.Features.Shifts;

namespace GameLounge.Api.Realtime;

public interface IFloorNotifier
{
    Task DeviceChanged(Guid shopId, Guid branchId, DeviceStateDto state);
    /// <summary><paramref name="shift"/> is null when the branch has no open shift any more.</summary>
    Task ShiftChanged(Guid shopId, Guid branchId, ShiftSummaryDto? shift);
}
