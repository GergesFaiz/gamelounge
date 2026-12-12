using GameLounge.Api.Data;
using GameLounge.Api.Tenancy;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Realtime;

/// <summary>Live floor updates. Clients join one branch group of their own shop.</summary>
[Authorize]
public sealed class FloorHub(AppDbContext db) : Hub
{
    public const string Path = "/hubs/floor";

    public static string Group(Guid shopId, Guid branchId) => $"shop:{shopId}:branch:{branchId}";

    public async Task JoinBranch(Guid branchId)
    {
        // Check the shop claim explicitly: the tenant filter relies on HttpContext, which hub invocations may not carry.
        if (!Guid.TryParse(Context.User?.FindFirst(TenantContext.ShopClaim)?.Value, out var shopId)
            || !await db.Branches.IgnoreQueryFilters().AnyAsync(b => b.Id == branchId && b.ShopId == shopId))
            throw new HubException("Branch not found.");
        await Groups.AddToGroupAsync(Context.ConnectionId, Group(shopId, branchId));
    }

    public async Task LeaveBranch(Guid branchId)
    {
        if (Guid.TryParse(Context.User?.FindFirst(TenantContext.ShopClaim)?.Value, out var shopId))
            await Groups.RemoveFromGroupAsync(Context.ConnectionId, Group(shopId, branchId));
    }
}
