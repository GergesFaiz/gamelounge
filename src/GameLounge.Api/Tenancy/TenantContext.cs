namespace GameLounge.Api.Tenancy;

/// <summary>
/// Reads the shop from the authenticated user's <c>shop</c> claim. Anonymous public routes have none:
/// <c>OrderCode.ResolveAsync</c> puts the shop of the device's order code in <c>HttpContext.Items</c>.
/// </summary>
public sealed class TenantContext(IHttpContextAccessor accessor) : ITenantContext
{
    public const string ShopClaim = "shop";

    public const string PublicShopKey = "gl.public-shop";

    // Items is only ever written by OrderCode.ResolveAsync, so on a public route the code wins over any
    // token the caller sent along; staff requests never set it.
    public Guid? ShopId =>
        accessor.HttpContext?.Items[PublicShopKey] as Guid?
        ?? (Guid.TryParse(accessor.HttpContext?.User.FindFirst(ShopClaim)?.Value, out var id) ? id : null);
}
