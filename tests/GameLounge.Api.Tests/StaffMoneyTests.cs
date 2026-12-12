using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class StaffMoneyTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private sealed record PayrollDto(string Month, decimal MonthlySalary, int AbsentDays, decimal DailyRate, decimal AbsenceDeduction, decimal AdvancesTotal, decimal Remaining);

    private async Task<(HttpClient Owner, Guid Branch, Guid StaffId)> SetupAsync()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var branch = await TestClients.CreateBranchAsync(owner);
        var (_, staffId, _) = await TestClients.AsRole(factory, owner, "Cashier"); // salary 3000
        return (owner, branch, staffId);
    }

    private static Task<HttpResponseMessage> Attendance(HttpClient c, Guid staff, string date, string status) =>
        c.PostAsJsonAsync($"/api/v1/staff/{staff}/attendance", new { date, status });

    private static Task<HttpResponseMessage> Advance(HttpClient c, Guid staff, decimal amount, bool payFromDrawer = false, Guid? branchId = null) =>
        c.PostAsJsonAsync($"/api/v1/staff/{staff}/advances", new { amount, note = "rent", payFromDrawer, branchId });

    [Fact]
    public async Task Payroll_reflects_absences_and_advances()
    {
        var (owner, _, staff) = await SetupAsync();
        await Attendance(owner, staff, "2027-01-03", "Absent");
        await Attendance(owner, staff, "2027-01-04", "Absent");
        await Attendance(owner, staff, "2027-01-05", "Present");
        await Advance(owner, staff, 500m);

        var p = await owner.GetFromJsonAsync<PayrollDto>($"/api/v1/staff/{staff}/payroll?month=2027-01");

        Assert.Equal(2, p!.AbsentDays);
        Assert.Equal(2300m, p.Remaining);
    }

    [Fact]
    public async Task Attendance_upsert_replaces_same_day()
    {
        var (owner, _, staff) = await SetupAsync();
        await Attendance(owner, staff, "2027-01-03", "Absent");
        await Attendance(owner, staff, "2027-01-03", "Present");

        var p = await owner.GetFromJsonAsync<PayrollDto>($"/api/v1/staff/{staff}/payroll?month=2027-01");

        Assert.Equal(0, p!.AbsentDays);
    }

    [Fact]
    public async Task Payroll_only_counts_requested_month()
    {
        var (owner, _, staff) = await SetupAsync();
        await Attendance(owner, staff, "2026-12-31", "Absent");
        await Attendance(owner, staff, "2027-02-01", "Absent");

        var p = await owner.GetFromJsonAsync<PayrollDto>($"/api/v1/staff/{staff}/payroll?month=2027-01");

        Assert.Equal(0, p!.AbsentDays);
        Assert.Equal(3000m, p.Remaining);
    }

    [Fact]
    public async Task Advance_from_drawer_without_open_shift_409()
    {
        var (owner, branch, staff) = await SetupAsync();

        Assert.Equal(HttpStatusCode.Conflict, (await Advance(owner, staff, 100m, true, branch)).StatusCode);
    }

    [Fact]
    public async Task Advance_from_drawer_requires_branch_422()
    {
        var (owner, _, staff) = await SetupAsync();

        Assert.Equal((HttpStatusCode)422, (await Advance(owner, staff, 100m, true)).StatusCode);
    }

    [Fact]
    public async Task Advance_from_drawer_reduces_expected_cash()
    {
        var (owner, branch, staff) = await SetupAsync();
        await TestClients.OpenShiftAsync(owner, branch, 200m);

        var r = await Advance(owner, staff, 100m, true, branch);
        var shift = await owner.GetFromJsonAsync<ShiftDto>($"/api/v1/branches/{branch}/shifts/current");

        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        Assert.Equal(100m, shift!.ExpectedCash);
    }

    [Fact]
    public async Task Cashier_cannot_read_payroll_403()
    {
        var (owner, _, staff) = await SetupAsync();
        var (cashier, _, _) = await TestClients.AsRole(factory, owner, "Cashier");

        Assert.Equal(HttpStatusCode.Forbidden, (await cashier.GetAsync($"/api/v1/staff/{staff}/payroll?month=2027-01")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await Advance(cashier, staff, 10m)).StatusCode);
    }

    [Theory]
    [InlineData("2027-13")]
    [InlineData("jan")]
    [InlineData("")]
    public async Task Invalid_month_422(string month)
    {
        var (owner, _, staff) = await SetupAsync();

        Assert.Equal((HttpStatusCode)422, (await owner.GetAsync($"/api/v1/staff/{staff}/payroll?month={month}")).StatusCode);
    }

    [Fact]
    public async Task Invalid_attendance_and_advance_input_422()
    {
        var (owner, _, staff) = await SetupAsync();

        Assert.Equal((HttpStatusCode)422, (await Attendance(owner, staff, "2027-02-30", "Absent")).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await Attendance(owner, staff, "2027-01-03", "Sleeping")).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await Advance(owner, staff, 0m)).StatusCode);
    }

    [Fact]
    public async Task Other_shops_staff_404()
    {
        var (_, _, staff) = await SetupAsync();
        var (other, _, _) = await TestClients.RegisterShopAsync(factory);

        Assert.Equal(HttpStatusCode.NotFound, (await other.GetAsync($"/api/v1/staff/{staff}/payroll?month=2027-01")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await Attendance(other, staff, "2027-01-03", "Absent")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await Advance(other, staff, 10m)).StatusCode);
    }
}
