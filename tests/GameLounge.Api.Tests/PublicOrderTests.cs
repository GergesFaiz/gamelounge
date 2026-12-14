using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Tests.Support;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace GameLounge.Api.Tests;

public sealed class OrderLimitFactory : ApiFactory
{
    protected override int OrdersPerCodePer10Minutes => 3;
}

public static class PublicOrderHelpers
{
    public sealed record PublicOrderLineDto(string Name, decimal UnitPrice, int Quantity);
    public sealed record PublicOrderDto(Guid Id, string Status, string? RejectReason, decimal Total, DateTimeOffset CreatedAtUtc, PublicOrderLineDto[] Lines);
    private sealed record ProductRef(Guid Id);

    public sealed record Setup(HttpClient Owner, Guid Branch, DeviceDto Device, string Code, SessionDto? Session);

    public static async Task<Guid> ProductAsync(HttpClient c, string name, decimal price)
    {
        var r = await c.PostAsJsonAsync("/api/v1/products", new { name, price });
        r.EnsureSuccessStatusCode();
        return (await r.Content.ReadFromJsonAsync<ProductRef>())!.Id;
    }

    public static async Task<Setup> SetupAsync(ApiFactory factory, bool startSession = true, string shopName = "Order Shop", string deviceName = "PS5-1")
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory, shopName);
        var branch = await TestClients.CreateBranchAsync(owner);
        var device = await TestClients.CreateDeviceAsync(owner, branch, deviceName);
        var code = (await OrderCodeTests.IssueAsync(owner, device.Id)).Code;
        var session = startSession ? await TestClients.StartSessionAsync(owner, device.Id) : null;
        return new Setup(owner, branch, device, code, session);
    }

    public static Task<HttpResponseMessage> PlaceAsync(HttpClient http, string code, Guid orderId, object[] lines, string? note = null) =>
        http.PostAsJsonAsync($"/api/public/v1/o/{code}/orders", new { orderId, lines, note });

    public static object Line(Guid productId, int quantity = 1) => new { productId, quantity };
}

