using System.Security.Claims;
using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Features.Floor;
using GameLounge.Api.Features.Orders;
using GameLounge.Api.Http;
using GameLounge.Api.Realtime;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Till;

public static class TillEndpoints
{
    public const int MaxBatch = 200;

    public static void MapTillEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/v1/branches/{branchId:guid}/till", Snapshot).Returns<TillSnapshotDto>().RequireAuthorization(Policies.AnyStaff);
        app.MapPost("/api/v1/branches/{branchId:guid}/till/commands", Commands).Returns<TillCommandsResponse>().RequireAuthorization(Policies.AnyStaff);
    }

    /// <summary>Applies the till's queued commands in order; each succeeds or fails on its own.</summary>
    private static async Task<IResult> Commands(
        Guid branchId, TillCommandsRequest req, AppDbContext db, ClaimsPrincipal user, IFloorNotifier notifier, ILogger<CommandApplier> logger)
    {
        if (!await db.Branches.AnyAsync(b => b.Id == branchId)) return ApiResults.NotFound();
        if (req.Commands is not { Length: <= MaxBatch }) return ApiResults.Invalid("commands", $"At most {MaxBatch} per call.");
        if (req.Commands.Any(c => c is null || c.Id == Guid.Empty)) return ApiResults.Invalid("commands", "Every command needs an id.");

        var applier = new CommandApplier(db, branchId, Guid.Parse(user.FindFirstValue("sub")!), user.IsInRole("Cashier"), logger);
        var results = new CommandResult[req.Commands.Length];
        for (var i = 0; i < results.Length; i++) results[i] = await applier.ApplyAsync(req.Commands[i]);

        db.ChangeTracker.Clear();
        var branch = await db.Branches.SingleAsync(b => b.Id == branchId);
        branch.TillSeenAtUtc = db.Clock.GetUtcNow();
        await db.SaveChangesAsync();
        await PublishAsync(db, notifier, branch, applier);
        return Results.Ok(new TillCommandsResponse(results, await TillSnapshotService.BuildAsync(db, branchId)));
    }

    private static async Task PublishAsync(AppDbContext db, IFloorNotifier notifier, Branch branch, CommandApplier applied)
    {
        foreach (var id in applied.Orders)
        {
            var order = await db.Orders.AsNoTracking().Include(o => o.Lines).SingleOrDefaultAsync(o => o.Id == id);
            if (order is not null) await notifier.OrderUpdated(order.ShopId, order.BranchId, await OrderService.ToStaffDtoAsync(db, order));
        }
        await FloorService.PublishDevicesAsync(db, notifier, [.. applied.Devices]);
        if (applied.ShiftChanged) await FloorService.PublishShiftAsync(db, notifier, branch.Id);
    }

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
