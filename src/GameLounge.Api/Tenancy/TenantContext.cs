namespace GameLounge.Api.Tenancy;

/// <summary>Reads the shop from the authenticated user's <c>shop</c> claim.</summary>
public sealed class TenantContext(IHttpContextAccessor accessor) : ITenantContext
{
    public const string ShopClaim = "shop";

    public Guid? ShopId =>
        Guid.TryParse(accessor.HttpContext?.User.FindFirst(ShopClaim)?.Value, out var id) ? id : null;
}
