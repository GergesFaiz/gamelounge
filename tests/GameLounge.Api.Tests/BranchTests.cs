using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class BranchTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private sealed record BranchDto(Guid Id, string Name);

    [Fact]
    public async Task Owner_creates_branch_and_lists_it()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);

        var r = await owner.PostAsJsonAsync("/api/v1/branches", new { name = "Nasr City" });
        var list = await owner.GetFromJsonAsync<BranchDto[]>("/api/v1/branches");

        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        Assert.Contains(list!, b => b.Name == "Nasr City");
    }

    [Fact]
    public async Task Branch_list_excludes_other_shops()
    {
        var (a, _, _) = await TestClients.RegisterShopAsync(factory);
        var (b, _, _) = await TestClients.RegisterShopAsync(factory);
        await TestClients.CreateBranchAsync(a, "Only-A");

        var list = await b.GetFromJsonAsync<BranchDto[]>("/api/v1/branches");

        Assert.DoesNotContain(list!, x => x.Name == "Only-A");
    }

    [Fact]
    public async Task Manager_cannot_create_branch_403()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);
        var (manager, _, _) = await TestClients.AsRole(factory, owner, "Manager");

        var r = await manager.PostAsJsonAsync("/api/v1/branches", new { name = "X" });

        Assert.Equal(HttpStatusCode.Forbidden, r.StatusCode);
    }

    [Fact]
    public async Task Empty_branch_name_422()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);

        var r = await owner.PostAsJsonAsync("/api/v1/branches", new { name = " " });

        Assert.Equal((HttpStatusCode)422, r.StatusCode);
    }
}
