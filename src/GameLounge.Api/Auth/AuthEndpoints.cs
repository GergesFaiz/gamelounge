using System.Security.Claims;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Http;
using GameLounge.Domain.Phone;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Auth;

public sealed record RegisterShopRequest(string ShopName, string OwnerName, string Phone, string Password);
public sealed record LoginRequest(string Phone, string Password);
public sealed record RefreshRequest(string RefreshToken);
public sealed record MeResponse(Guid UserId, Guid ShopId, string Name, string Role);

public static class AuthEndpoints
{
    public const int MinPasswordLength = 8;

    public static void MapAuthEndpoints(this IEndpointRouteBuilder app)
    {
        var auth = app.MapGroup("/api/v1/auth").RequireRateLimiting(Hardening.AuthPolicy);
        auth.MapPost("/register-shop", RegisterShop).Returns<AuthResponse>(201, authenticated: false);
        auth.MapPost("/login", Login).Returns<AuthResponse>(authenticated: false).Produces(401);
        auth.MapPost("/refresh", Refresh).Returns<AuthResponse>(authenticated: false).Produces(401);
        auth.MapPost("/logout", Logout).ReturnsNoContent();

        app.MapGet("/api/v1/me", Me).Returns<MeResponse>().RequireAuthorization();
    }

    private static async Task<IResult> RegisterShop(RegisterShopRequest req, AppDbContext db, TokenService tokens,
        IPasswordHasher<AppUser> hasher)
    {
        if (string.IsNullOrWhiteSpace(req.ShopName)) return ApiResults.Invalid("shopName", "Required.");
        if (string.IsNullOrWhiteSpace(req.OwnerName)) return ApiResults.Invalid("ownerName", "Required.");
        if (!TryNormalize(req.Phone, out var phone)) return ApiResults.Invalid("phone", "Invalid Egyptian mobile number.");
        if ((req.Password ?? "").Length < MinPasswordLength) return ApiResults.Invalid("password", $"At least {MinPasswordLength} characters.");

        if (await db.Users.IgnoreQueryFilters().AnyAsync(u => u.Phone == phone))
            return ApiResults.Conflict("Phone number already registered.");

        var shop = new Shop { Name = req.ShopName.Trim() };
        var owner = new AppUser { ShopId = shop.Id, Name = req.OwnerName.Trim(), Phone = phone, Role = Role.Owner };
        owner.PasswordHash = hasher.HashPassword(owner, req.Password!);
        db.Shops.Add(shop);
        db.Users.Add(owner);
        try
        {
            await db.SaveChangesAsync();
        }
        catch (DbUpdateException e) when (e.InnerException is Npgsql.PostgresException { SqlState: "23505" })
        {
            return ApiResults.Conflict("Phone number already registered.");
        }

        return Results.Created("/api/v1/me", await tokens.IssueAsync(owner));
    }

    private static async Task<IResult> Login(LoginRequest req, AppDbContext db, TokenService tokens, IPasswordHasher<AppUser> hasher)
    {
        if (!TryNormalize(req.Phone, out var phone)) return Results.Unauthorized();

        var user = await db.Users.IgnoreQueryFilters().SingleOrDefaultAsync(u => u.Phone == phone);
        if (user is not { IsActive: true }) return Results.Unauthorized();
        if (hasher.VerifyHashedPassword(user, user.PasswordHash, req.Password ?? "") == PasswordVerificationResult.Failed)
            return Results.Unauthorized();

        return Results.Ok(await tokens.IssueAsync(user));
    }

    private static async Task<IResult> Refresh(RefreshRequest req, TokenService tokens) =>
        await tokens.RefreshAsync(req.RefreshToken ?? "") is { } result ? Results.Ok(result) : Results.Unauthorized();

    private static async Task<IResult> Logout(RefreshRequest req, TokenService tokens)
    {
        await tokens.RevokeAsync(req.RefreshToken ?? "");
        return Results.NoContent();
    }

    private static async Task<IResult> Me(ClaimsPrincipal principal, AppDbContext db)
    {
        var id = Guid.Parse(principal.FindFirstValue("sub")!);
        var user = await db.Users.SingleOrDefaultAsync(u => u.Id == id);
        return user is null
            ? ApiResults.NotFound()
            : Results.Ok(new MeResponse(user.Id, user.ShopId, user.Name, user.Role.ToString()));
    }

    private static bool TryNormalize(string? input, out string phone)
    {
        try
        {
            phone = PhoneNumber.Normalize(input ?? "");
            return true;
        }
        catch (FormatException)
        {
            phone = "";
            return false;
        }
    }
}
