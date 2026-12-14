using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class SaleTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private sealed record SaleLineDto(Guid ProductId, string Name, decimal UnitPrice, int Quantity);
    private sealed record SaleDto(Guid Id, Guid BranchId, decimal Total, decimal Paid, decimal Change, DateTimeOffset CreatedAtUtc, SaleLineDto[] Lines);
    private sealed record ProductRef(Guid Id);
    private sealed record RevenueRow(string Key, decimal Total, int Sessions, int Sales);
    private sealed record RevenueReport(RevenueRow[] Rows, decimal GrandTotal);

    private static async Task<Guid> ProductAsync(HttpClient c, string name, decimal price)
    {
        var r = await c.PostAsJsonAsync("/api/v1/products", new { name, price });
        r.EnsureSuccessStatusCode();
        return (await r.Content.ReadFromJsonAsync<ProductRef>())!.Id;
    }

    private async Task<(HttpClient Owner, Guid Branch, Guid Pepsi)> SetupAsync(bool openShift = true)
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        if (openShift) await TestClients.OpenShiftAsync(owner, branch, 100m);
        return (owner, branch, await ProductAsync(owner, "Pepsi", 15m));
    }

    private static Task<HttpResponseMessage> Sell(HttpClient c, Guid branch, Guid? saleId, (Guid Product, int Quantity)[] lines,
        decimal discount = 0m, params (string Method, decimal Amount)[] payments) =>
        c.PostAsJsonAsync($"/api/v1/branches/{branch}/sales", new
        {
            saleId = saleId ?? Guid.NewGuid(),
            lines = lines.Select(l => new { productId = l.Product, quantity = l.Quantity }),
            discount,
            payments = payments.Select(p => new { method = p.Method, amount = p.Amount }),
        });

    private static async Task<decimal> ExpectedCashAsync(HttpClient c, Guid branch) =>
        (await c.GetFromJsonAsync<ShiftDto>($"/api/v1/branches/{branch}/shifts/current"))!.ExpectedCash;

    [Fact]
    public async Task Cash_sale_moves_expected_cash_by_its_total()
    {
        var (owner, branch, pepsi) = await SetupAsync();

        var r = await Sell(owner, branch, null, [(pepsi, 2)], 0m, ("Cash", 50m));

        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        var sale = (await r.Content.ReadFromJsonAsync<SaleDto>())!;
        Assert.Equal(30m, sale.Total);
        Assert.Equal(50m, sale.Paid);
        Assert.Equal(20m, sale.Change);
        Assert.Equal(branch, sale.BranchId);
        Assert.Equal(130m, await ExpectedCashAsync(owner, branch));
    }

    [Fact]
    public async Task Sale_without_open_shift_409()
    {
        var (owner, branch, pepsi) = await SetupAsync(openShift: false);

        Assert.Equal(HttpStatusCode.Conflict, (await Sell(owner, branch, null, [(pepsi, 1)], 0m, ("Cash", 15m))).StatusCode);
    }

    [Fact]
    public async Task Repeating_sale_id_returns_the_same_sale()
    {
        var (owner, branch, pepsi) = await SetupAsync();
        var id = Guid.NewGuid();

        var first = await Sell(owner, branch, id, [(pepsi, 2)], 0m, ("Cash", 50m));
        var second = await Sell(owner, branch, id, [(pepsi, 2)], 0m, ("Cash", 50m));

        Assert.Equal(HttpStatusCode.Created, first.StatusCode);
        Assert.Equal(HttpStatusCode.OK, second.StatusCode);
        var a = (await first.Content.ReadFromJsonAsync<SaleDto>())!;
        var b = (await second.Content.ReadFromJsonAsync<SaleDto>())!;
        Assert.Equal(a.Id, b.Id);
        Assert.Equal(a.Total, b.Total);
        Assert.Equal(a.Change, b.Change);
        Assert.Equal(a.CreatedAtUtc, b.CreatedAtUtc);
        Assert.Equal(130m, await ExpectedCashAsync(owner, branch));
    }

    [Fact]
    public async Task Parallel_identical_sales_create_one_sale()
    {
        var (owner, branch, pepsi) = await SetupAsync();
        var id = Guid.NewGuid();

        var results = await Task.WhenAll(Enumerable.Range(0, 4).Select(_ => Sell(owner, branch, id, [(pepsi, 1)], 0m, ("Cash", 15m))));

        Assert.All(results, r => Assert.True(r.StatusCode is HttpStatusCode.Created or HttpStatusCode.OK, r.StatusCode.ToString()));
        Assert.Equal(115m, await ExpectedCashAsync(owner, branch));
    }

    [Fact]
    public async Task Inactive_or_unknown_product_422()
    {
        var (owner, branch, pepsi) = await SetupAsync();
        var off = await ProductAsync(owner, "Off", 5m);
        (await owner.PatchAsJsonAsync($"/api/v1/products/{off}", new { isActive = false })).EnsureSuccessStatusCode();

        Assert.Equal((HttpStatusCode)422, (await Sell(owner, branch, null, [(off, 1)], 0m, ("Cash", 5m))).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await Sell(owner, branch, null, [(Guid.NewGuid(), 1)], 0m, ("Cash", 5m))).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await Sell(owner, branch, null, [(pepsi, 1), (off, 1)], 0m, ("Cash", 20m))).StatusCode);
    }

    [Fact]
    public async Task Other_shops_product_422()
    {
        var (owner, branch, _) = await SetupAsync();
        var (other, _, _) = await TestClients.RegisterShopAsync(factory);
        var foreign = await ProductAsync(other, "Foreign", 5m);

        Assert.Equal((HttpStatusCode)422, (await Sell(owner, branch, null, [(foreign, 1)], 0m, ("Cash", 5m))).StatusCode);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(-1)]
    [InlineData(101)]
    public async Task Quantity_out_of_1_to_100_422(int quantity)
    {
        var (owner, branch, pepsi) = await SetupAsync();

        Assert.Equal((HttpStatusCode)422, (await Sell(owner, branch, null, [(pepsi, quantity)], 0m, ("Cash", 5000m))).StatusCode);
    }

    [Fact]
    public async Task Cashier_discount_403()
    {
        var (owner, branch, pepsi) = await SetupAsync();
        var (cashier, _, _) = await TestClients.AsRole(factory, owner, "Cashier");

        Assert.Equal(HttpStatusCode.Forbidden, (await Sell(cashier, branch, null, [(pepsi, 2)], 5m, ("Cash", 25m))).StatusCode);
    }

    [Fact]
    public async Task Manager_discount_reduces_total()
    {
        var (owner, branch, pepsi) = await SetupAsync();
        var (manager, _, _) = await TestClients.AsRole(factory, owner, "Manager");

        var r = await Sell(manager, branch, null, [(pepsi, 2)], 5m, ("Cash", 25m));

        Assert.Equal(25m, (await r.Content.ReadFromJsonAsync<SaleDto>())!.Total);
    }

    [Fact]
    public async Task NonCash_over_total_422()
    {
        var (owner, branch, pepsi) = await SetupAsync();

        Assert.Equal((HttpStatusCode)422, (await Sell(owner, branch, null, [(pepsi, 1)], 0m, ("InstaPay", 20m))).StatusCode);
    }

    [Fact]
    public async Task Paid_less_than_total_422()
    {
        var (owner, branch, pepsi) = await SetupAsync();

        Assert.Equal((HttpStatusCode)422, (await Sell(owner, branch, null, [(pepsi, 2)], 0m, ("Cash", 29m))).StatusCode);
    }

    [Fact]
    public async Task Same_product_lines_merge()
    {
        var (owner, branch, pepsi) = await SetupAsync();

        var r = await Sell(owner, branch, null, [(pepsi, 1), (pepsi, 2)], 0m, ("Cash", 45m));

        var sale = (await r.Content.ReadFromJsonAsync<SaleDto>())!;
        Assert.Equal(45m, sale.Total);
        Assert.Equal(3, Assert.Single(sale.Lines).Quantity);
    }

    [Fact]
    public async Task Empty_or_oversized_sale_422()
    {
        var (owner, branch, pepsi) = await SetupAsync();
        var many = new List<(Guid, int)>();
        for (var i = 0; i < 51; i++) many.Add((await ProductAsync(owner, "P" + i, 1m), 1));

        Assert.Equal((HttpStatusCode)422, (await Sell(owner, branch, null, [], 0m, ("Cash", 1m))).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await Sell(owner, branch, null, many.ToArray(), 0m, ("Cash", 51m))).StatusCode);
        Assert.Equal(100m, await ExpectedCashAsync(owner, branch));
        _ = pepsi;
    }

    [Fact]
    public async Task Sale_lines_snapshot_name_and_price()
    {
        var (owner, branch, pepsi) = await SetupAsync();
        var id = Guid.NewGuid();
        await Sell(owner, branch, id, [(pepsi, 1)], 0m, ("Cash", 15m));

        (await owner.PatchAsJsonAsync($"/api/v1/products/{pepsi}", new { name = "Renamed", price = 99m })).EnsureSuccessStatusCode();
        var again = await Sell(owner, branch, id, [(pepsi, 1)], 0m, ("Cash", 15m));

        var sale = (await again.Content.ReadFromJsonAsync<SaleDto>())!;
        Assert.Equal(15m, sale.Total);
        var line = Assert.Single(sale.Lines);
        Assert.Equal("Pepsi", line.Name);
        Assert.Equal(15m, line.UnitPrice);
    }

    [Fact]
    public async Task Sales_count_in_revenue_by_day_kind_and_method()
    {
        var (owner, branch, pepsi) = await SetupAsync();
        await Sell(owner, branch, null, [(pepsi, 2)], 0m, ("Cash", 50m));
        var today = DateOnly.FromDateTime(factory.Clock.GetUtcNow().UtcDateTime);
        string From() => today.AddDays(-1).ToString("yyyy-MM-dd");
        string To() => today.AddDays(1).ToString("yyyy-MM-dd");

        async Task<RevenueReport> Revenue(string groupBy) =>
            (await owner.GetFromJsonAsync<RevenueReport>($"/api/v1/reports/revenue?from={From()}&to={To()}&groupBy={groupBy}"))!;

        var kind = await Revenue("deviceKind");
        var day = await Revenue("day");
        var method = await Revenue("paymentMethod");

        Assert.Equal(new RevenueRow("Counter", 30m, 0, 1), Assert.Single(kind.Rows));
        Assert.Equal(30m, Assert.Single(day.Rows).Total);
        Assert.Equal(1, day.Rows[0].Sales);
        Assert.Equal(new RevenueRow("Cash", 30m, 0, 1), Assert.Single(method.Rows));
        Assert.Equal(30m, method.GrandTotal);
    }
}
