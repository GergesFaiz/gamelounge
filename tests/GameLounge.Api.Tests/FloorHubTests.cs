using System.Net;
using System.Net.Http.Json;
using System.Threading.Channels;
using GameLounge.Api.Tests.Support;
using Microsoft.AspNetCore.Http.Connections;
using Microsoft.AspNetCore.SignalR;
using Microsoft.AspNetCore.SignalR.Client;

namespace GameLounge.Api.Tests;

public class FloorHubTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static readonly TimeSpan Wait = TimeSpan.FromSeconds(10);

    private async Task<(HttpClient Owner, string Token, Guid Branch)> ShopAsync()
    {
        var phone = TestClients.NewPhone();
        var r = await factory.CreateClient().PostAsJsonAsync("/api/v1/auth/register-shop",
            new { shopName = "Hub shop", ownerName = "Owner", phone, password = TestClients.Password });
        r.EnsureSuccessStatusCode();
        var tokens = (await r.Content.ReadFromJsonAsync<AuthTokens>())!;
        var owner = TestClients.Staying(factory, phone, tokens.AccessToken);
        return (owner, tokens.AccessToken, await TestClients.CreateBranchAsync(owner));
    }

    private HubConnection Connect(string? token) =>
        new HubConnectionBuilder()
            .WithUrl(new Uri(factory.Server.BaseAddress, "/hubs/floor"), o =>
            {
                o.Transports = HttpTransportType.LongPolling;
                o.HttpMessageHandlerFactory = _ => factory.Server.CreateHandler();
                if (token is not null) o.AccessTokenProvider = () => Task.FromResult<string?>(token);
            })
            .Build();

    private static Channel<DeviceStateDto> Listen(HubConnection c)
    {
        var ch = Channel.CreateUnbounded<DeviceStateDto>();
        c.On<DeviceStateDto>("DeviceStateChanged", d => ch.Writer.TryWrite(d));
        return ch;
    }

    [Fact]
    public async Task Unauthenticated_connection_rejected()
    {
        await using var c = Connect(null);

        var ex = await Assert.ThrowsAsync<HttpRequestException>(() => c.StartAsync());
        Assert.Equal(HttpStatusCode.Unauthorized, ex.StatusCode);
    }

    [Fact]
    public async Task Token_in_access_token_query_is_accepted_for_hub()
    {
        var (_, token, _) = await ShopAsync();
        var http = factory.CreateClient();

        var withToken = await http.PostAsync($"/hubs/floor/negotiate?negotiateVersion=1&access_token={token}", null);
        var withoutToken = await http.PostAsync("/hubs/floor/negotiate?negotiateVersion=1", null);
        var onApi = await http.GetAsync($"/api/v1/me?access_token={token}");

        Assert.Equal(HttpStatusCode.OK, withToken.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, withoutToken.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, onApi.StatusCode); // query tokens only for the hub
    }

    [Fact]
    public async Task Join_other_shops_branch_fails()
    {
        var (_, tokenA, _) = await ShopAsync();
        var (_, _, branchB) = await ShopAsync();
        await using var c = Connect(tokenA);
        await c.StartAsync();

        await Assert.ThrowsAsync<HubException>(() => c.InvokeAsync("JoinBranch", branchB));
    }

    [Fact]
    public async Task Start_session_pushes_DeviceStateChanged_to_joined_client()
    {
        var (owner, token, branch) = await ShopAsync();
        var device = await TestClients.CreateDeviceAsync(owner, branch);
        await using var c = Connect(token);
        var events = Listen(c);
        await c.StartAsync();
        await c.InvokeAsync("JoinBranch", branch);

        var s = await TestClients.StartSessionAsync(owner, device.Id);

        using var cts = new CancellationTokenSource(Wait);
        var e = await events.Reader.ReadAsync(cts.Token);
        Assert.Equal((device.Id, "Running", s.Id), (e.DeviceId, e.Status, e.Session!.SessionId));
    }

    [Fact]
    public async Task Shift_open_pushes_ShiftChanged()
    {
        var (owner, token, branch) = await ShopAsync();
        await using var c = Connect(token);
        var ch = Channel.CreateUnbounded<ShiftSummaryDto?>();
        c.On<ShiftSummaryDto?>("ShiftChanged", s => ch.Writer.TryWrite(s));
        await c.StartAsync();
        await c.InvokeAsync("JoinBranch", branch);

        await TestClients.OpenShiftAsync(owner, branch, 75m);

        using var cts = new CancellationTokenSource(Wait);
        Assert.Equal(75m, (await ch.Reader.ReadAsync(cts.Token))!.OpeningCash);
    }

    [Fact]
    public async Task Client_of_shop_B_receives_nothing_from_shop_A()
    {
        var (ownerA, tokenA, branchA) = await ShopAsync();
        var (_, tokenB, branchB) = await ShopAsync();
        var deviceA = await TestClients.CreateDeviceAsync(ownerA, branchA);
        await using var a = Connect(tokenA);
        await using var b = Connect(tokenB);
        var eventsA = Listen(a);
        var eventsB = Listen(b);
        await a.StartAsync();
        await b.StartAsync();
        await a.InvokeAsync("JoinBranch", branchA);
        await b.InvokeAsync("JoinBranch", branchB);

        await TestClients.StartSessionAsync(ownerA, deviceA.Id);

        using var cts = new CancellationTokenSource(Wait);
        await eventsA.Reader.ReadAsync(cts.Token); // A got it, so delivery has happened
        await Task.Delay(300);
        Assert.False(eventsB.Reader.TryRead(out _));
    }
}
