namespace GameLounge.Api.Auth;

public static class Policies
{
    public const string OwnerOnly = nameof(OwnerOnly);
    public const string ManagerUp = nameof(ManagerUp);
    public const string AnyStaff = nameof(AnyStaff);

    public static void Add(Microsoft.AspNetCore.Authorization.AuthorizationOptions o)
    {
        o.AddPolicy(OwnerOnly, p => p.RequireRole("Owner"));
        o.AddPolicy(ManagerUp, p => p.RequireRole("Owner", "Manager"));
        o.AddPolicy(AnyStaff, p => p.RequireAuthenticatedUser());
    }
}
