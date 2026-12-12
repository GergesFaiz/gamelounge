using GameLounge.Api.Features.Floor;
using GameLounge.Api.Realtime;
using System.Security.Claims;
using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Http;
using GameLounge.Domain.Drawer;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Shifts;

public sealed record OpenShiftRequest(decimal OpeningCash);
public sealed record DrawerEntryRequest(string Kind, decimal Amount, string? Note);
public sealed record CloseShiftRequest(decimal CountedCash);

public static class ShiftEndpoints
{
    public static void MapShiftEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapPost("/api/v1/branches/{branchId:guid}/shifts/open", Open).Returns<ShiftDto>(201).RequireAuthorization(Policies.AnyStaff);
        app.MapGet("/api/v1/branches/{branchId:guid}/shifts/current", Current).Returns<ShiftDto>().Produces(204).RequireAuthorization(Policies.AnyStaff);
        app.MapPost("/api/v1/shifts/{id:guid}/drawer-entries", AddEntry).Returns<ShiftDto>(201).RequireAuthorization(Policies.AnyStaff);
        app.MapPost("/api/v1/shifts/{id:guid}/close", Close).Returns<ShiftSummaryDto>().RequireAuthorization(Policies.AnyStaff);
    }

    private static Guid UserId(ClaimsPrincipal u) => Guid.Parse(u.FindFirstValue("sub")!);

    private static async Task<IResult> Open(Guid branchId, OpenShiftRequest req, AppDbContext db, ClaimsPrincipal user, IFloorNotifier notifier)
    {
        if (!await db.Branches.AnyAsync(b => b.Id == branchId)) return ApiResults.NotFound();
        if (req.OpeningCash < 0) return ApiResults.Invalid("openingCash", "Must be zero or more.");
        if (await ShiftService.OpenShiftAsync(db, branchId) is not null) return ApiResults.Conflict("A shift is already open.");

        var shift = new Shift { BranchId = branchId, OpenedByUserId = UserId(user), OpenedAtUtc = db.Clock.GetUtcNow(), OpeningCash = req.OpeningCash };
        db.Shifts.Add(shift);
        try
        {
            await db.SaveChangesAsync();
        }
        catch (DbUpdateException e) when (e.InnerException is Npgsql.PostgresException { SqlState: "23505" })
        {
            return ApiResults.Conflict("A shift is already open.");
        }
        await FloorService.PublishShiftAsync(db, notifier, branchId);
        return Results.Created($"/api/v1/shifts/{shift.Id}", await ShiftService.ToDtoAsync(db, shift));
    }

    private static async Task<IResult> Current(Guid branchId, AppDbContext db)
    {
        if (!await db.Branches.AnyAsync(b => b.Id == branchId)) return ApiResults.NotFound();
        var shift = await ShiftService.OpenShiftAsync(db, branchId);
        return shift is null ? Results.NoContent() : Results.Ok(await ShiftService.ToDtoAsync(db, shift));
    }

    private static async Task<IResult> AddEntry(Guid id, DrawerEntryRequest req, AppDbContext db, ClaimsPrincipal user, IFloorNotifier notifier)
    {
        var shift = await db.Shifts.SingleOrDefaultAsync(s => s.Id == id);
        if (shift is null) return ApiResults.NotFound();
        if (!string.Equals(req.Kind, nameof(DrawerEntryKind.Expense), StringComparison.OrdinalIgnoreCase))
            return ApiResults.Invalid("kind", "Only Expense can be recorded manually.");
        if (req.Amount <= 0) return ApiResults.Invalid("amount", "Must be more than zero.");
        if (string.IsNullOrWhiteSpace(req.Note)) return ApiResults.Invalid("note", "Required.");
        if (shift.ClosedAtUtc is not null) return ApiResults.Conflict("Shift is closed.");

        ShiftService.AddEntry(db, shift, DrawerEntryKind.Expense, req.Amount, UserId(user), req.Note.Trim());
        await db.SaveChangesAsync();
        await FloorService.PublishShiftAsync(db, notifier, shift.BranchId);
        return Results.Created($"/api/v1/shifts/{id}", await ShiftService.ToDtoAsync(db, shift));
    }

    private static async Task<IResult> Close(Guid id, CloseShiftRequest req, AppDbContext db, ClaimsPrincipal user, IFloorNotifier notifier)
    {
        var shift = await db.Shifts.SingleOrDefaultAsync(s => s.Id == id);
        if (shift is null) return ApiResults.NotFound();
        if (user.IsInRole("Cashier") && shift.OpenedByUserId != UserId(user)) return Results.Forbid();
        if (req.CountedCash < 0) return ApiResults.Invalid("countedCash", "Must be zero or more.");
        if (shift.ClosedAtUtc is not null) return ApiResults.Conflict("Shift is already closed.");
        if (await db.Sessions.AnyAsync(s => s.BranchId == shift.BranchId && s.Status != SessionStatus.Closed))
            return ApiResults.Conflict("Check out all running and paused sessions before closing the shift.");

        shift.ExpectedCashAtClose = await ShiftService.ExpectedCashAsync(db, shift);
        shift.CountedCash = req.CountedCash;
        shift.ClosedAtUtc = db.Clock.GetUtcNow();
        shift.ClosedByUserId = UserId(user);
        await db.SaveChangesAsync();
        await FloorService.PublishShiftAsync(db, notifier, shift.BranchId);
        return Results.Ok(await ShiftService.SummaryAsync(db, shift));
    }
}
