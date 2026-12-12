using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class StaffTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private sealed record StaffDto(Guid Id, string Name, string Phone, string Role, decimal MonthlySalary, bool IsActive);

    [Fact]
    public async Task Owner_creates_branch_and_staff()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        await TestClients.CreateBranchAsync(owner);

        var r = await owner.PostAsJsonAsync("/api/v1/staff",
            new { name = "Karim", phone = TestClients.NewPhone(), password = TestClients.Password, role = "Cashier", monthlySalary = 4500m });

        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        var staff = (await r.Content.ReadFromJsonAsync<StaffDto>())!;
        Assert.Equal("Cashier", staff.Role);
        Assert.Equal(4500m, staff.MonthlySalary);
        Assert.StartsWith("+20", staff.Phone);
    }

    [Fact]
    public async Task Cashier_cannot_create_staff_403()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var (cashier, _, _) = await TestClients.AsRole(factory, owner, "Cashier");

        var r = await cashier.PostAsJsonAsync("/api/v1/staff",
            new { name = "X", phone = TestClients.NewPhone(), password = TestClients.Password, role = "Cashier", monthlySalary = 1m });

        Assert.Equal(HttpStatusCode.Forbidden, r.StatusCode);
    }

    [Fact]
    public async Task Manager_cannot_create_staff_403()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var (manager, _, _) = await TestClients.AsRole(factory, owner, "Manager");

        var r = await manager.PostAsJsonAsync("/api/v1/staff",
            new { name = "X", phone = TestClients.NewPhone(), password = TestClients.Password, role = "Cashier", monthlySalary = 1m });

        Assert.Equal(HttpStatusCode.Forbidden, r.StatusCode);
    }

    [Fact]
    public async Task Manager_can_list_staff_cashier_cannot()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var (manager, _, _) = await TestClients.AsRole(factory, owner, "Manager");
        var (cashier, _, _) = await TestClients.AsRole(factory, owner, "Cashier");

        Assert.Equal(HttpStatusCode.OK, (await manager.GetAsync("/api/v1/staff")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await cashier.GetAsync("/api/v1/staff")).StatusCode);
    }

    [Fact]
    public async Task Staff_list_excludes_other_shops()
    {
        var (a, _, _) = await TestClients.RegisterShopAsync(factory);
        var (b, _, _) = await TestClients.RegisterShopAsync(factory);
        var (_, _, phoneInA) = await TestClients.AsRole(factory, a, "Cashier");

        var list = await b.GetFromJsonAsync<StaffDto[]>("/api/v1/staff");

        Assert.DoesNotContain(list!, s => s.Phone.EndsWith(phoneInA[1..]));
    }

    [Fact]
    public async Task Deactivated_staff_cannot_login_401()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var (_, id, phone) = await TestClients.AsRole(factory, owner, "Cashier");

        var patch = await owner.PatchAsJsonAsync($"/api/v1/staff/{id}", new { isActive = false });
        var login = await factory.CreateClient().PostAsJsonAsync("/api/v1/auth/login", new { phone, password = TestClients.Password });

        Assert.Equal(HttpStatusCode.OK, patch.StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, login.StatusCode);
    }

    [Fact]
    public async Task Owner_role_cannot_be_assigned_via_staff_endpoint_422()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var (_, id, _) = await TestClients.AsRole(factory, owner, "Cashier");

        var create = await owner.PostAsJsonAsync("/api/v1/staff",
            new { name = "X", phone = TestClients.NewPhone(), password = TestClients.Password, role = "Owner", monthlySalary = 1m });
        var patch = await owner.PatchAsJsonAsync($"/api/v1/staff/{id}", new { role = "Owner" });

        Assert.Equal((HttpStatusCode)422, create.StatusCode);
        Assert.Equal((HttpStatusCode)422, patch.StatusCode);
    }

    [Fact]
    public async Task Patch_staff_of_other_shop_404()
    {
        var (a, _, _) = await TestClients.RegisterShopAsync(factory);
        var (b, _, _) = await TestClients.RegisterShopAsync(factory);
        var (_, idInA, _) = await TestClients.AsRole(factory, a, "Cashier");

        var r = await b.PatchAsJsonAsync($"/api/v1/staff/{idInA}", new { name = "hacked" });

        Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
    }

    [Fact]
    public async Task Negative_salary_422()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);

        var r = await owner.PostAsJsonAsync("/api/v1/staff",
            new { name = "X", phone = TestClients.NewPhone(), password = TestClients.Password, role = "Cashier", monthlySalary = -1m });

        Assert.Equal((HttpStatusCode)422, r.StatusCode);
    }
}
