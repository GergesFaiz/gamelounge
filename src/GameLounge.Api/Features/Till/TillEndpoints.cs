using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Http;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Till;

public static class TillEndpoints
{
    public static void MapTillEndpoints(this IEndpointRouteBuilder app) =>
        app.MapGet("/api/v1/branches/{branchId:guid}/till", Snapshot).Returns<TillSnapshotDto>().RequireAuthorization(Policies.AnyStaff);

    /// <param name="heartbeat">True from the till itself: it keeps customer ordering open for this branch.</param>
    private static async Task<IResult> Snapshot(Guid branchId, AppDbContext db, bool heartbeat = false)
    {
        var branch = await db.Branches.SingleOrDefaultAsync(b => b.Id == branchId);
        if (branch is null) return ApiResults.NotFound();
        if (heartbeat)
        {
            branch.TillSeenAtUtc = db.Clock.GetUtcNow();
            await db.SaveChangesAsync();
        }
        return Results.Ok(await TillSnapshotService.BuildAsync(db, branchId));
    }
}
