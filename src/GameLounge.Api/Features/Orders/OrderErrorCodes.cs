namespace GameLounge.Api.Features.Orders;

/// <summary>The machine-readable `code` of the 409s that staff and public order routes share.</summary>
public static class OrderErrorCodes
{
    public const string NotPending = "notPending";
    public const string NoSession = "noSession";
}
