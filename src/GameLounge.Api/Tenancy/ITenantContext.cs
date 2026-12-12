namespace GameLounge.Api.Tenancy;

/// <summary>The shop the current request acts for, or null when no shop is known (e.g. sign-up).</summary>
public interface ITenantContext
{
    Guid? ShopId { get; }
}
