using System.Security.Claims;
using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Features.Floor;
using GameLounge.Api.Features.Sessions;
using GameLounge.Api.Http;
using GameLounge.Api.Realtime;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Orders;

public sealed record RejectOrderRequest(string Reason, string? Note);

/// <summary>Staff side of orders: the list, accept (lines go on the session's bill) and reject.</summary>
public static class OrderEndpoints
{
    public const string NotPending = "notPending";
    public const string NoSession = "noSession";
    public const int MaxRejectNoteLength = 100;
    public static readonly string[] RejectReasons = ["outOfStock", "wrongOrder", "duplicate", "other"];

    public static void MapOrderEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/v1/branches/{branchId:guid}/orders", List).Returns<OrderDto[]>().RequireAuthorization(Policies.AnyStaff);
        app.MapPost("/api/v1/orders/{id:guid}/accept", Accept).Returns<OrderDto>().RequireAuthorization(Policies.AnyStaff);
        app.MapPost("/api/v1/orders/{id:guid}/reject", Reject).Returns<OrderDto>().RequireAuthorization(Policies.AnyStaff);
    }

    private static Task<Order?> LoadAsync(AppDbContext db, Guid id) =>
        db.Orders.Include(o => o.Lines).SingleOrDefaultAsync(o => o.Id == id);

    private static async Task<IResult> List(Guid branchId, string? status, AppDbContext db)
    {
        if (status is not (null or "pending" or "all")) return ApiResults.Invalid("status", "Must be pending or all.");
        if (!await db.Branches.AnyAsync(b => b.Id == branchId)) return ApiResults.NotFound();

        var query = db.Orders.Include(o => o.Lines).Where(o => o.BranchId == branchId);
        if (status == "all")
        {
            var since = db.Clock.GetUtcNow().AddHours(-24);
            query = query.Where(o => o.CreatedAtUtc >= since);
        }
        else
        {
            query = query.Where(o => o.Status == OrderStatus.Pending);
        }

        var orders = await query.OrderBy(o => o.CreatedAtUtc).ThenBy(o => o.Id).ToListAsync();
        var names = await db.Devices.Where(d => d.BranchId == branchId).ToDictionaryAsync(d => d.Id, d => d.Name);
        var sessionIds = orders.Select(o => o.SessionId).Distinct().ToList();
        var sessionDevices = await db.Sessions.Where(s => sessionIds.Contains(s.Id)).ToDictionaryAsync(s => s.Id, s => s.DeviceId);
        return Results.Ok(orders.Select(o =>
        {
            var deviceId = sessionDevices.GetValueOrDefault(o.SessionId, o.DeviceId);
            return OrderService.ToDto(o, names.GetValueOrDefault(deviceId, ""), deviceId);
        }));
    }

    private static async Task<IResult> Accept(Guid id, AppDbContext db, ClaimsPrincipal user, IFloorNotifier notifier)
    {
        var order = await LoadAsync(db, id);
        if (order is null) return ApiResults.NotFound();
        if (order.Status == OrderStatus.Accepted) return Results.Ok(await OrderService.ToStaffDtoAsync(db, order));
        if (order.Status != OrderStatus.Pending) return NotPendingConflict();

        var session = await db.Sessions.SingleOrDefaultAsync(s => s.Id == order.SessionId);
        if (session is null || session.Status == SessionStatus.Closed)
            return ApiResults.ConflictCode(NoSession, "The order's session is no longer open.");

        // Two tills racing: the order's xmin lets only one save win, so the lines are added once.
        foreach (var line in order.Lines)
            await SessionItemsService.AddAsync(db, session, line.ProductId, line.Name, line.UnitPrice, line.Quantity, fromOrder: true);
        order.Status = OrderStatus.Accepted;
        Decide(order, db, user);

        if (await SaveOrReloadAsync(db, id) is { } current) return await LostRaceAsync(db, current, OrderStatus.Accepted);
        await PublishAsync(db, notifier, order, session.DeviceId);
        return Results.Ok(await OrderService.ToStaffDtoAsync(db, order));
    }

    private static async Task<IResult> Reject(Guid id, RejectOrderRequest req, AppDbContext db, ClaimsPrincipal user, IFloorNotifier notifier)
    {
        var reason = req.Reason;
        var note = req.Note?.Trim();
        if (string.IsNullOrEmpty(note)) note = null;
        if (!RejectReasons.Contains(reason)) return ApiResults.Invalid("reason", "Unknown reason.");
        if (reason == "other" && note is null) return ApiResults.Invalid("note", "Required when the reason is other.");
        if (note is { Length: > MaxRejectNoteLength }) return ApiResults.Invalid("note", $"At most {MaxRejectNoteLength} characters.");

        var order = await LoadAsync(db, id);
        if (order is null) return ApiResults.NotFound();
        if (order.Status == OrderStatus.Rejected) return Results.Ok(await OrderService.ToStaffDtoAsync(db, order));
        if (order.Status != OrderStatus.Pending) return NotPendingConflict();

        order.Status = OrderStatus.Rejected;
        order.RejectReason = reason;
        order.RejectNote = note;
        Decide(order, db, user);

        if (await SaveOrReloadAsync(db, id) is { } current) return await LostRaceAsync(db, current, OrderStatus.Rejected);
        var sessionDevice = await db.Sessions.Where(s => s.Id == order.SessionId).Select(s => (Guid?)s.DeviceId).SingleOrDefaultAsync();
        await PublishAsync(db, notifier, order, sessionDevice ?? order.DeviceId);
        return Results.Ok(await OrderService.ToStaffDtoAsync(db, order));
    }

    private static IResult NotPendingConflict() => ApiResults.ConflictCode(NotPending, "The order was already decided.");

    private static void Decide(Order order, AppDbContext db, ClaimsPrincipal user)
    {
        order.DecidedAtUtc = db.Clock.GetUtcNow();
        order.DecidedByUserId = Guid.Parse(user.FindFirstValue("sub")!);
    }

    /// <summary>Saves; when a parallel request changed the order or its session first, drops our changes and returns the order as it now is.</summary>
    private static async Task<Order?> SaveOrReloadAsync(AppDbContext db, Guid orderId)
    {
        try
        {
            await db.SaveChangesAsync();
            return null;
        }
        catch (DbUpdateConcurrencyException)
        {
            db.ChangeTracker.Clear();
            return await LoadAsync(db, orderId);
        }
    }

    /// <summary>The same decision made by the other till is a success; another decision is notPending; no decision yet means retry.</summary>
    private static async Task<IResult> LostRaceAsync(AppDbContext db, Order? current, OrderStatus wanted)
    {
        if (current is null) return ApiResults.NotFound();
        if (current.Status == wanted) return Results.Ok(await OrderService.ToStaffDtoAsync(db, current));
        return current.Status == OrderStatus.Pending ? ApiResults.Conflict("The record changed meanwhile; reload and try again.") : NotPendingConflict();
    }

    private static async Task PublishAsync(AppDbContext db, IFloorNotifier notifier, Order order, Guid sessionDeviceId)
    {
        await notifier.OrderUpdated(order.ShopId, order.BranchId, await OrderService.ToStaffDtoAsync(db, order));
        await FloorService.PublishDevicesAsync(db, notifier, sessionDeviceId, order.DeviceId);
    }
}
