using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

/// <summary>Regression tests for the findings of the Phase 1A whole-branch review.</summary>
public class ReviewFixTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private sealed record IdRef(Guid Id);

    private static Task<HttpResponseMessage> AddItem(HttpClient c, Guid session, Guid product, int quantity) =>
        c.PostAsJsonAsync($"/api/v1/sessions/{session}/items", new { productId = product, quantity });

    private static async Task<Guid> CreateProductAsync(HttpClient c, decimal price = 15m)
    {
        var r = await c.PostAsJsonAsync("/api/v1/products", new { name = "Pepsi", price, category = "Drinks" });
        r.EnsureSuccessStatusCode();
        return (await r.Content.ReadFromJsonAsync<IdRef>())!.Id;
    }

    [Fact]
    public async Task Start_on_unpriced_device_422()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        var created = await owner.PostAsJsonAsync($"/api/v1/branches/{branch}/devices", new { name = "PS5-new", kind = "Ps5" });
        var device = (await created.Content.ReadFromJsonAsync<IdRef>())!.Id;

        var r = await owner.PostAsJsonAsync($"/api/v1/devices/{device}/sessions",
            new { sessionId = Guid.NewGuid(), mode = "single", controllers = 2 });

        Assert.Equal((HttpStatusCode)422, r.StatusCode);
    }

    [Fact]
    public async Task Mode_change_or_move_to_unpriced_rate_422()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        var singleOnly = await TestClients.CreateDeviceAsync(owner, branch, "A", single: 20m, multi: 0m);
        var unpriced = await TestClients.CreateDeviceAsync(owner, branch, "B", single: 0m, multi: 0m);
        var s = await TestClients.StartSessionAsync(owner, singleOnly.Id);

        var mode = await owner.PostAsJsonAsync($"/api/v1/sessions/{s.Id}/mode", new { mode = "multi" });
        var move = await owner.PostAsJsonAsync($"/api/v1/sessions/{s.Id}/move", new { deviceId = unpriced.Id });

        Assert.Equal((HttpStatusCode)422, mode.StatusCode);
        Assert.Equal((HttpStatusCode)422, move.StatusCode);
    }

    [Fact]
    public async Task Parallel_item_adds_lose_nothing()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var device = await TestClients.CreateDeviceAsync(owner, await TestClients.CreateBranchAsync(owner));
        var s = await TestClients.StartSessionAsync(owner, device.Id);
        var product = await CreateProductAsync(owner, 15m);

        var results = await Task.WhenAll(Enumerable.Range(0, 20).Select(_ => AddItem(owner, s.Id, product, 1)));
        var accepted = results.Count(r => r.StatusCode == HttpStatusCode.OK);
        var bill = await TestClients.BillAsync(owner, s.Id);

        Assert.All(results, r => Assert.Contains(r.StatusCode, new[] { HttpStatusCode.OK, HttpStatusCode.Conflict }));
        Assert.True(accepted >= 1);
        Assert.Equal(accepted * 15m, bill.ItemsTotal);
    }

    [Fact]
    public async Task Item_add_racing_checkout_never_lands_on_closed_session()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        await TestClients.OpenShiftAsync(owner, branch);
        var product = await CreateProductAsync(owner, 15m);

        for (var round = 0; round < 5; round++)
        {
            var device = await TestClients.CreateDeviceAsync(owner, branch, "D" + round, single: 20m);
            var s = await TestClients.StartSessionAsync(owner, device.Id);
            factory.Clock.Advance(TimeSpan.FromMinutes(30)); // time cost 10

            var add = AddItem(owner, s.Id, product, 1);
            var checkout = owner.PostAsJsonAsync($"/api/v1/sessions/{s.Id}/checkout",
                new { discount = 0m, payments = new[] { new { method = "Cash", amount = 100m } } });
            await Task.WhenAll(add, checkout);
            var checkedOut = await checkout;

            var receipt = await checkedOut.Content.ReadFromJsonAsync<ReceiptRef>();
            var bill = await TestClients.BillAsync(owner, s.Id);
            if (checkedOut.StatusCode == HttpStatusCode.OK)
                Assert.Equal(receipt!.Total, bill.TimeCost + bill.ItemsTotal); // nothing billed after close
        }
    }

    private sealed record ReceiptRef(decimal Total);

    [Fact]
    public async Task Parallel_retries_of_one_start_are_idempotent()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var device = await TestClients.CreateDeviceAsync(owner, await TestClients.CreateBranchAsync(owner));
        var id = Guid.NewGuid();

        var results = await Task.WhenAll(Enumerable.Range(0, 6).Select(_ =>
            owner.PostAsJsonAsync($"/api/v1/devices/{device.Id}/sessions", new { sessionId = id, mode = "single", controllers = 2 })));

        Assert.All(results, r => Assert.Contains(r.StatusCode, new[] { HttpStatusCode.Created, HttpStatusCode.OK }));
        Assert.Single(results, r => r.StatusCode == HttpStatusCode.Created);
    }

    [Fact]
    public async Task Open_shift_summary_has_no_count_or_difference()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        await TestClients.OpenShiftAsync(owner, branch, 300m);
        var today = TimeZoneInfo.ConvertTime(factory.Clock.GetUtcNow(), TimeZoneInfo.FindSystemTimeZoneById("Africa/Cairo")).ToString("yyyy-MM-dd");

        var list = (await owner.GetFromJsonAsync<ShiftSummaryDto[]>($"/api/v1/reports/shifts?from={today}&to={today}"))!;

        var open = Assert.Single(list);
        Assert.Equal(300m, open.ExpectedCash);
        Assert.Null(open.CountedCash);
        Assert.Null(open.Difference);
    }
}
