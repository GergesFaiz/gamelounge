using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class SessionTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private async Task<(HttpClient Owner, Guid Branch, DeviceDto Device)> SetupAsync(decimal single = 20m, decimal multi = 30m)
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        var device = await TestClients.CreateDeviceAsync(owner, branch, "PS5-1", "Ps5", single, multi);
        return (owner, branch, device);
    }

    private static Task<HttpResponseMessage> Post(HttpClient c, Guid sessionId, string action, object? body = null) =>
        c.PostAsJsonAsync($"/api/v1/sessions/{sessionId}/{action}", body ?? new { });

    [Fact]
    public async Task Start_opens_segment_with_snapshot_rate()
    {
        var (owner, _, device) = await SetupAsync();
        var (cashier, _, _) = await TestClients.AsRole(factory, owner, "Cashier");

        var r = await cashier.PostAsJsonAsync($"/api/v1/devices/{device.Id}/sessions",
            new { sessionId = Guid.NewGuid(), mode = "single", controllers = 2 });

        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        var s = (await r.Content.ReadFromJsonAsync<SessionDto>())!;
        Assert.Equal("Running", s.Status);
        var seg = Assert.Single(s.Segments);
        Assert.Equal(20m, seg.RatePerHour);
        Assert.Equal("Single", seg.Mode);
        Assert.Null(seg.EndedAtUtc);
        Assert.Equal(factory.Clock.GetUtcNow(), seg.StartedAtUtc);
    }

    [Fact]
    public async Task Start_with_same_sessionId_twice_is_idempotent()
    {
        var (owner, _, device) = await SetupAsync();
        var body = new { sessionId = Guid.NewGuid(), mode = "single", controllers = 2 };

        var first = await owner.PostAsJsonAsync($"/api/v1/devices/{device.Id}/sessions", body);
        var second = await owner.PostAsJsonAsync($"/api/v1/devices/{device.Id}/sessions", body);

        Assert.Equal(HttpStatusCode.Created, first.StatusCode);
        Assert.Equal(HttpStatusCode.OK, second.StatusCode);
        var s = (await second.Content.ReadFromJsonAsync<SessionDto>())!;
        Assert.Equal(body.sessionId, s.Id);
        Assert.Single(s.Segments);
    }

    [Fact]
    public async Task Two_parallel_starts_on_one_device_give_one_201_and_one_409()
    {
        var (owner, _, device) = await SetupAsync();
        var (c1, _, _) = await TestClients.AsRole(factory, owner, "Cashier");
        var (c2, _, _) = await TestClients.AsRole(factory, owner, "Cashier");

        var results = await Task.WhenAll(
            c1.PostAsJsonAsync($"/api/v1/devices/{device.Id}/sessions", new { sessionId = Guid.NewGuid(), mode = "single", controllers = 2 }),
            c2.PostAsJsonAsync($"/api/v1/devices/{device.Id}/sessions", new { sessionId = Guid.NewGuid(), mode = "single", controllers = 2 }));

        Assert.Equal(
            new[] { HttpStatusCode.Created, HttpStatusCode.Conflict },
            results.Select(r => r.StatusCode).OrderBy(c => (int)c).ToArray());
    }

    [Fact]
    public async Task Start_on_busy_device_409()
    {
        var (owner, _, device) = await SetupAsync();
        await TestClients.StartSessionAsync(owner, device.Id);

        var r = await owner.PostAsJsonAsync($"/api/v1/devices/{device.Id}/sessions",
            new { sessionId = Guid.NewGuid(), mode = "single", controllers = 2 });

        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
    }

    [Fact]
    public async Task Start_on_disabled_device_422()
    {
        var (owner, _, device) = await SetupAsync();
        await owner.PatchAsJsonAsync($"/api/v1/devices/{device.Id}", new { isActive = false });

        var r = await owner.PostAsJsonAsync($"/api/v1/devices/{device.Id}/sessions",
            new { sessionId = Guid.NewGuid(), mode = "single", controllers = 2 });

        Assert.Equal((HttpStatusCode)422, r.StatusCode);
    }

    [Theory]
    [InlineData("single", 0)]
    [InlineData("single", 9)]
    [InlineData("party", 2)]
    public async Task Start_with_invalid_mode_or_controllers_422(string mode, int controllers)
    {
        var (owner, _, device) = await SetupAsync();

        var r = await owner.PostAsJsonAsync($"/api/v1/devices/{device.Id}/sessions",
            new { sessionId = Guid.NewGuid(), mode, controllers });

        Assert.Equal((HttpStatusCode)422, r.StatusCode);
    }

    [Fact]
    public async Task Pause_then_resume_excludes_paused_time_from_bill()
    {
        var (owner, _, device) = await SetupAsync();
        var s = await TestClients.StartSessionAsync(owner, device.Id);

        factory.Clock.Advance(TimeSpan.FromMinutes(10));
        Assert.Equal(HttpStatusCode.OK, (await Post(owner, s.Id, "pause")).StatusCode);
        factory.Clock.Advance(TimeSpan.FromMinutes(10));
        Assert.Equal(HttpStatusCode.OK, (await Post(owner, s.Id, "resume")).StatusCode);
        factory.Clock.Advance(TimeSpan.FromMinutes(10));

        Assert.Equal(7m, (await TestClients.BillAsync(owner, s.Id)).TimeCost);
    }

    [Fact]
    public async Task Paused_session_bill_does_not_grow()
    {
        var (owner, _, device) = await SetupAsync();
        var s = await TestClients.StartSessionAsync(owner, device.Id);
        factory.Clock.Advance(TimeSpan.FromMinutes(30));
        await Post(owner, s.Id, "pause");

        factory.Clock.Advance(TimeSpan.FromHours(2));

        Assert.Equal(10m, (await TestClients.BillAsync(owner, s.Id)).TimeCost);
    }

    [Fact]
    public async Task Pause_on_paused_409()
    {
        var (owner, _, device) = await SetupAsync();
        var s = await TestClients.StartSessionAsync(owner, device.Id);
        await Post(owner, s.Id, "pause");

        Assert.Equal(HttpStatusCode.Conflict, (await Post(owner, s.Id, "pause")).StatusCode);
    }

    [Fact]
    public async Task Resume_on_running_409()
    {
        var (owner, _, device) = await SetupAsync();
        var s = await TestClients.StartSessionAsync(owner, device.Id);

        Assert.Equal(HttpStatusCode.Conflict, (await Post(owner, s.Id, "resume")).StatusCode);
    }

    [Fact]
    public async Task Mode_change_snapshots_new_rate()
    {
        var (owner, _, device) = await SetupAsync(20m, 30m);
        var s = await TestClients.StartSessionAsync(owner, device.Id);

        factory.Clock.Advance(TimeSpan.FromMinutes(30));
        var r = await Post(owner, s.Id, "mode", new { mode = "multi" });
        factory.Clock.Advance(TimeSpan.FromMinutes(30));

        var updated = (await r.Content.ReadFromJsonAsync<SessionDto>())!;
        Assert.Equal("Multi", updated.Mode);
        Assert.Equal(new[] { 20m, 30m }, updated.Segments.Select(x => x.RatePerHour).ToArray());
        Assert.Equal(25m, (await TestClients.BillAsync(owner, s.Id)).TimeCost);
    }

    [Fact]
    public async Task Move_keeps_history_and_bills_each_rate()
    {
        var (owner, branch, ps4) = await SetupAsync(20m, 30m);
        var ps5 = await TestClients.CreateDeviceAsync(owner, branch, "PS5-VIP", "Ps5", 40m, 60m);
        var s = await TestClients.StartSessionAsync(owner, ps4.Id);

        factory.Clock.Advance(TimeSpan.FromMinutes(30));
        var r = await Post(owner, s.Id, "move", new { deviceId = ps5.Id });
        factory.Clock.Advance(TimeSpan.FromMinutes(30));

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var moved = (await r.Content.ReadFromJsonAsync<SessionDto>())!;
        Assert.Equal(ps5.Id, moved.DeviceId);
        Assert.Equal(30m, (await TestClients.BillAsync(owner, s.Id)).TimeCost);
        // the old device is free again
        await TestClients.StartSessionAsync(owner, ps4.Id);
    }

    [Fact]
    public async Task Move_to_busy_device_409()
    {
        var (owner, branch, a) = await SetupAsync();
        var b = await TestClients.CreateDeviceAsync(owner, branch, "PS5-2");
        var s = await TestClients.StartSessionAsync(owner, a.Id);
        await TestClients.StartSessionAsync(owner, b.Id);

        var r = await Post(owner, s.Id, "move", new { deviceId = b.Id });

        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
    }

    [Fact]
    public async Task Move_to_device_in_another_branch_422()
    {
        var (owner, _, a) = await SetupAsync();
        var otherBranch = await TestClients.CreateBranchAsync(owner, "Other");
        var b = await TestClients.CreateDeviceAsync(owner, otherBranch, "PS5-X");
        var s = await TestClients.StartSessionAsync(owner, a.Id);

        var r = await Post(owner, s.Id, "move", new { deviceId = b.Id });

        Assert.Equal((HttpStatusCode)422, r.StatusCode);
    }

    [Fact]
    public async Task Rate_edit_mid_session_does_not_change_running_segment()
    {
        var (owner, _, device) = await SetupAsync(20m, 30m);
        var s = await TestClients.StartSessionAsync(owner, device.Id);

        factory.Clock.Advance(TimeSpan.FromMinutes(15));
        await owner.PutAsJsonAsync($"/api/v1/devices/{device.Id}/rates", new { single = 100m, multi = 100m });
        factory.Clock.Advance(TimeSpan.FromMinutes(15));

        Assert.Equal(10m, (await TestClients.BillAsync(owner, s.Id)).TimeCost);
    }

    [Fact]
    public async Task Resume_after_rate_change_keeps_session_rate()
    {
        var (owner, _, device) = await SetupAsync(20m, 30m);
        var s = await TestClients.StartSessionAsync(owner, device.Id);
        factory.Clock.Advance(TimeSpan.FromMinutes(15));
        await Post(owner, s.Id, "pause");
        await owner.PutAsJsonAsync($"/api/v1/devices/{device.Id}/rates", new { single = 100m, multi = 100m });

        var r = await Post(owner, s.Id, "resume");
        factory.Clock.Advance(TimeSpan.FromMinutes(15));

        var resumed = (await r.Content.ReadFromJsonAsync<SessionDto>())!;
        Assert.Equal(20m, resumed.Segments.Last().RatePerHour);
        Assert.Equal(10m, (await TestClients.BillAsync(owner, s.Id)).TimeCost);
    }

    [Fact]
    public async Task Other_shops_session_returns_404()
    {
        var (owner, _, device) = await SetupAsync();
        var s = await TestClients.StartSessionAsync(owner, device.Id);
        var (other, _, _) = await TestClients.RegisterShopAsync(factory);

        Assert.Equal(HttpStatusCode.NotFound, (await other.GetAsync($"/api/v1/sessions/{s.Id}/bill")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await Post(other, s.Id, "pause")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await other.PostAsJsonAsync($"/api/v1/devices/{device.Id}/sessions",
            new { sessionId = Guid.NewGuid(), mode = "single", controllers = 2 })).StatusCode);
    }

    [Fact]
    public async Task Bill_reports_server_time()
    {
        var (owner, _, device) = await SetupAsync();
        var s = await TestClients.StartSessionAsync(owner, device.Id);

        var bill = await TestClients.BillAsync(owner, s.Id);

        Assert.Equal(factory.Clock.GetUtcNow(), bill.ServerNowUtc);
        Assert.Equal(bill.TimeCost + bill.ItemsTotal - bill.Discount, bill.Total);
    }
}
