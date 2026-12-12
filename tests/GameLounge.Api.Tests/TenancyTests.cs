using GameLounge.Api.Data.Entities;
using GameLounge.Api.Tests.Support;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Tests;

public class TenancyTests(TestDatabase database) : IClassFixture<TestDatabase>
{
    private async Task<Guid> NewShopAsync(string name)
    {
        await using var db = database.CreateContext(new FixedTenant(null));
        var shop = new Shop { Name = name };
        db.Shops.Add(shop);
        await db.SaveChangesAsync();
        return shop.Id;
    }

    [Fact]
    public async Task Entities_saved_for_shop_A_are_invisible_to_shop_B()
    {
        var a = await NewShopAsync("A");
        var b = await NewShopAsync("B");
        await using (var db = database.CreateContext(new FixedTenant(a)))
        {
            db.Branches.Add(new Branch { Name = "A-main" });
            await db.SaveChangesAsync();
        }

        await using var asB = database.CreateContext(new FixedTenant(b));
        await using var asA = database.CreateContext(new FixedTenant(a));

        Assert.Empty(await asB.Branches.Where(x => x.Name == "A-main").ToListAsync());
        Assert.Single(await asA.Branches.Where(x => x.Name == "A-main").ToListAsync());
    }

    [Fact]
    public async Task Saving_tenant_entity_stamps_current_ShopId()
    {
        var a = await NewShopAsync("A2");
        await using var db = database.CreateContext(new FixedTenant(a));
        var branch = new Branch { Name = "stamped" };

        db.Branches.Add(branch);
        await db.SaveChangesAsync();

        Assert.Equal(a, branch.ShopId);
    }

    [Fact]
    public async Task Saving_tenant_entity_without_tenant_throws()
    {
        await using var db = database.CreateContext(new FixedTenant(null));
        db.Branches.Add(new Branch { Name = "orphan" });

        await Assert.ThrowsAsync<InvalidOperationException>(() => db.SaveChangesAsync());
    }

    [Fact]
    public async Task Explicit_ShopId_is_kept_without_tenant()
    {
        var a = await NewShopAsync("A3");
        await using var db = database.CreateContext(new FixedTenant(null));
        var branch = new Branch { Name = "explicit", ShopId = a };

        db.Branches.Add(branch);
        await db.SaveChangesAsync();

        Assert.Equal(a, branch.ShopId);
    }

    [Fact]
    public async Task Tenant_entity_with_ShopId_of_another_tenant_is_rejected()
    {
        var a = await NewShopAsync("A4");
        var b = await NewShopAsync("B4");
        await using var db = database.CreateContext(new FixedTenant(a));
        db.Branches.Add(new Branch { Name = "smuggled", ShopId = b });

        await Assert.ThrowsAsync<InvalidOperationException>(() => db.SaveChangesAsync());
    }
}