public class PublicOrderTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static Task<PublicOrderHelpers.Setup> SetupAsync(ApiFactory f, bool startSession = true, string shop = "Order Shop") =>
        PublicOrderHelpers.SetupAsync(f, startSession, shop);

    private static Task<HttpResponseMessage> Place(HttpClient http, string code, Guid orderId, object[] lines, string? note = null) =>
        PublicOrderHelpers.PlaceAsync(http, code, orderId, lines, note);

    private static object Line(Guid p, int q = 1) => PublicOrderHelpers.Line(p, q);

    private static async Task<string?> CodeOf(HttpResponseMessage r) =>
        JsonDocument.Parse(await r.Content.ReadAsStringAsync()).RootElement.TryGetProperty("code", out var c) ? c.GetString() : null;

    private async Task SetOrderAsync(Guid orderId, OrderStatus status, string? reason)
    {
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        await db.Orders.IgnoreQueryFilters().Where(o => o.Id == orderId)
            .ExecuteUpdateAsync(s => s.SetProperty(o => o.Status, status).SetProperty(o => o.RejectReason, reason));
    }

    private async Task<int> OrderRowsAsync(Guid orderId)
    {
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        return await db.Orders.IgnoreQueryFilters().CountAsync(o => o.Id == orderId);
    }

    [Fact]
    public async Task Order_needs_an_open_session_409_noSession()
    {
        var s = await SetupAsync(factory, startSession: false);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);

        var r = await Place(factory.CreateClient(), s.Code, Guid.NewGuid(), [Line(tea)]);

        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
        Assert.Equal("noSession", await CodeOf(r));
    }

    [Fact]
    public async Task Paused_branch_409_paused()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        await s.Owner.PutAsJsonAsync($"/api/v1/branches/{s.Branch}/qr-ordering", new { paused = true });

        var r = await Place(factory.CreateClient(), s.Code, Guid.NewGuid(), [Line(tea)]);

        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
        Assert.Equal("paused", await CodeOf(r));
    }

    [Fact]
    public async Task Order_snapshots_names_and_prices_and_binds_session()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var pepsi = await PublicOrderHelpers.ProductAsync(s.Owner, "Pepsi", 15m);
        var id = Guid.NewGuid();

        var r = await Place(factory.CreateClient(), s.Code, id, [Line(tea, 2), Line(pepsi)], "no sugar");

        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        var dto = (await r.Content.ReadFromJsonAsync<PublicOrderHelpers.PublicOrderDto>())!;
        Assert.Equal((id, "Pending", 25m), (dto.Id, dto.Status, dto.Total));
        Assert.Equal([("Pepsi", 15m, 1), ("Tea", 5m, 2)], dto.Lines.OrderBy(l => l.Name).Select(l => (l.Name, l.UnitPrice, l.Quantity)));

        // A later price change does not touch the stored order.
        await s.Owner.PatchAsJsonAsync($"/api/v1/products/{tea}", new { price = 50m });
        var again = await factory.CreateClient().GetFromJsonAsync<PublicOrderHelpers.PublicOrderDto>($"/api/public/v1/o/{s.Code}/orders/{id}");
        Assert.Equal(25m, again!.Total);

        using var scope = factory.Services.CreateScope();
        var row = await scope.ServiceProvider.GetRequiredService<AppDbContext>().Orders.IgnoreQueryFilters().SingleAsync(o => o.Id == id);
        Assert.Equal((s.Session!.Id, s.Device.Id, s.Branch, "no sugar"), (row.SessionId, row.DeviceId, row.BranchId, row.Note));
    }

    [Fact]
    public async Task Repeating_order_id_returns_the_same_order()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var http = factory.CreateClient();
        var id = Guid.NewGuid();

        var first = await Place(http, s.Code, id, [Line(tea)]);
        var second = await Place(http, s.Code, id, [Line(tea)]);

        Assert.Equal(HttpStatusCode.Created, first.StatusCode);
        Assert.Equal(HttpStatusCode.OK, second.StatusCode);
        Assert.Equal(id, (await second.Content.ReadFromJsonAsync<PublicOrderHelpers.PublicOrderDto>())!.Id);
        Assert.Equal(1, await OrderRowsAsync(id));
    }

    [Fact]
    public async Task Parallel_repeats_of_one_order_id_make_one_order()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var http = factory.CreateClient();
        var id = Guid.NewGuid();

        var results = await Task.WhenAll(Enumerable.Range(0, 6).Select(_ => Place(http, s.Code, id, [Line(tea)])));

        Assert.All(results, r => Assert.True(r.StatusCode is HttpStatusCode.Created or HttpStatusCode.OK, r.StatusCode.ToString()));
        Assert.Equal(1, await OrderRowsAsync(id));
    }

    [Fact]
    public async Task Same_order_id_from_another_device_404()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var second = await TestClients.CreateDeviceAsync(s.Owner, s.Branch, "PS5-2");
        var secondCode = (await OrderCodeTests.IssueAsync(s.Owner, second.Id)).Code;
        await TestClients.StartSessionAsync(s.Owner, second.Id);
        var http = factory.CreateClient();
        var id = Guid.NewGuid();
        await Place(http, s.Code, id, [Line(tea)]);

        var r = await Place(http, secondCode, id, [Line(tea)]);
        var status = await http.GetAsync($"/api/public/v1/o/{secondCode}/orders/{id}");

        Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, status.StatusCode);
    }

    [Fact]
    public async Task Other_shops_product_422()
    {
        var s = await SetupAsync(factory);
        var (other, _, _) = await TestClients.RegisterShopAsync(factory, "Other");
        var foreign = await PublicOrderHelpers.ProductAsync(other, "Secret", 9m);

        var r = await Place(factory.CreateClient(), s.Code, Guid.NewGuid(), [Line(foreign)]);

        Assert.Equal(HttpStatusCode.UnprocessableEntity, r.StatusCode);
    }

    [Fact]
    public async Task Other_shops_order_id_404()
    {
        var a = await SetupAsync(factory, shop: "Shop A");
        var teaA = await PublicOrderHelpers.ProductAsync(a.Owner, "Tea", 5m);
        var b = await SetupAsync(factory, shop: "Shop B");
        var teaB = await PublicOrderHelpers.ProductAsync(b.Owner, "Tea", 5m);
        var http = factory.CreateClient();
        var id = Guid.NewGuid();
        Assert.Equal(HttpStatusCode.Created, (await Place(http, a.Code, id, [Line(teaA)])).StatusCode);

        var read = await http.GetAsync($"/api/public/v1/o/{b.Code}/orders/{id}");
        var cancel = await http.PostAsync($"/api/public/v1/o/{b.Code}/orders/{id}/cancel", null);
        var replay = await Place(http, b.Code, id, [Line(teaB)]);

        Assert.Equal(HttpStatusCode.NotFound, read.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, cancel.StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, replay.StatusCode);
        Assert.Equal(1, await OrderRowsAsync(id));
    }

    [Fact]
    public async Task Fourth_pending_order_409_tooManyPending()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var http = factory.CreateClient();
        var first = Guid.NewGuid();
        for (var i = 0; i < 3; i++)
            Assert.Equal(HttpStatusCode.Created, (await Place(http, s.Code, i == 0 ? first : Guid.NewGuid(), [Line(tea)])).StatusCode);

        var fourth = await Place(http, s.Code, Guid.NewGuid(), [Line(tea)]);

        Assert.Equal(HttpStatusCode.Conflict, fourth.StatusCode);
        Assert.Equal("tooManyPending", await CodeOf(fourth));

        // A cancelled order frees a slot.
        await http.PostAsync($"/api/public/v1/o/{s.Code}/orders/{first}/cancel", null);
        Assert.Equal(HttpStatusCode.Created, (await Place(http, s.Code, Guid.NewGuid(), [Line(tea)])).StatusCode);
    }

    [Fact]
    public async Task Limits_422()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var http = factory.CreateClient();
        var products = new List<Guid>();
        for (var i = 0; i < 21; i++) products.Add(await PublicOrderHelpers.ProductAsync(s.Owner, $"P{i}", 1m));

        var tooMany = await Place(http, s.Code, Guid.NewGuid(), products.Select(p => Line(p)).ToArray());
        var bigQty = await Place(http, s.Code, Guid.NewGuid(), [Line(tea, 11)]);
        var zeroQty = await Place(http, s.Code, Guid.NewGuid(), [Line(tea, 0)]);
        var tooManyUnits = await Place(http, s.Code, Guid.NewGuid(), [Line(products[0], 10), Line(products[1], 10), Line(products[2], 1)]);
        var longNote = await Place(http, s.Code, Guid.NewGuid(), [Line(tea)], new string('x', 141));
        var noLines = await Place(http, s.Code, Guid.NewGuid(), []);
        var edge = await Place(http, s.Code, Guid.NewGuid(), [Line(tea)], new string('x', 140));

        foreach (var r in new[] { tooMany, bigQty, zeroQty, tooManyUnits, longNote, noLines })
            Assert.Equal(HttpStatusCode.UnprocessableEntity, r.StatusCode);
        Assert.Equal(HttpStatusCode.Created, edge.StatusCode);
    }

    [Fact]
    public async Task Cancel_pending_then_cancel_again_409_notPending()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var http = factory.CreateClient();
        var id = Guid.NewGuid();
        await Place(http, s.Code, id, [Line(tea)]);

        var first = await http.PostAsync($"/api/public/v1/o/{s.Code}/orders/{id}/cancel", null);
        var second = await http.PostAsync($"/api/public/v1/o/{s.Code}/orders/{id}/cancel", null);

        Assert.Equal(HttpStatusCode.OK, first.StatusCode);
        Assert.Equal("Cancelled", (await first.Content.ReadFromJsonAsync<PublicOrderHelpers.PublicOrderDto>())!.Status);
        Assert.Equal(HttpStatusCode.Conflict, second.StatusCode);
        Assert.Equal("notPending", await CodeOf(second));
    }

    [Fact]
    public async Task Status_shows_rejection_reason()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var http = factory.CreateClient();
        var id = Guid.NewGuid();
        await Place(http, s.Code, id, [Line(tea)]);
        await SetOrderAsync(id, OrderStatus.Rejected, "outOfStock");

        var dto = await http.GetFromJsonAsync<PublicOrderHelpers.PublicOrderDto>($"/api/public/v1/o/{s.Code}/orders/{id}");

        Assert.Equal(("Rejected", "outOfStock"), (dto!.Status, dto.RejectReason));
    }

    [Fact]
    public async Task Public_order_has_no_staff_fields()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);

        var r = await Place(factory.CreateClient(), s.Code, Guid.NewGuid(), [Line(tea)]);
        var json = JsonDocument.Parse(await r.Content.ReadAsStringAsync()).RootElement;

        Assert.Equal(["createdAtUtc", "id", "lines", "rejectReason", "status", "total"],
            json.EnumerateObject().Select(p => p.Name).Order().ToArray());
    }
}

