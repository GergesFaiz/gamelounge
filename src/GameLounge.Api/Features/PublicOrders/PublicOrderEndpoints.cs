using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Http;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.PublicOrders;

public sealed record PublicProductDto(Guid Id, string Name, decimal Price, string? Category);
public sealed record PublicMenuDto(string ShopName, string DeviceName, bool OrderingOpen, string? ClosedReason, PublicProductDto[] Products);

/// <summary>Anonymous routes for players. The tenant comes from the order code, never from a token.</summary>
public static class PublicOrderEndpoints
{
    public const string NoSession = "noSession";
    public const string Paused = "paused";

    public static void MapPublicOrderEndpoints(this IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/public/v1").RequireRateLimiting(Hardening.PublicPolicy);
        g.MapGet("/o/{code}/menu", Menu).Returns<PublicMenuDto>(authenticated: false).AllowAnonymous();
    }

    private static async Task<IResult> Menu(string code, AppDbContext db, HttpContext ctx)
    {
        var device = await OrderCode.ResolveAsync(db, ctx, code);
        if (device is null) return ApiResults.NotFound();

        // From here on every query is tenant-filtered by the shop the code resolved to.
        var shopName = await db.Shops.Where(s => s.Id == db.CurrentShopId).Select(s => s.Name).SingleAsync();
        var paused = await db.Branches.Where(b => b.Id == device.BranchId).Select(b => b.QrOrderingPaused).SingleAsync();
        var running = await db.Sessions.AnyAsync(s => s.DeviceId == device.Id && s.Status != SessionStatus.Closed);
        var products = await db.Products.Where(p => p.IsActive)
            .OrderBy(p => p.Category).ThenBy(p => p.Name)
            .Select(p => new PublicProductDto(p.Id, p.Name, p.Price, p.Category))
            .ToArrayAsync();

        var reason = paused ? Paused : running ? null : NoSession;
        return Results.Ok(new PublicMenuDto(shopName, device.Name, reason is null, reason, products));
    }
}
