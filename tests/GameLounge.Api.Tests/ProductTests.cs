using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class ProductTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private sealed record ProductDto(Guid Id, string Name, decimal Price, string? Category, bool IsActive);
    private sealed record SessionItemDto(Guid ProductId, string Name, decimal UnitPrice, int Quantity);

    private async Task<(HttpClient Owner, SessionDto Session)> SetupAsync()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var device = await TestClients.CreateDeviceAsync(owner, await TestClients.CreateBranchAsync(owner));
        return (owner, await TestClients.StartSessionAsync(owner, device.Id));
    }

    private static async Task<ProductDto> CreateProductAsync(HttpClient c, string name = "Pepsi", decimal price = 15m)
    {
        var r = await c.PostAsJsonAsync("/api/v1/products", new { name, price, category = "Drinks" });
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<ProductDto>())!;
    }

    private static Task<HttpResponseMessage> AddItem(HttpClient c, Guid session, Guid product, int quantity) =>
        c.PostAsJsonAsync($"/api/v1/sessions/{session}/items", new { productId = product, quantity });

    [Fact]
    public async Task Item_snapshots_price_when_product_price_changes_later()
    {
        var (owner, s) = await SetupAsync();
        var pepsi = await CreateProductAsync(owner, price: 15m);

        await AddItem(owner, s.Id, pepsi.Id, 2);
        await owner.PatchAsJsonAsync($"/api/v1/products/{pepsi.Id}", new { price = 20m });

        Assert.Equal(30m, (await TestClients.BillAsync(owner, s.Id)).ItemsTotal);
    }

    [Fact]
    public async Task Bill_total_is_time_plus_items()
    {
        var (owner, s) = await SetupAsync();
        var pepsi = await CreateProductAsync(owner, price: 15m);
        await AddItem(owner, s.Id, pepsi.Id, 2);

        factory.Clock.Advance(TimeSpan.FromMinutes(30));
        var bill = await TestClients.BillAsync(owner, s.Id);

        Assert.Equal(10m, bill.TimeCost);
        Assert.Equal(30m, bill.ItemsTotal);
        Assert.Equal(40m, bill.Total);
    }

    [Fact]
    public async Task Adding_same_product_twice_merges_quantity()
    {
        var (owner, s) = await SetupAsync();
        var pepsi = await CreateProductAsync(owner);

        await AddItem(owner, s.Id, pepsi.Id, 1);
        var r = await AddItem(owner, s.Id, pepsi.Id, 2);

        var items = (await r.Content.ReadFromJsonAsync<SessionItemDto[]>())!;
        var item = Assert.Single(items);
        Assert.Equal(3, item.Quantity);
    }

    [Fact]
    public async Task Removing_more_than_added_clamps_to_zero()
    {
        var (owner, s) = await SetupAsync();
        var pepsi = await CreateProductAsync(owner);
        await AddItem(owner, s.Id, pepsi.Id, 2);

        var r = await AddItem(owner, s.Id, pepsi.Id, -5);

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Empty((await r.Content.ReadFromJsonAsync<SessionItemDto[]>())!);
        Assert.Equal(0m, (await TestClients.BillAsync(owner, s.Id)).ItemsTotal);
    }

    [Fact]
    public async Task Cashier_can_add_items_but_cannot_create_product_403()
    {
        var (owner, s) = await SetupAsync();
        var pepsi = await CreateProductAsync(owner);
        var (cashier, _, _) = await TestClients.AsRole(factory, owner, "Cashier");

        var create = await cashier.PostAsJsonAsync("/api/v1/products", new { name = "X", price = 1m });
        var add = await AddItem(cashier, s.Id, pepsi.Id, 1);

        Assert.Equal(HttpStatusCode.Forbidden, create.StatusCode);
        Assert.Equal(HttpStatusCode.OK, add.StatusCode);
    }

    [Fact]
    public async Task Inactive_product_cannot_be_added_422()
    {
        var (owner, s) = await SetupAsync();
        var pepsi = await CreateProductAsync(owner);
        await owner.PatchAsJsonAsync($"/api/v1/products/{pepsi.Id}", new { isActive = false });

        Assert.Equal((HttpStatusCode)422, (await AddItem(owner, s.Id, pepsi.Id, 1)).StatusCode);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(101)]
    public async Task Invalid_quantity_422(int quantity)
    {
        var (owner, s) = await SetupAsync();
        var pepsi = await CreateProductAsync(owner);

        Assert.Equal((HttpStatusCode)422, (await AddItem(owner, s.Id, pepsi.Id, quantity)).StatusCode);
    }

    [Fact]
    public async Task Negative_price_422()
    {
        var (owner, _) = await SetupAsync();

        var r = await owner.PostAsJsonAsync("/api/v1/products", new { name = "X", price = -1m });

        Assert.Equal((HttpStatusCode)422, r.StatusCode);
    }

    [Fact]
    public async Task Other_shops_product_cannot_be_added_and_is_not_listed()
    {
        var (owner, s) = await SetupAsync();
        var (other, _, _) = await TestClients.RegisterShopAsync(factory);
        var foreign = await CreateProductAsync(other, "Foreign");

        var add = await AddItem(owner, s.Id, foreign.Id, 1);
        var list = await owner.GetFromJsonAsync<ProductDto[]>("/api/v1/products");

        Assert.Equal((HttpStatusCode)422, add.StatusCode);
        Assert.DoesNotContain(list!, p => p.Id == foreign.Id);
    }
}
