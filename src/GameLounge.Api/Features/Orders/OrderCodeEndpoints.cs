using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Features.PublicOrders;
using GameLounge.Api.Http;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Orders;

public sealed record OrderCodeDto(Guid DeviceId, string DeviceName, string Code, string Url);
public sealed record QrOrderingRequest(bool Paused);

/// <summary>Staff side of QR ordering: print, rotate and revoke device codes, pause a branch.</summary>
public static class OrderCodeEndpoints
{
    public static void MapOrderCodeEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapPost("/api/v1/devices/{id:guid}/order-code", Issue).Returns<OrderCodeDto>().RequireAuthorization(Policies.ManagerUp);
        app.MapDelete("/api/v1/devices/{id:guid}/order-code", Revoke).ReturnsNoContent().RequireAuthorization(Policies.ManagerUp);
        app.MapGet("/api/v1/branches/{branchId:guid}/order-codes", List).Returns<OrderCodeDto[]>().RequireAuthorization(Policies.ManagerUp);
        app.MapPut("/api/v1/branches/{branchId:guid}/qr-ordering", SetPaused).ReturnsNoContent().RequireAuthorization(Policies.ManagerUp);
    }

    private static string UrlFor(string code, IConfiguration config, HttpRequest request)
    {
        var origin = config["PublicOrderPage:Origin"];
        if (string.IsNullOrWhiteSpace(origin)) origin = $"{request.Scheme}://{request.Host}";
        return $"{origin.TrimEnd('/')}/o/{code}";
    }

    private static async Task<IResult> Issue(Guid id, AppDbContext db, IConfiguration config, HttpRequest request)
    {
        var device = await db.Devices.SingleOrDefaultAsync(d => d.Id == id);
        if (device is null) return ApiResults.NotFound();

        device.OrderCode = OrderCode.New();
        device.OrderCodeCreatedAtUtc = db.Clock.GetUtcNow();
        await db.SaveChangesAsync();
        return Results.Ok(new OrderCodeDto(device.Id, device.Name, device.OrderCode, UrlFor(device.OrderCode, config, request)));
    }

    private static async Task<IResult> Revoke(Guid id, AppDbContext db)
    {
        var device = await db.Devices.SingleOrDefaultAsync(d => d.Id == id);
        if (device is null) return ApiResults.NotFound();

        device.OrderCode = null;
        device.OrderCodeCreatedAtUtc = null;
        await db.SaveChangesAsync();
        return Results.NoContent();
    }

    private static async Task<IResult> List(Guid branchId, AppDbContext db, IConfiguration config, HttpRequest request)
    {
        if (!await db.Branches.AnyAsync(b => b.Id == branchId)) return ApiResults.NotFound();
        var devices = await db.Devices.Where(d => d.BranchId == branchId && d.OrderCode != null).OrderBy(d => d.Name).ToListAsync();
        return Results.Ok(devices.Select(d => new OrderCodeDto(d.Id, d.Name, d.OrderCode!, UrlFor(d.OrderCode!, config, request))));
    }

    private static async Task<IResult> SetPaused(Guid branchId, QrOrderingRequest req, AppDbContext db)
    {
        var branch = await db.Branches.SingleOrDefaultAsync(b => b.Id == branchId);
        if (branch is null) return ApiResults.NotFound();

        branch.QrOrderingPaused = req.Paused;
        await db.SaveChangesAsync();
        return Results.NoContent();
    }
}
