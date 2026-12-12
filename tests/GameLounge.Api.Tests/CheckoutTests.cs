using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class CheckoutTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private sealed record ReceiptDto(Guid SessionId, decimal Total, decimal Paid, decimal Change, DateTimeOffset ClosedAtUtc);

    /// <summary>Shop with an open shift and a 30-minute session at 20/h → time cost 10.</summary>
    private async Task<(HttpClient Owner, Guid Branch, ShiftDto Shift, SessionDto Session)> SetupAsync(bool openShift = true)
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        var shift = openShift ? await TestClients.OpenShiftAsync(owner, branch, 200m) : null!;
        var device = await TestClients.CreateDeviceAsync(owner, branch, single: 20m);
        var s = await TestClients.StartSessionAsync(owner, device.Id);
        factory.Clock.Advance(TimeSpan.FromMinutes(30));
        return (owner, branch, shift, s);
    }

    private static Task<HttpResponseMessage> Checkout(HttpClient c, Guid session, decimal discount, params (string Method, decimal Amount)[] payments) =>
        c.PostAsJsonAsync($"/api/v1/sessions/{session}/checkout",
            new { discount, payments = payments.Select(p => new { method = p.Method, amount = p.Amount }) });

    [Fact]
    public async Task Checkout_without_open_shift_409()
    {
        var (owner, _, _, s) = await SetupAsync(openShift: false);

        Assert.Equal(HttpStatusCode.Conflict, (await Checkout(owner, s.Id, 0m, ("Cash", 10m))).StatusCode);
    }

    [Fact]
    public async Task Paid_less_than_total_422()
    {
        var (owner, _, _, s) = await SetupAsync();

        Assert.Equal((HttpStatusCode)422, (await Checkout(owner, s.Id, 0m, ("Cash", 9m))).StatusCode);
    }

    [Fact]
    public async Task Discount_by_cashier_403()
    {
        var (owner, _, _, s) = await SetupAsync();
        var (cashier, _, _) = await TestClients.AsRole(factory, owner, "Cashier");

        Assert.Equal(HttpStatusCode.Forbidden, (await Checkout(cashier, s.Id, 2m, ("Cash", 8m))).StatusCode);
    }

    [Fact]
    public async Task Manager_discount_reduces_total()
    {
        var (owner, _, _, s) = await SetupAsync();
        var (manager, _, _) = await TestClients.AsRole(factory, owner, "Manager");

        var r = await Checkout(manager, s.Id, 2m, ("Cash", 8m));

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Equal(8m, (await r.Content.ReadFromJsonAsync<ReceiptDto>())!.Total);
    }

    [Fact]
    public async Task Discount_above_total_422()
    {
        var (owner, _, _, s) = await SetupAsync();

        Assert.Equal((HttpStatusCode)422, (await Checkout(owner, s.Id, 11m)).StatusCode);
    }

    [Fact]
    public async Task Cash_overpay_returns_change()
    {
        var (owner, _, _, s) = await SetupAsync();

        var r = await Checkout(owner, s.Id, 0m, ("Cash", 50m));

        var receipt = (await r.Content.ReadFromJsonAsync<ReceiptDto>())!;
        Assert.Equal(10m, receipt.Total);
        Assert.Equal(50m, receipt.Paid);
        Assert.Equal(40m, receipt.Change);
    }

    [Fact]
    public async Task Non_cash_overpay_422()
    {
        var (owner, _, _, s) = await SetupAsync();

        Assert.Equal((HttpStatusCode)422, (await Checkout(owner, s.Id, 0m, ("InstaPay", 50m))).StatusCode);
    }

    [Fact]
    public async Task Mixed_cash_and_instapay_records_both_and_drawer_gets_net_cash()
    {
        var (owner, branch, _, s) = await SetupAsync();

        var r = await Checkout(owner, s.Id, 0m, ("InstaPay", 4m), ("Cash", 20m));
        var shift = await owner.GetFromJsonAsync<ShiftDto>($"/api/v1/branches/{branch}/shifts/current");

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Equal(14m, (await r.Content.ReadFromJsonAsync<ReceiptDto>())!.Change);
        Assert.Equal(206m, shift!.ExpectedCash); // 200 opening + 6 net cash
    }

    [Fact]
    public async Task Checkout_twice_409()
    {
        var (owner, _, _, s) = await SetupAsync();
        await Checkout(owner, s.Id, 0m, ("Cash", 10m));

        Assert.Equal(HttpStatusCode.Conflict, (await Checkout(owner, s.Id, 0m, ("Cash", 10m))).StatusCode);
    }

    [Fact]
    public async Task Parallel_checkouts_of_one_session_succeed_once()
    {
        var (owner, branch, _, s) = await SetupAsync();
        var (c1, _, _) = await TestClients.AsRole(factory, owner, "Cashier");
        var (c2, _, _) = await TestClients.AsRole(factory, owner, "Cashier");

        var results = await Task.WhenAll(Checkout(c1, s.Id, 0m, ("Cash", 10m)), Checkout(c2, s.Id, 0m, ("Cash", 10m)));
        var shift = await owner.GetFromJsonAsync<ShiftDto>($"/api/v1/branches/{branch}/shifts/current");

        Assert.Equal(new[] { HttpStatusCode.OK, HttpStatusCode.Conflict },
            results.Select(r => r.StatusCode).OrderBy(c => (int)c).ToArray());
        Assert.Equal(210m, shift!.ExpectedCash);
    }

    [Fact]
    public async Task Checkout_stops_the_clock()
    {
        var (owner, _, _, s) = await SetupAsync();
        await Checkout(owner, s.Id, 0m, ("Cash", 10m));

        factory.Clock.Advance(TimeSpan.FromHours(1));
        var bill = await TestClients.BillAsync(owner, s.Id);

        Assert.Equal(10m, bill.TimeCost);
        Assert.Equal(10m, bill.Total);
    }

    [Fact]
    public async Task Checkout_frees_the_device()
    {
        var (owner, _, _, s) = await SetupAsync();
        await Checkout(owner, s.Id, 0m, ("Cash", 10m));

        await TestClients.StartSessionAsync(owner, s.DeviceId);
    }

    [Fact]
    public async Task Adding_item_to_closed_session_409()
    {
        var (owner, _, _, s) = await SetupAsync();
        var p = await owner.PostAsJsonAsync("/api/v1/products", new { name = "Tea", price = 5m });
        var productId = (await p.Content.ReadFromJsonAsync<IdOnly>())!.Id;
        await Checkout(owner, s.Id, 0m, ("Cash", 10m));

        var r = await owner.PostAsJsonAsync($"/api/v1/sessions/{s.Id}/items", new { productId, quantity = 1 });

        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
    }

    [Fact]
    public async Task Closing_shift_lists_payments_by_method()
    {
        var (owner, branch, shift, s) = await SetupAsync();
        var device2 = await TestClients.CreateDeviceAsync(owner, branch, "PS5-2", single: 20m);
        var s2 = await TestClients.StartSessionAsync(owner, device2.Id);
        factory.Clock.Advance(TimeSpan.FromMinutes(30));
        await Checkout(owner, s.Id, 0m, ("Cash", 30m));       // total 20 (60 min at 20/h), change 10 → net cash 20
        await Checkout(owner, s2.Id, 0m, ("InstaPay", 10m)); // total 10

        var r = await owner.PostAsJsonAsync($"/api/v1/shifts/{shift.Id}/close", new { countedCash = 220m });

        var summary = (await r.Content.ReadFromJsonAsync<ShiftSummaryDto>())!;
        Assert.Equal(20m, summary.PaymentsByMethod["Cash"]);
        Assert.Equal(10m, summary.PaymentsByMethod["InstaPay"]);
        Assert.Equal(220m, summary.ExpectedCash);
        Assert.Equal(0m, summary.Difference);
    }

    [Fact]
    public async Task Invalid_payment_method_or_amount_422()
    {
        var (owner, _, _, s) = await SetupAsync();

        Assert.Equal((HttpStatusCode)422, (await Checkout(owner, s.Id, 0m, ("Bitcoin", 10m))).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await Checkout(owner, s.Id, 0m, ("Cash", 0m), ("Cash", 10m))).StatusCode);
    }

    [Fact]
    public async Task Other_shops_session_checkout_404()
    {
        var (_, _, _, s) = await SetupAsync();
        var (other, _, _) = await TestClients.RegisterShopAsync(factory);

        Assert.Equal(HttpStatusCode.NotFound, (await Checkout(other, s.Id, 0m, ("Cash", 10m))).StatusCode);
    }

    private sealed record IdOnly(Guid Id);
}
