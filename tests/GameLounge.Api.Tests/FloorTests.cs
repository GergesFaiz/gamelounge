using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public sealed record ActiveSessionDto(Guid SessionId, string Status, string Mode, int Controllers, SegmentDto[] Segments);
public sealed record DeviceStateDto(Guid DeviceId, string Name, string Kind, string Status, ActiveSessionDto? Session);
public sealed record FloorDto(DateTimeOffset ServerNowUtc, DeviceStateDto[] Devices);

public class FloorTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    [Fact]
    public async Task Floor_returns_server_time_and_all_segments()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        var busy = await TestClients.CreateDeviceAsync(owner, branch, "A-busy");
        var idle = await TestClients.CreateDeviceAsync(owner, branch, "B-idle");
        var off = await TestClients.CreateDeviceAsync(owner, branch, "C-off");
        (await owner.PatchAsJsonAsync($"/api/v1/devices/{off.Id}", new { isActive = false })).EnsureSuccessStatusCode();
        var s = await TestClients.StartSessionAsync(owner, busy.Id);
        factory.Clock.Advance(TimeSpan.FromMinutes(10));
        (await owner.PostAsync($"/api/v1/sessions/{s.Id}/mode", JsonContent.Create(new { mode = "multi" }))).EnsureSuccessStatusCode();
        factory.Clock.Advance(TimeSpan.FromMinutes(5));
        var (cashier, _, _) = await TestClients.AsRole(factory, owner, "Cashier");

        var floor = (await cashier.GetFromJsonAsync<FloorDto>($"/api/v1/branches/{branch}/floor"))!;

        Assert.Equal(factory.Clock.GetUtcNow(), floor.ServerNowUtc);
        Assert.Equal(["A-busy", "B-idle", "C-off"], floor.Devices.Select(d => d.Name));
        var running = floor.Devices[0];
        Assert.Equal(("Running", "Ps5"), (running.Status, running.Kind));
        Assert.Equal(s.Id, running.Session!.SessionId);
        Assert.Equal(2, running.Session.Segments.Length);
        Assert.Null(running.Session.Segments[1].EndedAtUtc);
        Assert.Equal(("Available", (ActiveSessionDto?)null), (floor.Devices[1].Status, floor.Devices[1].Session));
        Assert.Equal("Disabled", floor.Devices[2].Status);
    }

    [Fact]
    public async Task Paused_session_shows_paused()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        var device = await TestClients.CreateDeviceAsync(owner, branch);
        var s = await TestClients.StartSessionAsync(owner, device.Id);
        (await owner.PostAsync($"/api/v1/sessions/{s.Id}/pause", null)).EnsureSuccessStatusCode();

        var floor = (await owner.GetFromJsonAsync<FloorDto>($"/api/v1/branches/{branch}/floor"))!;

        Assert.Equal("Paused", Assert.Single(floor.Devices).Status);
    }

    [Fact]
    public async Task Floor_for_other_shops_branch_404()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        var (other, _, _) = await TestClients.RegisterShopAsync(factory);

        Assert.Equal(HttpStatusCode.NotFound, (await other.GetAsync($"/api/v1/branches/{branch}/floor")).StatusCode);
    }
}
