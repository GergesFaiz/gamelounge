using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class ShiftTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private async Task<(HttpClient Owner, Guid Branch)> SetupAsync()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        return (owner, await TestClients.CreateBranchAsync(owner));
    }

    private static Task<HttpResponseMessage> Close(HttpClient c, Guid shift, decimal countedCash) =>
        c.PostAsJsonAsync($"/api/v1/shifts/{shift}/close", new { countedCash });

    private static Task<HttpResponseMessage> Expense(HttpClient c, Guid shift, decimal amount, string note = "Ice") =>
        c.PostAsJsonAsync($"/api/v1/shifts/{shift}/drawer-entries", new { kind = "Expense", amount, note });

    [Fact]
    public async Task Cashier_opens_shift_and_it_is_current()
    {
        var (owner, branch) = await SetupAsync();
        var (cashier, cashierId, _) = await TestClients.AsRole(factory, owner, "Cashier");

        var shift = await TestClients.OpenShiftAsync(cashier, branch, 200m);
        var current = await cashier.GetFromJsonAsync<ShiftDto>($"/api/v1/branches/{branch}/shifts/current");

        Assert.Equal(shift.Id, current!.Id);
        Assert.Equal(cashierId, current.OpenedByUserId);
        Assert.Equal(200m, current.ExpectedCash);
    }

    [Fact]
    public async Task No_open_shift_returns_204()
    {
        var (owner, branch) = await SetupAsync();

        var r = await owner.GetAsync($"/api/v1/branches/{branch}/shifts/current");

        Assert.Equal(HttpStatusCode.NoContent, r.StatusCode);
    }

    [Fact]
    public async Task Only_one_open_shift_per_branch_409()
    {
        var (owner, branch) = await SetupAsync();
        await TestClients.OpenShiftAsync(owner, branch);

        var r = await owner.PostAsJsonAsync($"/api/v1/branches/{branch}/shifts/open", new { openingCash = 0m });

        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
    }

    [Fact]
    public async Task Negative_opening_cash_422()
    {
        var (owner, branch) = await SetupAsync();

        var r = await owner.PostAsJsonAsync($"/api/v1/branches/{branch}/shifts/open", new { openingCash = -1m });

        Assert.Equal((HttpStatusCode)422, r.StatusCode);
    }

    [Fact]
    public async Task Close_with_running_session_409()
    {
        var (owner, branch) = await SetupAsync();
        var shift = await TestClients.OpenShiftAsync(owner, branch);
        var device = await TestClients.CreateDeviceAsync(owner, branch);
        await TestClients.StartSessionAsync(owner, device.Id);

        Assert.Equal(HttpStatusCode.Conflict, (await Close(owner, shift.Id, 200m)).StatusCode);
    }

    [Fact]
    public async Task Close_with_paused_session_409()
    {
        var (owner, branch) = await SetupAsync();
        var shift = await TestClients.OpenShiftAsync(owner, branch);
        var device = await TestClients.CreateDeviceAsync(owner, branch);
        var s = await TestClients.StartSessionAsync(owner, device.Id);
        await owner.PostAsJsonAsync($"/api/v1/sessions/{s.Id}/pause", new { });

        Assert.Equal(HttpStatusCode.Conflict, (await Close(owner, shift.Id, 200m)).StatusCode);
    }

    [Fact]
    public async Task Close_reports_difference_counted_minus_expected()
    {
        var (owner, branch) = await SetupAsync();
        var shift = await TestClients.OpenShiftAsync(owner, branch, 200m);
        await Expense(owner, shift.Id, 50m);

        var r = await Close(owner, shift.Id, 140m);

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var summary = (await r.Content.ReadFromJsonAsync<ShiftSummaryDto>())!;
        Assert.Equal(150m, summary.ExpectedCash);
        Assert.Equal(140m, summary.CountedCash);
        Assert.Equal(-10m, summary.Difference);
        Assert.Equal(HttpStatusCode.NoContent, (await owner.GetAsync($"/api/v1/branches/{branch}/shifts/current")).StatusCode);
    }

    [Fact]
    public async Task Cashier_cannot_close_someone_elses_shift_403()
    {
        var (owner, branch) = await SetupAsync();
        var (c1, _, _) = await TestClients.AsRole(factory, owner, "Cashier");
        var (c2, _, _) = await TestClients.AsRole(factory, owner, "Cashier");
        var shift = await TestClients.OpenShiftAsync(c1, branch);

        Assert.Equal(HttpStatusCode.Forbidden, (await Close(c2, shift.Id, 0m)).StatusCode);
    }

    [Fact]
    public async Task Manager_can_close_a_cashiers_shift()
    {
        var (owner, branch) = await SetupAsync();
        var (cashier, _, _) = await TestClients.AsRole(factory, owner, "Cashier");
        var (manager, _, _) = await TestClients.AsRole(factory, owner, "Manager");
        var shift = await TestClients.OpenShiftAsync(cashier, branch, 0m);

        Assert.Equal(HttpStatusCode.OK, (await Close(manager, shift.Id, 0m)).StatusCode);
    }

    [Fact]
    public async Task Expense_on_closed_shift_409()
    {
        var (owner, branch) = await SetupAsync();
        var shift = await TestClients.OpenShiftAsync(owner, branch, 0m);
        await Close(owner, shift.Id, 0m);

        Assert.Equal(HttpStatusCode.Conflict, (await Expense(owner, shift.Id, 10m)).StatusCode);
    }

    [Theory]
    [InlineData(0, "Ice")]
    [InlineData(10, "")]
    public async Task Expense_requires_positive_amount_and_note_422(decimal amount, string note)
    {
        var (owner, branch) = await SetupAsync();
        var shift = await TestClients.OpenShiftAsync(owner, branch);

        Assert.Equal((HttpStatusCode)422, (await Expense(owner, shift.Id, amount, note)).StatusCode);
    }

    [Fact]
    public async Task Only_expense_kind_can_be_posted_manually_422()
    {
        var (owner, branch) = await SetupAsync();
        var shift = await TestClients.OpenShiftAsync(owner, branch);

        var r = await owner.PostAsJsonAsync($"/api/v1/shifts/{shift.Id}/drawer-entries",
            new { kind = "CashPayment", amount = 1000m, note = "free money" });

        Assert.Equal((HttpStatusCode)422, r.StatusCode);
    }

    [Fact]
    public async Task Other_shops_shift_404()
    {
        var (owner, branch) = await SetupAsync();
        var shift = await TestClients.OpenShiftAsync(owner, branch);
        var (other, _, _) = await TestClients.RegisterShopAsync(factory);

        Assert.Equal(HttpStatusCode.NotFound, (await Close(other, shift.Id, 0m)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await Expense(other, shift.Id, 5m)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound,
            (await other.PostAsJsonAsync($"/api/v1/branches/{branch}/shifts/open", new { openingCash = 0m })).StatusCode);
    }
}