public class PublicOrderRateLimitTests(OrderLimitFactory factory) : IClassFixture<OrderLimitFactory>
{
    [Fact]
    public async Task Order_posts_rate_limited_per_code_429()
    {
        var s = await PublicOrderHelpers.SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var other = await PublicOrderHelpers.SetupAsync(factory, shopName: "Other");
        var http = factory.CreateClient();

        // Cancelling counts too (3 allowed per code): place, place, cancel.
        var first = Guid.NewGuid();
        Assert.Equal(HttpStatusCode.Created, (await PublicOrderHelpers.PlaceAsync(http, s.Code, first, [PublicOrderHelpers.Line(tea)])).StatusCode);
        Assert.Equal(HttpStatusCode.Created, (await PublicOrderHelpers.PlaceAsync(http, s.Code, Guid.NewGuid(), [PublicOrderHelpers.Line(tea)])).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await http.PostAsync($"/api/public/v1/o/{s.Code}/orders/{first}/cancel", null)).StatusCode);
        var fourth = await PublicOrderHelpers.PlaceAsync(http, s.Code, Guid.NewGuid(), [PublicOrderHelpers.Line(tea)]);

        Assert.Equal(HttpStatusCode.TooManyRequests, fourth.StatusCode);
        // Another code is unaffected, and reading the status is not limited per code.
        var otherTea = await PublicOrderHelpers.ProductAsync(other.Owner, "Tea", 5m);
        Assert.Equal(HttpStatusCode.Created, (await PublicOrderHelpers.PlaceAsync(http, other.Code, Guid.NewGuid(), [PublicOrderHelpers.Line(otherTea)])).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await http.GetAsync($"/api/public/v1/o/{s.Code}/orders/{first}")).StatusCode);
    }
}

