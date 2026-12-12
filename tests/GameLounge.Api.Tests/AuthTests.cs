using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;
using Microsoft.IdentityModel.JsonWebTokens;

namespace GameLounge.Api.Tests;

public class AuthTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private readonly HttpClient _http = factory.CreateClient();

    private async Task<(string Phone, AuthTokens Tokens)> RegisterAsync()
    {
        var phone = TestClients.NewPhone();
        var r = await _http.PostAsJsonAsync("/api/v1/auth/register-shop",
            new { shopName = "Arena", ownerName = "Mona", phone, password = TestClients.Password });
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (phone, (await r.Content.ReadFromJsonAsync<AuthTokens>())!);
    }

    private Task<HttpResponseMessage> LoginAsync(string phone, string password) =>
        _http.PostAsJsonAsync("/api/v1/auth/login", new { phone, password });

    private Task<HttpResponseMessage> RefreshAsync(string token) =>
        _http.PostAsJsonAsync("/api/v1/auth/refresh", new { refreshToken = token });

    [Fact]
    public async Task Register_then_login_returns_tokens()
    {
        var (phone, _) = await RegisterAsync();

        var r = await LoginAsync(phone, TestClients.Password);

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var tokens = (await r.Content.ReadFromJsonAsync<AuthTokens>())!;
        Assert.False(string.IsNullOrWhiteSpace(tokens.AccessToken));
        Assert.False(string.IsNullOrWhiteSpace(tokens.RefreshToken));
        Assert.Equal(900, tokens.ExpiresInSeconds);
    }

    [Fact]
    public async Task Access_token_carries_sub_shop_and_role()
    {
        var (_, tokens) = await RegisterAsync();

        var jwt = new JsonWebToken(tokens.AccessToken);

        Assert.True(Guid.TryParse(jwt.GetClaim("sub").Value, out _));
        Assert.True(Guid.TryParse(jwt.GetClaim("shop").Value, out _));
        Assert.Equal("Owner", jwt.GetClaim("role").Value);
    }

    [Fact]
    public async Task Me_returns_current_user()
    {
        var (_, tokens) = await RegisterAsync();

        var me = await TestClients.Authed(factory, tokens.AccessToken).GetFromJsonAsync<MeDto>("/api/v1/me");

        Assert.Equal("Mona", me!.Name);
        Assert.Equal("Owner", me.Role);
        Assert.Equal(TestClients.ShopIdOf(tokens.AccessToken), me.ShopId);
    }

    [Fact]
    public async Task Me_without_token_returns_401()
    {
        var r = await _http.GetAsync("/api/v1/me");

        Assert.Equal(HttpStatusCode.Unauthorized, r.StatusCode);
    }

    [Fact]
    public async Task Access_token_expires_after_15_minutes()
    {
        var (_, tokens) = await RegisterAsync();
        var client = TestClients.Authed(factory, tokens.AccessToken);

        factory.Clock.Advance(TimeSpan.FromMinutes(16));
        var r = await client.GetAsync("/api/v1/me");

        Assert.Equal(HttpStatusCode.Unauthorized, r.StatusCode);
    }

    [Fact]
    public async Task Wrong_password_returns_401()
    {
        var (phone, _) = await RegisterAsync();

        var r = await LoginAsync(phone, "not-the-password");

        Assert.Equal(HttpStatusCode.Unauthorized, r.StatusCode);
    }

    [Fact]
    public async Task Unknown_phone_returns_401()
    {
        var r = await LoginAsync(TestClients.NewPhone(), TestClients.Password);

        Assert.Equal(HttpStatusCode.Unauthorized, r.StatusCode);
    }

    [Fact]
    public async Task Login_accepts_arabic_digit_phone()
    {
        var (phone, _) = await RegisterAsync();
        var arabic = string.Concat(phone.Select(c => (char)('٠' + (c - '0'))));

        var r = await LoginAsync(arabic, TestClients.Password);

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
    }

    [Fact]
    public async Task Refresh_rotates_token_and_old_one_is_rejected()
    {
        var (_, first) = await RegisterAsync();

        var r1 = await RefreshAsync(first.RefreshToken);
        Assert.Equal(HttpStatusCode.OK, r1.StatusCode);
        var second = (await r1.Content.ReadFromJsonAsync<AuthTokens>())!;
        Assert.NotEqual(first.RefreshToken, second.RefreshToken);

        var r2 = await RefreshAsync(first.RefreshToken);
        Assert.Equal(HttpStatusCode.Unauthorized, r2.StatusCode);
    }

    [Fact]
    public async Task Reusing_a_rotated_refresh_token_revokes_the_family()
    {
        var (_, first) = await RegisterAsync();
        var second = (await (await RefreshAsync(first.RefreshToken)).Content.ReadFromJsonAsync<AuthTokens>())!;

        await RefreshAsync(first.RefreshToken); // reuse → family revoked
        var r = await RefreshAsync(second.RefreshToken);

        Assert.Equal(HttpStatusCode.Unauthorized, r.StatusCode);
    }

    [Fact]
    public async Task Refresh_token_expires_after_30_days()
    {
        var (_, tokens) = await RegisterAsync();

        factory.Clock.Advance(TimeSpan.FromDays(31));
        var r = await RefreshAsync(tokens.RefreshToken);

        Assert.Equal(HttpStatusCode.Unauthorized, r.StatusCode);
    }

    [Fact]
    public async Task Logout_revokes_refresh_token()
    {
        var (_, tokens) = await RegisterAsync();

        var logout = await _http.PostAsJsonAsync("/api/v1/auth/logout", new { refreshToken = tokens.RefreshToken });
        var r = await RefreshAsync(tokens.RefreshToken);

        Assert.Equal(HttpStatusCode.NoContent, logout.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, r.StatusCode);
    }

    [Fact]
    public async Task Register_with_existing_phone_returns_409()
    {
        var (phone, _) = await RegisterAsync();

        var r = await _http.PostAsJsonAsync("/api/v1/auth/register-shop",
            new { shopName = "Other", ownerName = "X", phone, password = TestClients.Password });

        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
    }

    [Theory]
    [InlineData("", "Owner", "01011112222", "Passw0rd!")]
    [InlineData("Shop", "Owner", "123", "Passw0rd!")]
    [InlineData("Shop", "Owner", "01011112222", "short")]
    public async Task Register_with_invalid_input_returns_422(string shopName, string ownerName, string phone, string password)
    {
        var r = await _http.PostAsJsonAsync("/api/v1/auth/register-shop", new { shopName, ownerName, phone, password });

        Assert.Equal((HttpStatusCode)422, r.StatusCode);
    }

    private sealed record MeDto(Guid UserId, Guid ShopId, string Name, string Role);
}
