using GameLounge.Api.Features.Floor;
using GameLounge.Api.Realtime;
using System.Security.Claims;
using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Features.Shifts;
using GameLounge.Api.Http;
using GameLounge.Domain.Drawer;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Sessions;

public sealed record PaymentLine(string Method, decimal Amount);
public sealed record CheckoutRequest(decimal Discount, PaymentLine[]? Payments);
public sealed record ReceiptDto(Guid SessionId, decimal Total, decimal Paid, decimal Change, DateTimeOffset ClosedAtUtc);

public static class CheckoutEndpoint
{
    public static void MapCheckoutEndpoint(this IEndpointRouteBuilder app) =>
        app.MapPost("/api/v1/sessions/{id:guid}/checkout", Checkout).Returns<ReceiptDto>().RequireAuthorization(Policies.AnyStaff);

    private static async Task<IResult> Checkout(Guid id, CheckoutRequest req, AppDbContext db, ClaimsPrincipal user, IFloorNotifier notifier)
    {
        var s = await db.Sessions.Include(x => x.Segments).SingleOrDefaultAsync(x => x.Id == id);
        if (s is null) return ApiResults.NotFound();
        if (s.Status == SessionStatus.Closed) return ApiResults.Conflict("Session is already checked out.");

        var shift = await ShiftService.OpenShiftAsync(db, s.BranchId);
        if (shift is null) return ApiResults.Conflict("Open a shift before checking out.");

        if (req.Discount < 0) return ApiResults.Invalid("discount", "Must be zero or more.");
        if (req.Discount > 0 && !(user.IsInRole("Owner") || user.IsInRole("Manager"))) return Results.Forbid();

        var lines = new List<(PaymentMethod Method, decimal Amount)>();
        foreach (var p in req.Payments ?? [])
        {
            if (!Enum.TryParse<PaymentMethod>(p.Method, ignoreCase: true, out var method) || !Enum.IsDefined(method))
                return ApiResults.Invalid("payments", $"Unknown payment method '{p.Method}'.");
            if (p.Amount <= 0) return ApiResults.Invalid("payments", "Each payment must be more than zero.");
            lines.Add((method, p.Amount));
        }

        var now = db.Clock.GetUtcNow();
        var items = await db.SessionItems.Where(i => i.SessionId == id).ToListAsync();
        var subtotal = SessionService.ComputeBill(s, items, 0m, now).Total;
        if (req.Discount > subtotal) return ApiResults.Invalid("discount", "Discount is larger than the bill.");
        var total = subtotal - req.Discount;

        var nonCash = lines.Where(l => l.Method != PaymentMethod.Cash).Sum(l => l.Amount);
        var cash = lines.Where(l => l.Method == PaymentMethod.Cash).Sum(l => l.Amount);
        if (nonCash > total) return ApiResults.Invalid("payments", "Non-cash payments cannot exceed the total.");
        if (nonCash + cash < total) return ApiResults.Invalid("payments", "Paid amount is less than the total.");

        var change = nonCash + cash - total;
        var netCash = cash - change;
        var userId = Guid.Parse(user.FindFirstValue("sub")!);

        foreach (var g in lines.GroupBy(l => l.Method))
        {
            var amount = g.Key == PaymentMethod.Cash ? netCash : g.Sum(l => l.Amount);
            if (amount > 0)
                db.Payments.Add(new Payment { SessionId = s.Id, ShiftId = shift.Id, Method = g.Key, Amount = amount, CreatedAtUtc = now });
        }
        if (netCash > 0) ShiftService.AddEntry(db, shift, DrawerEntryKind.CashPayment, netCash, userId, sessionId: s.Id);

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
        return Results.Ok(new ReceiptDto(s.Id, total, nonCash + cash, change, now));
    }
}
