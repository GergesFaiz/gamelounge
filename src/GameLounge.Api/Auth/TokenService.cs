using System.Security.Claims;
using System.Security.Cryptography;
using System.Text;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.JsonWebTokens;
using Microsoft.IdentityModel.Tokens;

namespace GameLounge.Api.Auth;

public sealed record AuthResponse(string AccessToken, string RefreshToken, int ExpiresInSeconds);

public sealed class TokenService(AppDbContext db, IOptions<JwtSettings> options, TimeProvider clock)
{
    private readonly JwtSettings _settings = options.Value;

    /// <summary>Issues an access token and a refresh token in <paramref name="familyId"/> (new family when null).</summary>
    public async Task<AuthResponse> IssueAsync(AppUser user, Guid? familyId = null, RefreshToken? replacing = null)
    {
        var now = clock.GetUtcNow();
        var raw = Base64UrlEncoder.Encode(RandomNumberGenerator.GetBytes(32));
        var refresh = new RefreshToken
        {
            UserId = user.Id,
            FamilyId = familyId ?? Guid.NewGuid(),
            TokenHash = Hash(raw),
            CreatedAtUtc = now,
            ExpiresAtUtc = now + JwtSettings.RefreshTokenLifetime,
        };
        db.RefreshTokens.Add(refresh);
        if (replacing is not null)
        {
            replacing.RevokedAtUtc = now;
            replacing.ReplacedById = refresh.Id;
        }
        await db.SaveChangesAsync();

        return new AuthResponse(CreateAccessToken(user, now), raw, (int)JwtSettings.AccessTokenLifetime.TotalSeconds);
    }

    /// <summary>Rotates a refresh token. Reuse of a revoked token revokes its whole family.</summary>
    public async Task<AuthResponse?> RefreshAsync(string rawToken)
    {
        var now = clock.GetUtcNow();
        var hash = Hash(rawToken);
        var token = await db.RefreshTokens.SingleOrDefaultAsync(t => t.TokenHash == hash);
        if (token is null) return null;

        if (token.RevokedAtUtc is not null)
        {
            await RevokeFamilyAsync(token.FamilyId, now);
            return null;
        }
        if (token.ExpiresAtUtc <= now) return null;

        var user = await db.Users.IgnoreQueryFilters().SingleOrDefaultAsync(u => u.Id == token.UserId);
        if (user is not { IsActive: true }) return null;

        return await IssueAsync(user, token.FamilyId, token);
    }

    public async Task RevokeAsync(string rawToken)
    {
        var hash = Hash(rawToken);
        var token = await db.RefreshTokens.SingleOrDefaultAsync(t => t.TokenHash == hash);
        if (token is not null) await RevokeFamilyAsync(token.FamilyId, clock.GetUtcNow());
    }

    private async Task RevokeFamilyAsync(Guid familyId, DateTimeOffset now)
    {
        await db.RefreshTokens
            .Where(t => t.FamilyId == familyId && t.RevokedAtUtc == null)
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAtUtc, now));
    }

    private string CreateAccessToken(AppUser user, DateTimeOffset now)
    {
        var descriptor = new SecurityTokenDescriptor
        {
            Issuer = _settings.Issuer,
            Audience = _settings.Audience,
            IssuedAt = now.UtcDateTime,
            NotBefore = now.UtcDateTime,
            Expires = (now + JwtSettings.AccessTokenLifetime).UtcDateTime,
            Subject = new ClaimsIdentity(
            [
                new Claim(JwtRegisteredClaimNames.Sub, user.Id.ToString()),
                new Claim(Tenancy.TenantContext.ShopClaim, user.ShopId.ToString()),
                new Claim("role", user.Role.ToString()),
                new Claim("name", user.Name),
            ]),
            SigningCredentials = new SigningCredentials(SigningKey(_settings), SecurityAlgorithms.HmacSha256),
        };
        return new JsonWebTokenHandler().CreateToken(descriptor);
    }

    public static SymmetricSecurityKey SigningKey(JwtSettings s) => new(Encoding.UTF8.GetBytes(s.SigningKey));

    private static string Hash(string raw) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(raw)));
}
