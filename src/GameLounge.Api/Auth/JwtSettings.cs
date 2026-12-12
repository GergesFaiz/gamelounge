namespace GameLounge.Api.Auth;

public sealed class JwtSettings
{
    public const string Section = "Jwt";
    public string Issuer { get; set; } = "gamelounge";
    public string Audience { get; set; } = "gamelounge-apps";
    public string SigningKey { get; set; } = "";
    public static readonly TimeSpan AccessTokenLifetime = TimeSpan.FromMinutes(15);
    public static readonly TimeSpan RefreshTokenLifetime = TimeSpan.FromDays(30);
}
