using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class ReportTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private sealed record RevenueRow(string Key, decimal Total, int Sessions);
    private sealed record RevenueReport(RevenueRow[] Rows, decimal GrandTotal);

    private sealed class Shop
    {
        public required HttpClient Owner { get; init; }
        public required Guid Branch { get; init; }
    }

    /// <summary>Winter: Cairo is UTC+2. Each test owns a fresh shop, so earlier tests' data never leaks in.</summary>
    private async Task<Shop> NewShopAsync()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        await TestClients.OpenShiftAsync(owner, branch, 100m);
        return new Shop { Owner = owner, Branch = branch };
    }

    /// <summary>Moves the shared clock forward to the next instant whose UTC time of day is hh:mm.</summary>
    private DateTimeOffset AdvanceToNextUtc(int hour, int minute)
    {
        var now = factory.Clock.GetUtcNow();
        var target = new DateTimeOffset(now.Year, now.Month, now.Day, hour, minute, 0, TimeSpan.Zero);
        while (target <= now) target = target.AddDays(1);
        factory.Clock.Advance(target - now);
        return target;
    }

    private static string D(DateTimeOffset utc, int addDays = 0) => utc.UtcDateTime.Date.AddDays(addDays).ToString("yyyy-MM-dd");

    private static async Task<decimal> CheckoutAsync(HttpClient c, Guid session, params (string Method, decimal Share)[] split)
    {
        var bill = await TestClients.BillAsync(c, session);
        var payments = split.Length == 0
            ? [new { method = "Cash", amount = bill.Total }]
            : split.Select(p => new { method = p.Method, amount = p.Share }).ToArray();
        var r = await c.PostAsJsonAsync($"/api/v1/sessions/{session}/checkout", new { discount = 0m, payments });
        r.EnsureSuccessStatusCode();
        return bill.Total;
    }

    private static async Task<RevenueReport> Revenue(HttpClient c, string from, string to, string groupBy = "day") =>
        (await c.GetFromJsonAsync<RevenueReport>($"/api/v1/reports/revenue?from={from}&to={to}&groupBy={groupBy}"))!;

    /// <summary>Starts a session on a new device, lets it run, and checks out at the next hh:mm UTC.</summary>
    private async Task<(DateTimeOffset ClosedAt, decimal Total)> SessionClosedAtAsync(Shop shop, int hour, int minute, string kind = "Ps5")
    {
        var device = await TestClients.CreateDeviceAsync(shop.Owner, shop.Branch, name: kind + Guid.NewGuid().ToString("N")[..6], kind: kind);
        var s = await TestClients.StartSessionAsync(shop.Owner, device.Id);
        var at = AdvanceToNextUtc(hour, minute);
        return (at, await CheckoutAsync(shop.Owner, s.Id));
    }

    [Fact]
    public async Task Checkout_at_2227Z_counts_on_next_local_day()
    {
        var shop = await NewShopAsync();
        var (at, total) = await SessionClosedAtAsync(shop, 22, 30);

        var next = await Revenue(shop.Owner, D(at, 1), D(at, 1));
        var same = await Revenue(shop.Owner, D(at), D(at));

        Assert.Equal(new RevenueRow(D(at, 1), total, 1), Assert.Single(next.Rows));
        Assert.Equal(total, next.GrandTotal);
        Assert.Empty(same.Rows);
        Assert.Equal(0m, same.GrandTotal);
    }

    [Fact]
    public async Task Checkout_at_2130Z_counts_on_same_local_day()
    {
        var shop = await NewShopAsync();
        var (at, total) = await SessionClosedAtAsync(shop, 21, 30);

        var r = await Revenue(shop.Owner, D(at), D(at));

        Assert.Equal(new RevenueRow(D(at), total, 1), Assert.Single(r.Rows));
    }

    [Fact]
    public async Task Group_by_device_kind_sums_per_kind()
    {
        var shop = await NewShopAsync();
        var (at, ps5a) = await SessionClosedAtAsync(shop, 12, 0, "Ps5");
        var (_, ps5b) = await SessionClosedAtAsync(shop, 13, 0, "Ps5");
        var (_, pc) = await SessionClosedAtAsync(shop, 14, 0, "Pc");

        var r = await Revenue(shop.Owner, D(at), D(at), "deviceKind");

        Assert.Equal([new RevenueRow("Pc", pc, 1), new RevenueRow("Ps5", ps5a + ps5b, 2)], r.Rows.OrderBy(x => x.Key));
        Assert.Equal(ps5a + ps5b + pc, r.GrandTotal);
    }

    [Fact]
    public async Task Group_by_payment_method_splits_mixed_payments()
    {
        var shop = await NewShopAsync();
        var device = await TestClients.CreateDeviceAsync(shop.Owner, shop.Branch, single: 20m);
        var s = await TestClients.StartSessionAsync(shop.Owner, device.Id);
        var at = AdvanceToNextUtc(12, 0);
        var bill = await TestClients.BillAsync(shop.Owner, s.Id);
        await CheckoutAsync(shop.Owner, s.Id, ("InstaPay", 5m), ("Cash", bill.Total - 5m + 50m)); // 50 change

        var r = await Revenue(shop.Owner, D(at), D(at), "paymentMethod");

        Assert.Equal([new RevenueRow("Cash", bill.Total - 5m, 1), new RevenueRow("InstaPay", 5m, 1)], r.Rows.OrderBy(x => x.Key));
        Assert.Equal(bill.Total, r.GrandTotal);
    }

    [Fact]
    public async Task Range_is_inclusive_both_ends()
    {
        var shop = await NewShopAsync();
        var (day1, t1) = await SessionClosedAtAsync(shop, 12, 0);
        var (day2, t2) = await SessionClosedAtAsync(shop, 12, 0); // next day
        var (_, _) = await SessionClosedAtAsync(shop, 12, 0);      // day after: outside

        var both = await Revenue(shop.Owner, D(day1), D(day2));
        var first = await Revenue(shop.Owner, D(day1), D(day1));

        Assert.Equal([new RevenueRow(D(day1), t1, 1), new RevenueRow(D(day2), t2, 1)], both.Rows);
        Assert.Equal(t1 + t2, both.GrandTotal);
        Assert.Equal(t1, first.GrandTotal);
    }

    [Fact]
    public async Task Other_shops_revenue_excluded()
    {
        var mine = await NewShopAsync();
        var theirs = await NewShopAsync();
        var (at, _) = await SessionClosedAtAsync(theirs, 12, 0);

        var r = await Revenue(mine.Owner, D(at), D(at));

        Assert.Empty(r.Rows);
    }

    [Fact]
    public async Task Cashier_403()
    {
        var shop = await NewShopAsync();
        var (cashier, _, _) = await TestClients.AsRole(factory, shop.Owner, "Cashier");

        Assert.Equal(HttpStatusCode.Forbidden, (await cashier.GetAsync("/api/v1/reports/revenue?from=2027-01-01&to=2027-01-31&groupBy=day")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await cashier.GetAsync("/api/v1/reports/shifts?from=2027-01-01&to=2027-01-31")).StatusCode);
    }

    [Theory]
    [InlineData("from=2027-01-02&to=2027-01-01&groupBy=day")]
    [InlineData("from=2027-01-01&to=2028-03-01&groupBy=day")]
    [InlineData("from=2027-01-01&to=2027-01-31&groupBy=week")]
    [InlineData("from=yesterday&to=2027-01-31&groupBy=day")]
    [InlineData("to=2027-01-31")]
    public async Task Invalid_query_422(string query)
    {
        var shop = await NewShopAsync();

        Assert.Equal((HttpStatusCode)422, (await shop.Owner.GetAsync($"/api/v1/reports/revenue?{query}")).StatusCode);
    }

    [Fact]
    public async Task Shift_report_lists_closed_and_open_shifts_in_range()
    {
        var shop = await NewShopAsync(); // opens a shift with 100
        var start = factory.Clock.GetUtcNow();
        var current = (await shop.Owner.GetFromJsonAsync<ShiftDto>($"/api/v1/branches/{shop.Branch}/shifts/current"))!;
        (await shop.Owner.PostAsJsonAsync($"/api/v1/shifts/{current.Id}/close", new { countedCash = 90m })).EnsureSuccessStatusCode();
        await TestClients.OpenShiftAsync(shop.Owner, shop.Branch, 50m);
        var from = ToCairoDate(start);

        var list = (await shop.Owner.GetFromJsonAsync<ShiftSummaryDto[]>($"/api/v1/reports/shifts?from={from}&to={from}"))!;

        Assert.Equal(2, list.Length);
        var closed = Assert.Single(list, x => x.ShiftId == current.Id);
        Assert.Equal(-10m, closed.Difference);
        Assert.Contains(list, x => x.OpeningCash == 50m);
    }

    private static string ToCairoDate(DateTimeOffset utc) =>
        TimeZoneInfo.ConvertTime(utc, TimeZoneInfo.FindSystemTimeZoneById("Africa/Cairo")).ToString("yyyy-MM-dd");
}
