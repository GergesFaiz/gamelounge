using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Features.Floor;
using GameLounge.Api.Features.Orders;
using GameLounge.Api.Http;
using GameLounge.Api.Realtime;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.PublicOrders;

public sealed record PublicProductDto(Guid Id, string Name, decimal Price, string? Category);
public sealed record PublicMenuDto(string ShopName, string DeviceName, bool OrderingOpen, string? ClosedReason, PublicProductDto[] Products);

public sealed record PlaceOrderLine(Guid ProductId, int Quantity);
public sealed record PlaceOrderRequest(Guid OrderId, PlaceOrderLine[] Lines, string? Note);
public sealed record PublicOrderLineDto(string Name, decimal UnitPrice, int Quantity);
public sealed record PublicOrderDto(Guid Id, string Status, string? RejectReason, decimal Total, DateTimeOffset CreatedAtUtc, PublicOrderLineDto[] Lines);

/// <summary>Anonymous routes for players. The tenant comes from the order code, never from a token.</summary>
public static class PublicOrderEndpoints
{
    public const string Paused = "paused";
    public const string TooManyPending = "tooManyPending";
    public const string TillAway = "tillAway";

    /// <summary>How long after the till's last heartbeat ordering stays open.</summary>
    public static readonly TimeSpan TillAwayAfter = TimeSpan.FromSeconds(90);

    public const int MaxLines = 20;
    public const int MaxQuantityPerLine = 10;
    public const int MaxUnits = 20;
    public const int MaxNoteLength = 140;
    public const int MaxPending = 3;

    public static void MapPublicOrderEndpoints(this IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/public/v1").RequireRateLimiting(Hardening.PublicPolicy);
        g.MapGet("/o/{code}/menu", Menu).Returns<PublicMenuDto>(authenticated: false).AllowAnonymous();
        g.MapPost("/o/{code}/orders", Place).Returns<PublicOrderDto>(201, authenticated: false).Produces<PublicOrderDto>(200)
            .AllowAnonymous().RequireRateLimiting(Hardening.PublicOrderPolicy);
        // Endpoint-level policies replace the group's: the status route has its own, looser one.
        g.MapGet("/o/{code}/orders/{orderId:guid}", Status).Returns<PublicOrderDto>(authenticated: false)
            .AllowAnonymous().RequireRateLimiting(Hardening.PublicStatusPolicy);
        g.MapPost("/o/{code}/orders/{orderId:guid}/cancel", Cancel).Returns<PublicOrderDto>(authenticated: false)
            .AllowAnonymous().RequireRateLimiting(Hardening.PublicOrderPolicy);
    }

    private static PublicOrderDto ToPublic(Order o) => new(
        o.Id, o.Status.ToString(), o.RejectReason, OrderService.Total(o), o.CreatedAtUtc,
        o.Lines.OrderBy(l => l.Name, StringComparer.Ordinal).ThenBy(l => l.UnitPrice)
            .Select(l => new PublicOrderLineDto(l.Name, l.UnitPrice, l.Quantity)).ToArray());

    /// <summary>Why ordering is closed for this device (null when open) and the session an order would join.</summary>
    private static async Task<(string? ClosedReason, Guid? SessionId)> OpenStateAsync(AppDbContext db, Device device)
    {
        var branch = await db.Branches.Where(b => b.Id == device.BranchId)
            .Select(b => new { b.QrOrderingPaused, b.TillSeenAtUtc }).SingleAsync();
        // A till that stopped calling can't see new orders; say so instead of letting them wait.
        var away = branch.TillSeenAtUtc is { } seen && db.Clock.GetUtcNow() - seen > TillAwayAfter;
        var sessionId = await db.Sessions.Where(s => s.DeviceId == device.Id && s.Status != SessionStatus.Closed)
            .Select(s => (Guid?)s.Id).FirstOrDefaultAsync();
        return (branch.QrOrderingPaused ? Paused : sessionId is null ? OrderErrorCodes.NoSession : away ? TillAway : null, sessionId);
    }

    private static async Task<IResult> Menu(string code, AppDbContext db, HttpContext ctx)
    {
        var device = await OrderCode.ResolveAsync(db, ctx, code);
        if (device is null) return ApiResults.NotFound();

        // From here on every query is tenant-filtered by the shop the code resolved to.
        var shopName = await db.Shops.Where(s => s.Id == db.CurrentShopId).Select(s => s.Name).SingleAsync();
        var (reason, _) = await OpenStateAsync(db, device);
        var products = await db.Products.Where(p => p.IsActive)
            .OrderBy(p => p.Category).ThenBy(p => p.Name)
            .Select(p => new PublicProductDto(p.Id, p.Name, p.Price, p.Category))
            .ToArrayAsync();

        return Results.Ok(new PublicMenuDto(shopName, device.Name, reason is null, reason, products));
    }

    private static Task<Order?> LoadAsync(AppDbContext db, Guid orderId, Guid deviceId) =>
        db.Orders.Include(o => o.Lines).SingleOrDefaultAsync(o => o.Id == orderId && o.DeviceId == deviceId);

