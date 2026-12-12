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
        return (Staying(factory, phone, tokens.AccessToken), ShopIdOf(tokens.AccessToken), phone);
    }

    /// <summary>Owner creates a staff account with <paramref name="role"/>; returns a client logged in as that staff member.</summary>
    public static async Task<(HttpClient Client, Guid UserId, string Phone)> AsRole(ApiFactory factory, HttpClient owner, string role)
    {
        var phone = NewPhone();
        var created = await owner.PostAsJsonAsync("/api/v1/staff",
            new { name = role + " user", phone, password = Password, role, monthlySalary = 3000m });
        created.EnsureSuccessStatusCode();
        var staff = (await created.Content.ReadFromJsonAsync<StaffRef>())!;
        return (await LoginAsync(factory, phone), staff.Id, phone);
    }

    public static async Task<HttpClient> LoginAsync(ApiFactory factory, string phone)
    {
        var login = await factory.CreateClient().PostAsJsonAsync("/api/v1/auth/login", new { phone, password = Password });
        login.EnsureSuccessStatusCode();
        return Staying(factory, phone, (await login.Content.ReadFromJsonAsync<AuthTokens>())!.AccessToken);
    }

    public static async Task<Guid> CreateBranchAsync(HttpClient owner, string name = "Main")
    {
        var r = await owner.PostAsJsonAsync("/api/v1/branches", new { name });
        r.EnsureSuccessStatusCode();
        return (await r.Content.ReadFromJsonAsync<IdRef>())!.Id;
    }

    public static async Task<DeviceDto> CreateDeviceAsync(HttpClient manager, Guid branchId, string name = "PS5-1",
        string kind = "Ps5", decimal single = 20m, decimal multi = 30m)
    {
        var r = await manager.PostAsJsonAsync($"/api/v1/branches/{branchId}/devices", new { name, kind });
        r.EnsureSuccessStatusCode();
        var device = (await r.Content.ReadFromJsonAsync<DeviceDto>())!;
        var rates = await manager.PutAsJsonAsync($"/api/v1/devices/{device.Id}/rates", new { single, multi });
        rates.EnsureSuccessStatusCode();
        return (await rates.Content.ReadFromJsonAsync<DeviceDto>())!;
    }

    public static async Task<SessionDto> StartSessionAsync(HttpClient client, Guid deviceId, string mode = "single", int controllers = 2)
    {
        var r = await client.PostAsJsonAsync($"/api/v1/devices/{deviceId}/sessions",
            new { sessionId = Guid.NewGuid(), mode, controllers });
        r.EnsureSuccessStatusCode();
        return (await r.Content.ReadFromJsonAsync<SessionDto>())!;
    }

    public static async Task<BillDto> BillAsync(HttpClient client, Guid sessionId) =>
        (await client.GetFromJsonAsync<BillDto>($"/api/v1/sessions/{sessionId}/bill"))!;

    public static async Task<ShiftDto> OpenShiftAsync(HttpClient client, Guid branchId, decimal openingCash = 200m)
    {
        var r = await client.PostAsJsonAsync($"/api/v1/branches/{branchId}/shifts/open", new { openingCash });
        r.EnsureSuccessStatusCode();
        return (await r.Content.ReadFromJsonAsync<ShiftDto>())!;
    }

    private sealed record StaffRef(Guid Id);
    private sealed record IdRef(Guid Id);

    /// <summary>A client that logs in again when its token expires (see <see cref="ReloginHandler"/>).</summary>
    public static HttpClient Staying(ApiFactory factory, string phone, string accessToken) =>
        factory.CreateDefaultClient(new ReloginHandler(factory, phone, accessToken));

    /// <summary>A client bound to one token; it expires with the token.</summary>
    public static HttpClient Authed(ApiFactory factory, string accessToken)
    {
        var client = factory.CreateClient();
        client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", accessToken);
        return client;
    }

    public static Guid ShopIdOf(string accessToken) =>
        Guid.Parse(new JsonWebToken(accessToken).GetClaim("shop").Value);
}
