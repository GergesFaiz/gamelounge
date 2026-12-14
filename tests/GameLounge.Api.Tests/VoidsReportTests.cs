using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class VoidsReportTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private sealed record VoidItem(string Name, int Quantity);
    private sealed record VoidRow(string Kind, DateTimeOffset AtUtc, string DeviceName, string ByUserName, VoidItem[] Items, decimal Value, string? Reason, string? Note);
    private sealed record Voids(VoidRow[] Rows, int RemovedUnits, decimal RemovedValue, int RejectedOrders);

    private static string Today(ApiFactory f, int addDays = 0) => f.Clock.GetUtcNow().UtcDateTime.Date.AddDays(addDays).ToString("yyyy-MM-dd");

    private static Task<Voids> GetAsync(HttpClient c, string from, string to) =>
        c.GetFromJsonAsync<Voids>($"/api/v1/reports/voids?from={from}&to={to}")!;

    private async Task<Voids> GetTodayAsync(HttpClient c) => await GetAsync(c, Today(factory, -1), Today(factory, 1));

    private static Task<HttpResponseMessage> Item(HttpClient c, Guid session, Guid product, int qty) =>
        c.PostAsJsonAsync($"/api/v1/sessions/{session}/items", new { productId = product, quantity = qty });

    private static async Task<(HttpClient Owner, HttpClient Cashier, SessionDto Session, Guid Pepsi)> SetupAsync(ApiFactory f)
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(f, "Voids Shop");
        var branch = await TestClients.CreateBranchAsync(owner);
        var device = await TestClients.CreateDeviceAsync(owner, branch, "PS5-V");
        var session = await TestClients.StartSessionAsync(owner, device.Id);
        var (cashier, _, _) = await TestClients.AsRole(f, owner, "Cashier");
        return (owner, cashier, session, await PublicOrderHelpers.ProductAsync(owner, "Pepsi", 15m));
    }

    [Fact]
    public async Task Removing_an_item_logs_who_what_and_value()
    {
        var (owner, cashier, s, pepsi) = await SetupAsync(factory);
        await Item(owner, s.Id, pepsi, 2);

        Assert.Equal(HttpStatusCode.OK, (await Item(cashier, s.Id, pepsi, -1)).StatusCode);

        var r = await GetTodayAsync(owner);
        var row = Assert.Single(r.Rows);
        Assert.Equal("removedItem", row.Kind);
        Assert.Equal("Cashier user", row.ByUserName);
        Assert.Equal("PS5-V", row.DeviceName);
        Assert.Equal(15m, row.Value);
        Assert.Equal(new VoidItem("Pepsi", 1), Assert.Single(row.Items));
        Assert.Equal(1, r.RemovedUnits);
        Assert.Equal(15m, r.RemovedValue);
        Assert.Equal(0, r.RejectedOrders);
    }

    [Fact]
    public async Task Removal_across_two_prices_logs_both()
    {
        var (owner, _, s, pepsi) = await SetupAsync(factory);
        await Item(owner, s.Id, pepsi, 1);
        await owner.PatchAsJsonAsync($"/api/v1/products/{pepsi}", new { price = 20m });
        await Item(owner, s.Id, pepsi, 1);

        await Item(owner, s.Id, pepsi, -2);

        var r = await GetTodayAsync(owner);
        Assert.Equal(2, r.Rows.Length);
        Assert.Equal([15m, 20m], r.Rows.Select(x => x.Value).Order());
        Assert.Equal(2, r.RemovedUnits);
        Assert.Equal(35m, r.RemovedValue);
    }

    [Fact]
    public async Task Rejected_orders_appear_with_reason_and_note()
    {
        var s = await PublicOrderHelpers.SetupAsync(factory, true, "Voids Reject Shop", "PS5-R");
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var id = Guid.NewGuid();
        (await PublicOrderHelpers.PlaceAsync(factory.CreateClient(), s.Code, id, [PublicOrderHelpers.Line(tea, 3)])).EnsureSuccessStatusCode();
        var cancelled = Guid.NewGuid();
        (await PublicOrderHelpers.PlaceAsync(factory.CreateClient(), s.Code, cancelled, [PublicOrderHelpers.Line(tea)])).EnsureSuccessStatusCode();
        (await s.Owner.PostAsJsonAsync($"/api/v1/orders/{id}/reject", new { reason = "other", note = "no tea left" })).EnsureSuccessStatusCode();
        (await factory.CreateClient().PostAsync($"/api/public/v1/o/{s.Code}/orders/{cancelled}/cancel", null)).Dispose();

        var r = await GetTodayAsync(s.Owner);

        var row = Assert.Single(r.Rows);
        Assert.Equal("rejectedOrder", row.Kind);
        Assert.Equal("other", row.Reason);
        Assert.Equal("no tea left", row.Note);
        Assert.Equal("PS5-R", row.DeviceName);
        Assert.Equal("Owner", row.ByUserName);
        Assert.Equal(15m, row.Value);
        Assert.Equal(new VoidItem("Tea", 3), Assert.Single(row.Items));
        Assert.Equal(1, r.RejectedOrders);
        Assert.Equal(0, r.RemovedUnits);
    }

    [Fact]
    public async Task Cashier_cannot_read_voids_403()
    {
        var (_, cashier, _, _) = await SetupAsync(factory);

        var r = await cashier.GetAsync($"/api/v1/reports/voids?from={Today(factory)}&to={Today(factory)}");

        Assert.Equal(HttpStatusCode.Forbidden, r.StatusCode);
    }

    [Fact]
    public async Task Range_uses_shop_local_days()
    {
        var (owner, _, s, pepsi) = await SetupAsync(factory);
        await Item(owner, s.Id, pepsi, 1);
        // 22:30 UTC is 00:30 the next day in Cairo (winter, UTC+2).
        var now = factory.Clock.GetUtcNow();
        var target = new DateTimeOffset(now.Year, now.Month, now.Day, 22, 30, 0, TimeSpan.Zero);
        while (target <= now) target = target.AddDays(1);
        factory.Clock.Advance(target - now);
        await Item(owner, s.Id, pepsi, -1);

        var utcDay = target.UtcDateTime.Date;
        var next = await GetAsync(owner, utcDay.AddDays(1).ToString("yyyy-MM-dd"), utcDay.AddDays(1).ToString("yyyy-MM-dd"));
        var same = await GetAsync(owner, utcDay.ToString("yyyy-MM-dd"), utcDay.ToString("yyyy-MM-dd"));

        Assert.Single(next.Rows);
        Assert.Empty(same.Rows);
        Assert.Equal(0, same.RemovedUnits);
    }

    [Fact]
    public async Task Other_shops_voids_absent()
    {
        var (owner, _, s, pepsi) = await SetupAsync(factory);
        await Item(owner, s.Id, pepsi, 1);
        await Item(owner, s.Id, pepsi, -1);
        var (other, _, _) = await TestClients.RegisterShopAsync(factory, "Other Voids Shop");

        var r = await GetTodayAsync(other);

        Assert.Empty(r.Rows);
        Assert.Equal(0, r.RemovedUnits);
    }
}