    private static async Task<IResult> Place(string code, PlaceOrderRequest req, AppDbContext db, HttpContext ctx, IFloorNotifier notifier)
    {
        var device = await OrderCode.ResolveAsync(db, ctx, code);
        if (device is null) return ApiResults.NotFound();
        if (req.OrderId == Guid.Empty) return ApiResults.Invalid("orderId", "Required.");

        // A repeat (double tap, retry after a timeout) answers with the stored order.
        var existing = await LoadAsync(db, req.OrderId, device.Id);
        if (existing is not null) return Results.Ok(ToPublic(existing));

        if (Validate(req) is { } invalid) return invalid;

        var (reason, sessionId) = await OpenStateAsync(db, device);
        if (reason is not null) return ApiResults.ConflictCode(reason, reason switch
        {
            Paused => "Ordering is paused.",
            TillAway => "The cashier is offline; order at the counter.",
            _ => "No session is open on this device.",
        });

        var pending = await db.Orders.CountAsync(o => o.SessionId == sessionId && o.Status == OrderStatus.Pending);
        if (pending >= MaxPending) return ApiResults.ConflictCode(TooManyPending, "Too many orders are waiting; wait for the cashier.");

        var wanted = req.Lines.GroupBy(l => l.ProductId).Select(g => (ProductId: g.Key, Quantity: g.Sum(l => l.Quantity))).ToList();
        var ids = wanted.Select(w => w.ProductId).ToList();
        var products = await db.Products.Where(p => ids.Contains(p.Id)).ToDictionaryAsync(p => p.Id);
        if (wanted.Any(w => !products.TryGetValue(w.ProductId, out var p) || !p.IsActive))
            return ApiResults.Invalid("lines", "Unknown or unavailable product.");

        var note = req.Note?.Trim();
        var order = new Order
        {
            Id = req.OrderId, BranchId = device.BranchId, DeviceId = device.Id, SessionId = sessionId!.Value,
            Status = OrderStatus.Pending, Note = string.IsNullOrEmpty(note) ? null : note, CreatedAtUtc = db.Clock.GetUtcNow(),
            Lines = wanted.Select(w => new OrderLine
            {
                ProductId = w.ProductId, Name = products[w.ProductId].Name, UnitPrice = products[w.ProductId].Price, Quantity = w.Quantity,
            }).ToList(),
        };
        db.Orders.Add(order);

        try
        {
            await db.SaveChangesAsync();
        }
        catch (DbUpdateException e) when (e.InnerException is Npgsql.PostgresException { SqlState: "23505" })
        {
            // A parallel retry with the same id won the race, or the id belongs to another shop (invisible to us).
            db.ChangeTracker.Clear();
            var winner = await LoadAsync(db, req.OrderId, device.Id);
            return winner is not null ? Results.Ok(ToPublic(winner)) : ApiResults.NotFound();
        }

        await notifier.OrderPlaced(device.ShopId, device.BranchId, OrderService.ToDto(order, device.Name));
        await FloorService.PublishDevicesAsync(db, notifier, order.DeviceId);
        return Results.Created($"/api/public/v1/o/{code}/orders/{order.Id}", ToPublic(order));
    }

    private static IResult? Validate(PlaceOrderRequest req)
    {
        if (req.Lines is not { Length: > 0 and <= MaxLines }) return ApiResults.Invalid("lines", $"Between 1 and {MaxLines} lines.");
        if (req.Lines.Any(l => l.Quantity is < 1 or > MaxQuantityPerLine))
            return ApiResults.Invalid("lines", $"Quantity between 1 and {MaxQuantityPerLine}.");
        if (req.Lines.Sum(l => l.Quantity) > MaxUnits) return ApiResults.Invalid("lines", $"At most {MaxUnits} items.");
        if (req.Note is { Length: > MaxNoteLength }) return ApiResults.Invalid("note", $"At most {MaxNoteLength} characters.");
        return null;
    }

    private static async Task<IResult> Status(string code, Guid orderId, AppDbContext db, HttpContext ctx)
    {
        var device = await OrderCode.ResolveAsync(db, ctx, code);
        if (device is null) return ApiResults.NotFound();
        var order = await LoadAsync(db, orderId, device.Id);
        return order is null ? ApiResults.NotFound() : Results.Ok(ToPublic(order));
    }

    private static async Task<IResult> Cancel(string code, Guid orderId, AppDbContext db, HttpContext ctx, IFloorNotifier notifier)
    {
        var device = await OrderCode.ResolveAsync(db, ctx, code);
        if (device is null) return ApiResults.NotFound();
        var order = await LoadAsync(db, orderId, device.Id);
        if (order is null) return ApiResults.NotFound();
        if (order.Status != OrderStatus.Pending) return ApiResults.ConflictCode(OrderErrorCodes.NotPending, "The order was already decided.");

        order.Status = OrderStatus.Cancelled;
        order.DecidedAtUtc = db.Clock.GetUtcNow();
        try
        {
            await db.SaveChangesAsync();
        }
        catch (DbUpdateConcurrencyException)
        {
            // A till decided it at the same moment and won.
            return ApiResults.ConflictCode(OrderErrorCodes.NotPending, "The order was already decided.");
        }

        // After a move the order counts on the session's current device; refresh both badges.
        var (currentId, currentName) = await OrderService.CurrentDeviceAsync(db, order);
        await notifier.OrderUpdated(device.ShopId, device.BranchId, OrderService.ToDto(order, currentName, currentId));
        await FloorService.PublishDevicesAsync(db, notifier, currentId, order.DeviceId);
        return Results.Ok(ToPublic(order));
    }
}
