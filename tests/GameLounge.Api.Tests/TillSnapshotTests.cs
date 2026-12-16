using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class TillSnapshotTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static async Task<JsonElement> Json(HttpClient c, string url) => JsonDocument.Parse(await c.GetStringAsync(url)).RootElement;

    private static Task<JsonElement> Till(HttpClient c, Guid branch, bool heartbeat = false) =>
        Json(c, $"/api/v1/branches/{branch}/till?heartbeat={(heartbeat ? "true" : "false")}");

    private async Task<string?> ClosedReason(string code)
    {
        var menu = await Json(factory.CreateClient(), $"/api/public/v1/o/{code}/menu");
        return menu.GetProperty("closedReason").GetString();
    }

    [Fact]
    public async Task Snapshot_has_floor_rates_products_shift_items_and_pending_orders()
    {
        var s = await PublicOrderHelpers.SetupAsync(factory, shopName: "Till Shop");
        await TestClients.OpenShiftAsync(s.Owner, s.Branch, 100m);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var old = await PublicOrderHelpers.ProductAsync(s.Owner, "Old", 1m);
        (await s.Owner.PatchAsJsonAsync($"/api/v1/products/{old}", new { isActive = false })).EnsureSuccessStatusCode();
        (await s.Owner.PostAsJsonAsync($"/api/v1/sessions/{s.Session!.Id}/items", new { productId = tea, quantity = 2 })).EnsureSuccessStatusCode();
        (await PublicOrderHelpers.PlaceAsync(factory.CreateClient(), s.Code, Guid.NewGuid(), [PublicOrderHelpers.Line(tea)])).EnsureSuccessStatusCode();

        var t = await Till(s.Owner, s.Branch);

        Assert.Equal(factory.Clock.GetUtcNow(), t.GetProperty("serverNowUtc").GetDateTimeOffset());
        Assert.Equal(1, t.GetProperty("devices")[0].GetProperty("pendingOrders").GetInt32());
        Assert.Equal(s.Device.Id, t.GetProperty("rates")[0].GetProperty("deviceId").GetGuid());
        Assert.True(t.GetProperty("rates")[0].GetProperty("single").GetDecimal() > 0);
        Assert.Equal(["Tea"], t.GetProperty("products").EnumerateArray().Select(p => p.GetProperty("name").GetString()));
        Assert.Equal(100m, t.GetProperty("shift").GetProperty("expectedCash").GetDecimal());
        Assert.Equal(JsonValueKind.Object, t.GetProperty("payments").ValueKind);
        var session = t.GetProperty("sessions")[0];
        Assert.Equal(s.Session.Id, session.GetProperty("sessionId").GetGuid());
        Assert.Equal(2, session.GetProperty("items")[0].GetProperty("quantity").GetInt32());
        Assert.Equal("Pending", t.GetProperty("orders")[0].GetProperty("status").GetString());
    }

    [Fact]
    public async Task Snapshot_of_another_shops_branch_is_404()
    {
        var mine = await PublicOrderHelpers.SetupAsync(factory, shopName: "Till Mine");
        var other = await PublicOrderHelpers.SetupAsync(factory, shopName: "Till Other");

        Assert.Equal(HttpStatusCode.NotFound, (await other.Owner.GetAsync($"/api/v1/branches/{mine.Branch}/till")).StatusCode);
    }

    [Fact]
    public async Task Menu_says_tillAway_a_minute_after_the_last_heartbeat()
    {
        var s = await PublicOrderHelpers.SetupAsync(factory, shopName: "Away Shop");

        // A branch that never had a till behaves as before.
        factory.Clock.Advance(TimeSpan.FromMinutes(5));
        Assert.Null(await ClosedReason(s.Code));
        await Till(s.Owner, s.Branch);
        factory.Clock.Advance(TimeSpan.FromMinutes(5));
        Assert.Null(await ClosedReason(s.Code));

        await Till(s.Owner, s.Branch, heartbeat: true);
        factory.Clock.Advance(TimeSpan.FromSeconds(50));
        Assert.Null(await ClosedReason(s.Code));
        factory.Clock.Advance(TimeSpan.FromSeconds(20));
        Assert.Equal("tillAway", await ClosedReason(s.Code));
        var placed = await PublicOrderHelpers.PlaceAsync(factory.CreateClient(), s.Code, Guid.NewGuid(),
            [PublicOrderHelpers.Line(await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m))]);
        Assert.Equal(HttpStatusCode.Conflict, placed.StatusCode);

        await Till(s.Owner, s.Branch, heartbeat: true);
        Assert.Null(await ClosedReason(s.Code));
    }
}
