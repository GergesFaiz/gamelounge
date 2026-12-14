using GameLounge.Api.Features.Floor;
using GameLounge.Api.Realtime;
using System.Security.Claims;
using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Features.Payments;
using GameLounge.Api.Features.Shifts;
using GameLounge.Api.Http;
using GameLounge.Domain.Drawer;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Sessions;

public sealed record CheckoutRequest(decimal Discount, PaymentLine[]? Payments);
public sealed record ReceiptDto(Guid SessionId, decimal Total, decimal Paid, decimal Change, DateTimeOffset ClosedAtUtc);

public static class CheckoutEndpoint
{
    public const string PendingOrdersCode = "pendingOrders";

    public static void MapCheckoutEndpoint(this IEndpointRouteBuilder app) =>
        app.MapPost("/api/v1/sessions/{id:guid}/checkout", Checkout).Returns<ReceiptDto>().RequireAuthorization(Policies.AnyStaff);

    private static async Task<IResult> Checkout(Guid id, CheckoutRequest req, AppDbContext db, ClaimsPrincipal user, IFloorNotifier notifier)
    {
        var s = await db.Sessions.Include(x => x.Segments).SingleOrDefaultAsync(x => x.Id == id);
        if (s is null) return ApiResults.NotFound();
        if (s.Status == SessionStatus.Closed) return ApiResults.Conflict("Session is already checked out.");

        if (await db.Orders.AnyAsync(o => o.SessionId == id && o.Status == OrderStatus.Pending))
            return ApiResults.ConflictCode(PendingOrdersCode, "Decide the waiting orders before checking out.");

        var shift = await ShiftService.OpenShiftAsync(db, s.BranchId);
        if (shift is null) return ApiResults.Conflict("Open a shift before checking out.");

        if (req.Discount < 0) return ApiResults.Invalid("discount", "Must be zero or more.");
        if (req.Discount > 0 && !(user.IsInRole("Owner") || user.IsInRole("Manager"))) return Results.Forbid();

        var now = db.Clock.GetUtcNow();
        var items = await db.SessionItems.Where(i => i.SessionId == id).ToListAsync();
        var subtotal = SessionService.ComputeBill(s, items, 0m, now).Total;
        if (req.Discount > subtotal) return ApiResults.Invalid("discount", "Discount is larger than the bill.");
        var total = subtotal - req.Discount;

        if (PaymentRules.Evaluate(req.Payments, total, out var error) is not { } paid) return error!;
        var userId = Guid.Parse(user.FindFirstValue("sub")!);

        PaymentRules.AddPayments(db, paid, shift.Id, now, sessionId: s.Id);
        if (paid.NetCash > 0) ShiftService.AddEntry(db, shift, DrawerEntryKind.CashPayment, paid.NetCash, userId, sessionId: s.Id);

        SessionService.CloseOpenSegment(s, now);
        s.Status = SessionStatus.Closed;
        s.ClosedAtUtc = now;
        s.ClosedByUserId = userId;
        s.ShiftId = shift.Id;
        s.Discount = req.Discount;
        s.TotalAtClose = total;

        try
        {
            await db.SaveChangesAsync();
        }
        catch (DbUpdateConcurrencyException)
        {
            return ApiResults.Conflict("Session changed during checkout; try again.");
        }
        await FloorService.PublishDevicesAsync(db, notifier, s.DeviceId);
        await FloorService.PublishShiftAsync(db, notifier, s.BranchId);
        return Results.Ok(new ReceiptDto(s.Id, total, paid.Paid, paid.Change, now));
    }
}
