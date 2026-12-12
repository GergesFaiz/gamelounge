using System.Net.Http.Headers;
using System.Net.Http.Json;
using Microsoft.IdentityModel.JsonWebTokens;

namespace GameLounge.Api.Tests.Support;

public sealed record AuthTokens(string AccessToken, string RefreshToken, int ExpiresInSeconds);

public static class TestClients
{
    public const string Password = "Passw0rd!";

    public static string NewPhone() => "010" + Random.Shared.Next(10_000_000, 99_999_999);

    public static async Task<(HttpClient Client, Guid ShopId, string Phone)> RegisterShopAsync(ApiFactory factory, string shopName = "Test Shop")
    {
        var phone = NewPhone();
        var http = factory.CreateClient();
        var response = await http.PostAsJsonAsync("/api/v1/auth/register-shop",
            new { shopName, ownerName = "Owner", phone, password = Password });
        response.EnsureSuccessStatusCode();
        var tokens = (await response.Content.ReadFromJsonAsync<AuthTokens>())!;
        return (Authed(factory, tokens.AccessToken), ShopIdOf(tokens.AccessToken), phone);
    }

    public static HttpClient Authed(ApiFactory factory, string accessToken)
    {
        var client = factory.CreateClient();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        return client;
    }

    public static Guid ShopIdOf(string accessToken) =>
        Guid.Parse(new JsonWebToken(accessToken).GetClaim("shop").Value);
}
