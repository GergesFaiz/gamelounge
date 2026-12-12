using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Http;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Floor;

public static class FloorEndpoints
{
    public static void MapFloorEndpoints(this IEndpointRouteBuilder app) =>
        app.MapGet("/api/v1/branches/{branchId:guid}/floor", Get).Returns<FloorDto>().RequireAuthorization(Policies.AnyStaff);

    private static async Task<IResult> Get(Guid branchId, AppDbContext db) =>
        await db.Branches.AnyAsync(b => b.Id == branchId)
            ? Results.Ok(await FloorService.SnapshotAsync(db, branchId))
            : ApiResults.NotFound();
}