public class PublicPostLimitTests(PublicLimitFactory factory) : IClassFixture<PublicLimitFactory>
{
    [Fact]
    public async Task Order_posts_keep_the_per_ip_limit()
    {
        var http = factory.CreateClient();
        var path = $"/api/public/v1/o/{new string('a', 43)}/orders/{Guid.NewGuid()}/cancel";

        for (var i = 0; i < 5; i++)
            Assert.Equal(HttpStatusCode.NotFound, (await http.PostAsync(path, null)).StatusCode);

        Assert.Equal(HttpStatusCode.TooManyRequests, (await http.PostAsync(path, null)).StatusCode);
    }
}

public class PublicStatusLimitTests(PublicLimitFactory factory) : IClassFixture<PublicLimitFactory>
{
    [Fact]
    public async Task Status_route_still_answers_after_the_menu_limit_is_spent()
    {
        var s = await PublicOrderHelpers.SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var http = factory.CreateClient();
        var id = Guid.NewGuid();
        Assert.Equal(HttpStatusCode.Created, (await PublicOrderHelpers.PlaceAsync(http, s.Code, id, [PublicOrderHelpers.Line(tea)])).StatusCode);
        for (var i = 0; i < 5; i++) await http.GetAsync($"/api/public/v1/o/{s.Code}/menu");
        Assert.Equal(HttpStatusCode.TooManyRequests, (await http.GetAsync($"/api/public/v1/o/{s.Code}/menu")).StatusCode);

        for (var i = 0; i < 8; i++)
            Assert.Equal(HttpStatusCode.OK, (await http.GetAsync($"/api/public/v1/o/{s.Code}/orders/{id}")).StatusCode);
    }
}
