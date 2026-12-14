using System.Security.Cryptography;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Tenancy;
using Microsoft.AspNetCore.WebUtilities;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.PublicOrders;

/// <summary>The unguessable code printed on a device's QR sticker; it alone selects the shop on public routes.</summary>
public static class OrderCode
{
    public const int Length = 43;

    public static string New() => WebEncoders.Base64UrlEncode(RandomNumberGenerator.GetBytes(32));

    /// <summary>Cheap shape check so junk never reaches the database.</summary>
    public static bool IsWellFormed(string? code) =>
        code is { Length: Length } && code.All(c => char.IsAsciiLetterOrDigit(c) || c is '-' or '_');

    /// <summary>
    /// Finds the device for <paramref name="code"/> and makes its shop the tenant of this request.
    /// The only query in the API that ignores the tenant filter: everything after it runs filtered.
    /// </summary>
    public static async Task<Device?> ResolveAsync(AppDbContext db, HttpContext ctx, string code)
    {
        if (!IsWellFormed(code)) return null;
        var device = await db.Devices.IgnoreQueryFilters().SingleOrDefaultAsync(d => d.OrderCode == code);
        if (device is null) return null;
        ctx.Items[TenantContext.PublicShopKey] = device.ShopId;
        return device;
    }
}
