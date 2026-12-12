using GameLounge.Api.Data.Entities;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Identity;
using Microsoft.IdentityModel.Tokens;

namespace GameLounge.Api.Auth;

public static class AuthSetup
{
    public static IServiceCollection AddGameLoungeAuth(this IServiceCollection services, IConfiguration config)
    {
        services.Configure<JwtSettings>(config.GetSection(JwtSettings.Section));
        services.AddScoped<TokenService>();
        services.AddSingleton<IPasswordHasher<AppUser>, PasswordHasher<AppUser>>();

        services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme).AddJwtBearer();
        services.AddOptions<JwtBearerOptions>(JwtBearerDefaults.AuthenticationScheme)
            .Configure<Microsoft.Extensions.Options.IOptions<JwtSettings>, TimeProvider>((o, jwt, clock) =>
            {
                var s = jwt.Value;
                if (s.SigningKey.Length < 32)
                    throw new InvalidOperationException("Jwt:SigningKey must be at least 32 characters.");

                o.MapInboundClaims = false;
                o.TokenValidationParameters = new TokenValidationParameters
                {
                    ValidIssuer = s.Issuer,
                    ValidAudience = s.Audience,
                    IssuerSigningKey = TokenService.SigningKey(s),
                    NameClaimType = "name",
                    RoleClaimType = "role",
                    // Lifetime is checked against the app clock so it stays consistent with token issuing.
                    LifetimeValidator = (notBefore, expires, _, _) =>
                    {
                        var now = clock.GetUtcNow().UtcDateTime;
                        return (notBefore is null || notBefore <= now) && (expires is null || now < expires);
                    },
                };
            });
        services.AddAuthorization(Policies.Add);
        return services;
    }
}
