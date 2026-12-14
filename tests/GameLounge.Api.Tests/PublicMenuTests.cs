using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using GameLounge.Api.Data;
using GameLounge.Api.Features.PublicOrders;
using GameLounge.Api.Tests.Support;
using Microsoft.AspNetCore.Http;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace GameLounge.Api.Tests;

public sealed class PublicLimitFactory : ApiFactory
{
    protected override int PublicPermitsPerMinute => 5;
}

public class PublicMenuTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private sealed record PublicProductDto(Guid Id, string Name, decimal Price, string? Category);
    private sealed record PublicMenuDto(string ShopName, string DeviceName, bool OrderingOpen, string? ClosedReason, PublicProductDto[] Products);
    private sealed record ProductRef(Guid Id);

    private static async Task<Guid> ProductAsync(HttpClient c, string name, decimal price, string? category = null)
    {
        var r = await c.PostAsJsonAsync("/api/v1/products", new { name, price, category });
        r.EnsureSuccessStatusCode();
        return (await r.Content.ReadFromJsonAsync<ProductRef>())!.Id;
    }

    private async Task<(HttpClient Owner, Guid Branch, DeviceDto Device, string Code)> SetupAsync(string shopName = "Test Shop")
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory, shopName);
        var branch = await TestClients.CreateBranchAsync(owner);
        var device = await TestClients.CreateDeviceAsync(owner, branch);
        return (owner, branch, device, (await OrderCodeTests.IssueAsync(owner, device.Id)).Code);
    }

    private Task<HttpResponseMessage> MenuAsync(string code) => factory.CreateClient().GetAsync($"/api/public/v1/o/{code}/menu");

    private async Task<PublicMenuDto> OpenMenuAsync(string code)
    {
        var r = await MenuAsync(code);
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<PublicMenuDto>())!;
    }

    [Fact]
    public async Task Menu_lists_only_this_shops_active_products()
    {
        var (owner, _, _, code) = await SetupAsync("Shop A");
        await ProductAsync(owner, "Tea", 5m, "Drinks");
        await ProductAsync(owner, "Pepsi", 15m, "Drinks");
        await ProductAsync(owner, "Chips", 10m, "Snacks");
        var dead = await ProductAsync(owner, "Old", 1m);
        await owner.PatchAsJsonAsync($"/api/v1/products/{dead}", new { isActive = false });
        var (b, _, _) = await TestClients.RegisterShopAsync(factory, "Shop B");
        await ProductAsync(b, "Secret", 99m);

        var menu = await OpenMenuAsync(code);

        Assert.Equal("Shop A", menu.ShopName);
        Assert.Equal("PS5-1", menu.DeviceName);
        Assert.Equal(["Pepsi", "Tea", "Chips"], menu.Products.Select(p => p.Name));
        Assert.Equal(15m, menu.Products[0].Price);
    }

    [Fact]
    public async Task Menu_closed_without_session()
    {
        var (_, _, _, code) = await SetupAsync();

        var menu = await OpenMenuAsync(code);

        Assert.False(menu.OrderingOpen);
        Assert.Equal("noSession", menu.ClosedReason);
    }

    [Fact]
    public async Task Menu_open_with_running_session()
    {
        var (owner, _, device, code) = await SetupAsync();
        await TestClients.StartSessionAsync(owner, device.Id);

        var menu = await OpenMenuAsync(code);

        Assert.True(menu.OrderingOpen);
        Assert.Null(menu.ClosedReason);
    }

    [Fact]
    public async Task Menu_closed_when_branch_paused()
    {
        var (owner, branch, device, code) = await SetupAsync();
        await TestClients.StartSessionAsync(owner, device.Id);

        var paused = await owner.PutAsJsonAsync($"/api/v1/branches/{branch}/qr-ordering", new { paused = true });
        Assert.Equal(HttpStatusCode.NoContent, paused.StatusCode);
        var menu = await OpenMenuAsync(code);
        Assert.False(menu.OrderingOpen);
        Assert.Equal("paused", menu.ClosedReason);

        await owner.PutAsJsonAsync($"/api/v1/branches/{branch}/qr-ordering", new { paused = false });
        Assert.True((await OpenMenuAsync(code)).OrderingOpen);
    }

    [Fact]
    public async Task Branch_list_reports_pause_flag()
    {
        var (owner, branch, _, _) = await SetupAsync();
        await owner.PutAsJsonAsync($"/api/v1/branches/{branch}/qr-ordering", new { paused = true });

        var list = await owner.GetFromJsonAsync<JsonElement>("/api/v1/branches");

        Assert.True(list.EnumerateArray().Single(b => b.GetProperty("id").GetGuid() == branch).GetProperty("qrOrderingPaused").GetBoolean());
    }

    [Theory]
    [InlineData("x")]
    [InlineData("not-a-real-code")]
    [InlineData("AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA")]
    public async Task Unknown_or_malformed_code_is_404(string code)
    {
        Assert.Equal(HttpStatusCode.NotFound, (await MenuAsync(code)).StatusCode);
    }

    [Fact]
    public async Task Malformed_code_404_without_db_hit()
    {
        Assert.Equal(HttpStatusCode.NotFound, (await MenuAsync("x")).StatusCode);
        Assert.False(OrderCode.IsWellFormed("x"));

        // ResolveAsync returns before touching the database: a context that cannot connect still answers null.
        var options = new DbContextOptionsBuilder<AppDbContext>()
            .UseNpgsql("Host=127.0.0.1;Port=1;Database=none;Timeout=1").Options;
        await using var db = new AppDbContext(options, new NoTenant(), TimeProvider.System);
        Assert.Null(await OrderCode.ResolveAsync(db, new DefaultHttpContext(), "x"));
    }

    [Fact]
    public async Task Resolve_sets_the_public_shop_and_menu_queries_stay_filtered()
    {
        var (owner, _, _, code) = await SetupAsync();
        var (otherOwner, _, _) = await TestClients.RegisterShopAsync(factory, "Other");
        var otherDevice = await TestClients.CreateDeviceAsync(otherOwner, await TestClients.CreateBranchAsync(otherOwner));
        var otherCode = (await OrderCodeTests.IssueAsync(otherOwner, otherDevice.Id)).Code;
        await ProductAsync(otherOwner, "OtherOnly", 7m);
        await ProductAsync(owner, "Mine", 3m);

        var menu = await OpenMenuAsync(code);
        var other = await OpenMenuAsync(otherCode);

        Assert.Equal(["Mine"], menu.Products.Select(p => p.Name));
        Assert.Equal(["OtherOnly"], other.Products.Select(p => p.Name));
        Assert.Equal("Other", other.ShopName);
    }

    [Fact]
    public async Task Bearer_token_of_another_shop_does_not_change_the_menu()
    {
        var (shopA, _, _) = await TestClients.RegisterShopAsync(factory, "Shop A");
        await ProductAsync(shopA, "OnlyA", 1m);
        var (shopB, _, _) = await TestClients.RegisterShopAsync(factory, "Shop B");
        var device = await TestClients.CreateDeviceAsync(shopB, await TestClients.CreateBranchAsync(shopB));
        var codeB = (await OrderCodeTests.IssueAsync(shopB, device.Id)).Code;
        await ProductAsync(shopB, "OnlyB", 2m);

        // The code decides the tenant, even when the caller sends another shop's token.
        var r = await shopA.GetAsync($"/api/public/v1/o/{codeB}/menu");

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var menu = (await r.Content.ReadFromJsonAsync<PublicMenuDto>())!;
        Assert.Equal("Shop B", menu.ShopName);
        Assert.Equal(["OnlyB"], menu.Products.Select(p => p.Name));
    }

    [Fact]
    public async Task Menu_has_no_staff_or_bill_fields()
    {
        var (owner, _, device, code) = await SetupAsync();
        await ProductAsync(owner, "Pepsi", 15m, "Drinks");
        await TestClients.StartSessionAsync(owner, device.Id);

        var json = JsonDocument.Parse(await (await MenuAsync(code)).Content.ReadAsStringAsync()).RootElement;

        Assert.Equal(["closedReason", "deviceName", "orderingOpen", "products", "shopName"],
            json.EnumerateObject().Select(p => p.Name).Order().ToArray());
        Assert.Equal(["category", "id", "name", "price"],
            json.GetProperty("products")[0].EnumerateObject().Select(p => p.Name).Order().ToArray());
    }

    private sealed class NoTenant : GameLounge.Api.Tenancy.ITenantContext
    {
        public Guid? ShopId => null;
    }
}

public class PublicRateLimitTests(PublicLimitFactory factory) : IClassFixture<PublicLimitFactory>
{
    [Fact]
    public async Task Public_menu_rate_limited_429()
    {
        var http = factory.CreateClient();

        for (var i = 0; i < 5; i++)
            Assert.Equal(HttpStatusCode.NotFound, (await http.GetAsync("/api/public/v1/o/x/menu")).StatusCode);
        var sixth = await http.GetAsync("/api/public/v1/o/x/menu");

        Assert.Equal(HttpStatusCode.TooManyRequests, sixth.StatusCode);
    }
}
