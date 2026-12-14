using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Features.PublicOrders;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class OrderCodeTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    public sealed record OrderCodeDto(Guid DeviceId, string DeviceName, string Code, string Url);

    [Fact]
    public async Task Rotating_code_kills_the_old_one()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var device = await TestClients.CreateDeviceAsync(owner, await TestClients.CreateBranchAsync(owner));
        var anon = factory.CreateClient();

        var first = await IssueAsync(owner, device.Id);
        var second = await IssueAsync(owner, device.Id);

        Assert.NotEqual(first.Code, second.Code);
        Assert.Equal(HttpStatusCode.NotFound, (await anon.GetAsync($"/api/public/v1/o/{first.Code}/menu")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await anon.GetAsync($"/api/public/v1/o/{second.Code}/menu")).StatusCode);
    }

    [Fact]
    public async Task Deleting_code_makes_it_404()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var device = await TestClients.CreateDeviceAsync(owner, await TestClients.CreateBranchAsync(owner));
        var code = await IssueAsync(owner, device.Id);

        var r = await owner.DeleteAsync($"/api/v1/devices/{device.Id}/order-code");

        Assert.Equal(HttpStatusCode.NoContent, r.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await factory.CreateClient().GetAsync($"/api/public/v1/o/{code.Code}/menu")).StatusCode);
    }

    [Fact]
    public async Task Cashier_cannot_manage_codes_403()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        var device = await TestClients.CreateDeviceAsync(owner, branch);
        var (cashier, _, _) = await TestClients.AsRole(factory, owner, "Cashier");

        Assert.Equal(HttpStatusCode.Forbidden, (await cashier.PostAsync($"/api/v1/devices/{device.Id}/order-code", null)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await cashier.DeleteAsync($"/api/v1/devices/{device.Id}/order-code")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await cashier.GetAsync($"/api/v1/branches/{branch}/order-codes")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await cashier.PutAsJsonAsync($"/api/v1/branches/{branch}/qr-ordering", new { paused = true })).StatusCode);
    }

    [Fact]
    public async Task Other_shops_device_is_404_for_code_management()
    {
        var (a, _, _) = await TestClients.RegisterShopAsync(factory, "A");
        var (b, _, _) = await TestClients.RegisterShopAsync(factory, "B");
        var device = await TestClients.CreateDeviceAsync(a, await TestClients.CreateBranchAsync(a));

        Assert.Equal(HttpStatusCode.NotFound, (await b.PostAsync($"/api/v1/devices/{device.Id}/order-code", null)).StatusCode);
    }

    [Fact]
    public async Task Code_list_returns_printable_urls()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        var with = await TestClients.CreateDeviceAsync(owner, branch, "PS5-1");
        await TestClients.CreateDeviceAsync(owner, branch, "PS5-2");
        var issued = await IssueAsync(owner, with.Id);

        var list = await owner.GetFromJsonAsync<OrderCodeDto[]>($"/api/v1/branches/{branch}/order-codes");

        var row = Assert.Single(list!);
        Assert.Equal(with.Id, row.DeviceId);
        Assert.Equal("PS5-1", row.DeviceName);
        Assert.Equal(issued.Code, row.Code);
        Assert.EndsWith($"/o/{row.Code}", row.Url);
        Assert.StartsWith("http://localhost", row.Url);
    }

    [Fact]
    public async Task Pausing_requires_an_existing_branch()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);

        var r = await owner.PutAsJsonAsync($"/api/v1/branches/{Guid.NewGuid()}/qr-ordering", new { paused = true });

        Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
    }

    [Fact]
    public void New_codes_are_43_char_base64url_and_well_formed()
    {
        var code = OrderCode.New();

        Assert.Equal(43, code.Length);
        Assert.True(OrderCode.IsWellFormed(code));
        Assert.NotEqual(code, OrderCode.New());
    }

    [Theory]
    [InlineData("")]
    [InlineData("x")]
    [InlineData("abc+def/ghi=")]
    public void Malformed_codes_are_rejected(string code) => Assert.False(OrderCode.IsWellFormed(code));

    [Fact]
    public void Wrong_length_or_alphabet_is_rejected()
    {
        Assert.False(OrderCode.IsWellFormed(new string('a', 42)));
        Assert.False(OrderCode.IsWellFormed(new string('a', 44)));
        Assert.False(OrderCode.IsWellFormed(new string('a', 42) + "+"));
        Assert.True(OrderCode.IsWellFormed(new string('a', 42) + "-"));
    }

    internal static async Task<OrderCodeDto> IssueAsync(HttpClient manager, Guid deviceId)
    {
        var r = await manager.PostAsync($"/api/v1/devices/{deviceId}/order-code", null);
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<OrderCodeDto>())!;
    }
}
