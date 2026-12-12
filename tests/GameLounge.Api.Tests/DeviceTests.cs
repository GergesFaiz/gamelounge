using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class DeviceTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    [Fact]
    public async Task Manager_creates_device_with_rates()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        var (manager, _, _) = await TestClients.AsRole(factory, owner, "Manager");

        var device = await TestClients.CreateDeviceAsync(manager, branch, "PS4-1", "Ps4", 20m, 30m);
        var list = await manager.GetFromJsonAsync<DeviceDto[]>($"/api/v1/branches/{branch}/devices");

        Assert.Equal("Ps4", device.Kind);
        Assert.Equal(20m, device.SingleRatePerHour);
        Assert.Equal(30m, device.MultiRatePerHour);
        Assert.Contains(list!, d => d.Id == device.Id && d.IsActive);
    }

    [Fact]
    public async Task Cashier_cannot_create_device_403()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        var (cashier, _, _) = await TestClients.AsRole(factory, owner, "Cashier");

        var r = await cashier.PostAsJsonAsync($"/api/v1/branches/{branch}/devices", new { name = "X", kind = "Ps5" });

        Assert.Equal(HttpStatusCode.Forbidden, r.StatusCode);
    }

    [Fact]
    public async Task Cashier_can_list_devices()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        await TestClients.CreateDeviceAsync(owner, branch);
        var (cashier, _, _) = await TestClients.AsRole(factory, owner, "Cashier");

        var list = await cashier.GetFromJsonAsync<DeviceDto[]>($"/api/v1/branches/{branch}/devices");

        Assert.Single(list!);
    }

    [Fact]
    public async Task Duplicate_name_in_branch_409()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        await TestClients.CreateDeviceAsync(owner, branch, "PS5-1");

        var r = await owner.PostAsJsonAsync($"/api/v1/branches/{branch}/devices", new { name = "PS5-1", kind = "Ps5" });

        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
    }

    [Fact]
    public async Task Same_name_in_different_branch_is_allowed()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var b1 = await TestClients.CreateBranchAsync(owner, "One");
        var b2 = await TestClients.CreateBranchAsync(owner, "Two");
        await TestClients.CreateDeviceAsync(owner, b1, "PS5-1");

        var r = await owner.PostAsJsonAsync($"/api/v1/branches/{b2}/devices", new { name = "PS5-1", kind = "Ps5" });

        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
    }

    [Theory]
    [InlineData(-1, 30)]
    [InlineData(20, -0.01)]
    [InlineData(10001, 30)]
    public async Task Rate_out_of_range_422(decimal single, decimal multi)
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        var device = await TestClients.CreateDeviceAsync(owner, branch);

        var r = await owner.PutAsJsonAsync($"/api/v1/devices/{device.Id}/rates", new { single, multi });

        Assert.Equal((HttpStatusCode)422, r.StatusCode);
    }

    [Fact]
    public async Task Unknown_kind_422()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);

        var r = await owner.PostAsJsonAsync($"/api/v1/branches/{branch}/devices", new { name = "X", kind = "Xbox" });

        Assert.Equal((HttpStatusCode)422, r.StatusCode);
    }

    [Fact]
    public async Task Other_shops_branch_returns_404()
    {
        var (a, _, _) = await TestClients.RegisterShopAsync(factory);
        var (b, _, _) = await TestClients.RegisterShopAsync(factory);
        var branchOfA = await TestClients.CreateBranchAsync(a);

        var create = await b.PostAsJsonAsync($"/api/v1/branches/{branchOfA}/devices", new { name = "X", kind = "Ps5" });
        var list = await b.GetAsync($"/api/v1/branches/{branchOfA}/devices");

        Assert.Equal(HttpStatusCode.NotFound, create.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, list.StatusCode);
    }

    [Fact]
    public async Task Other_shops_device_rates_and_patch_return_404()
    {
        var (a, _, _) = await TestClients.RegisterShopAsync(factory);
        var (b, _, _) = await TestClients.RegisterShopAsync(factory);
        var device = await TestClients.CreateDeviceAsync(a, await TestClients.CreateBranchAsync(a));

        var rates = await b.PutAsJsonAsync($"/api/v1/devices/{device.Id}/rates", new { single = 1m, multi = 1m });
        var patch = await b.PatchAsJsonAsync($"/api/v1/devices/{device.Id}", new { isActive = false });

        Assert.Equal(HttpStatusCode.NotFound, rates.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, patch.StatusCode);
    }

    [Fact]
    public async Task Patch_disables_and_renames_device()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var device = await TestClients.CreateDeviceAsync(owner, await TestClients.CreateBranchAsync(owner));

        var r = await owner.PatchAsJsonAsync($"/api/v1/devices/{device.Id}", new { name = "PS5-VIP", isActive = false });
        var updated = (await r.Content.ReadFromJsonAsync<DeviceDto>())!;

        Assert.Equal("PS5-VIP", updated.Name);
        Assert.False(updated.IsActive);
    }
}
