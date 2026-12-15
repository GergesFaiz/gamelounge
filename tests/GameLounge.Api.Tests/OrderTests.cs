using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.Threading.Channels;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Tests.Support;
using Microsoft.AspNetCore.Http.Connections;
using Microsoft.AspNetCore.SignalR.Client;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace GameLounge.Api.Tests;

public class OrderTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private sealed record OrderView(Guid Id, Guid DeviceId, string DeviceName, Guid SessionId, string Status, string? RejectReason, string? RejectNote,
        decimal Total, DateTimeOffset CreatedAtUtc, DateTimeOffset? DecidedAtUtc);
    private sealed record PushedDevice(Guid DeviceId, int PendingOrders);

    private static Task<PublicOrderHelpers.Setup> SetupAsync(ApiFactory f, bool startSession = true, string shop = "Staff Order Shop") =>
        PublicOrderHelpers.SetupAsync(f, startSession, shop);

    private static object Line(Guid p, int q = 1) => PublicOrderHelpers.Line(p, q);

    private async Task<Guid> PlaceOrderAsync(string code, params object[] lines)
    {
        var id = Guid.NewGuid();
        (await PublicOrderHelpers.PlaceAsync(factory.CreateClient(), code, id, lines)).EnsureSuccessStatusCode();
        return id;
    }

    private static Task<HttpResponseMessage> Accept(HttpClient c, Guid id) => c.PostAsync($"/api/v1/orders/{id}/accept", null);

    private static Task<HttpResponseMessage> Reject(HttpClient c, Guid id, string reason, string? note = null) =>
        c.PostAsJsonAsync($"/api/v1/orders/{id}/reject", new { reason, note });

    private static async Task<string?> CodeOf(HttpResponseMessage r) =>
        JsonDocument.Parse(await r.Content.ReadAsStringAsync()).RootElement.TryGetProperty("code", out var c) ? c.GetString() : null;

    private static async Task<OrderView> View(HttpResponseMessage r) => (await r.Content.ReadFromJsonAsync<OrderView>())!;

    private async Task<List<SessionItem>> ItemsAsync(Guid sessionId)
    {
        using var scope = factory.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        return await db.SessionItems.IgnoreQueryFilters().Where(i => i.SessionId == sessionId).OrderBy(i => i.Name).ToListAsync();
    }

    private static async Task<JsonElement[]> FloorDevicesAsync(HttpClient owner, Guid branch) =>
        JsonDocument.Parse(await owner.GetStringAsync($"/api/v1/branches/{branch}/floor")).RootElement.GetProperty("devices").EnumerateArray()
            .Select(e => e.Clone()).ToArray();

    private static async Task<int> PendingOn(HttpClient owner, Guid branch, Guid device) =>
        (await FloorDevicesAsync(owner, branch)).Single(d => d.GetProperty("deviceId").GetGuid() == device).GetProperty("pendingOrders").GetInt32();

    private sealed record ItemView(Guid ProductId, string Name, decimal UnitPrice, int Quantity, bool FromOrder);

    [Fact]
    public async Task Session_items_list_marks_lines_from_accepted_orders()
    {
        var s = await SetupAsync(factory, shop: "Items List Shop");
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var juice = await PublicOrderHelpers.ProductAsync(s.Owner, "Juice", 8m);
        (await s.Owner.PostAsJsonAsync($"/api/v1/sessions/{s.Session!.Id}/items", new { productId = tea, quantity = 1 })).EnsureSuccessStatusCode();
        (await Accept(s.Owner, await PlaceOrderAsync(s.Code, Line(tea, 2), Line(juice)))).EnsureSuccessStatusCode();

        var r = await s.Owner.GetAsync($"/api/v1/sessions/{s.Session.Id}/items");

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var items = (await r.Content.ReadFromJsonAsync<ItemView[]>())!;
        Assert.Equal([("Juice", 1, true), ("Tea", 1, false), ("Tea", 2, true)], items.Select(i => (i.Name, i.Quantity, i.FromOrder)));
    }

    [Fact]
    public async Task Session_items_list_of_another_shop_or_unknown_session_is_404()
    {
        var mine = await SetupAsync(factory, shop: "Items Mine Shop");
        var other = await SetupAsync(factory, shop: "Items Other Shop");

        Assert.Equal(HttpStatusCode.NotFound, (await other.Owner.GetAsync($"/api/v1/sessions/{mine.Session!.Id}/items")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await mine.Owner.GetAsync($"/api/v1/sessions/{Guid.NewGuid()}/items")).StatusCode);
    }

    [Fact]
    public async Task Accept_adds_lines_to_the_bill()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var juice = await PublicOrderHelpers.ProductAsync(s.Owner, "Juice", 8m);
        var id = await PlaceOrderAsync(s.Code, Line(tea, 2), Line(juice));

        var r = await Accept(s.Owner, id);

        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var order = await View(r);
        Assert.Equal("Accepted", order.Status);
        Assert.NotNull(order.DecidedAtUtc);
        Assert.Equal(18m, (await TestClients.BillAsync(s.Owner, s.Session!.Id)).ItemsTotal);
        var items = await ItemsAsync(s.Session.Id);
        Assert.Equal([("Juice", 1, true), ("Tea", 2, true)], items.Select(i => (i.Name, i.Quantity, i.FromOrder)));

        // Accepting again answers with the stored result and adds nothing.
        var again = await Accept(s.Owner, id);
        Assert.Equal(HttpStatusCode.OK, again.StatusCode);
        Assert.Equal("Accepted", (await View(again)).Status);
        Assert.Equal(18m, (await TestClients.BillAsync(s.Owner, s.Session.Id)).ItemsTotal);
    }

    [Fact]
    public async Task Accept_uses_the_price_the_player_saw()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var id = await PlaceOrderAsync(s.Code, Line(tea, 2));
        (await s.Owner.PatchAsJsonAsync($"/api/v1/products/{tea}", new { price = 9m })).EnsureSuccessStatusCode();

        (await Accept(s.Owner, id)).EnsureSuccessStatusCode();

        Assert.Equal(10m, (await TestClients.BillAsync(s.Owner, s.Session!.Id)).ItemsTotal);
    }

    [Fact]
    public async Task Order_lines_stay_apart_from_counter_lines_of_the_same_product()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        (await s.Owner.PostAsJsonAsync($"/api/v1/sessions/{s.Session!.Id}/items", new { productId = tea, quantity = 1 })).EnsureSuccessStatusCode();
        var id = await PlaceOrderAsync(s.Code, Line(tea, 2));

        (await Accept(s.Owner, id)).EnsureSuccessStatusCode();

        var items = await ItemsAsync(s.Session.Id);
        Assert.Equal([(1, false), (2, true)], items.OrderBy(i => i.FromOrder).Select(i => (i.Quantity, i.FromOrder)));
    }

    [Fact]
    public async Task Parallel_accepts_add_lines_once()
    {
        var s = await SetupAsync(factory);
        var (second, _, _) = await TestClients.AsRole(factory, s.Owner, "Manager");
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);

        for (var round = 1; round <= 5; round++)
        {
            var id = await PlaceOrderAsync(s.Code, Line(tea, 2));

            var results = await Task.WhenAll(Accept(s.Owner, id), Accept(second, id));

            Assert.All(results, r => Assert.True(r.StatusCode is HttpStatusCode.OK or HttpStatusCode.Conflict, $"round {round}: {r.StatusCode}"));
            Assert.Contains(results, r => r.StatusCode == HttpStatusCode.OK);
            Assert.Equal(2 * round, Assert.Single(await ItemsAsync(s.Session!.Id)).Quantity);
        }
    }

    [Fact]
    public async Task Order_follows_its_session_after_move()
    {
        var s = await SetupAsync(factory);
        var other = await TestClients.CreateDeviceAsync(s.Owner, s.Branch, "PS5-2");
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var id = await PlaceOrderAsync(s.Code, Line(tea, 2));
        (await s.Owner.PostAsJsonAsync($"/api/v1/sessions/{s.Session!.Id}/move", new { deviceId = other.Id })).EnsureSuccessStatusCode();

        Assert.Equal(1, await PendingOn(s.Owner, s.Branch, other.Id));
        Assert.Equal(0, await PendingOn(s.Owner, s.Branch, s.Device.Id));
        var listed = Assert.Single((await s.Owner.GetFromJsonAsync<OrderView[]>($"/api/v1/branches/{s.Branch}/orders"))!);
        Assert.Equal((other.Id, "PS5-2"), (listed.DeviceId, listed.DeviceName));

        var accepted = await View(await Accept(s.Owner, id));
        Assert.Equal((other.Id, "PS5-2"), (accepted.DeviceId, accepted.DeviceName));

        Assert.Equal(2, Assert.Single(await ItemsAsync(s.Session.Id)).Quantity);
        Assert.Equal(0, await PendingOn(s.Owner, s.Branch, other.Id));
    }

    [Fact]
    public async Task Reject_needs_a_known_reason_and_note_for_other_422()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var id = await PlaceOrderAsync(s.Code, Line(tea));

        Assert.Equal((HttpStatusCode)422, (await Reject(s.Owner, id, "nonsense")).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await Reject(s.Owner, id, "other")).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await Reject(s.Owner, id, "other", "   ")).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await Reject(s.Owner, id, "other", new string('x', 101))).StatusCode);
        Assert.Equal((HttpStatusCode)422, (await Reject(s.Owner, id, "outOfStock", new string('x', 101))).StatusCode);

        var ok = await Reject(s.Owner, id, "other", "closing soon");
        Assert.Equal(HttpStatusCode.OK, ok.StatusCode);
        var order = await View(ok);
        Assert.Equal(("Rejected", "other", "closing soon"), (order.Status, order.RejectReason, order.RejectNote));
        Assert.NotNull(order.DecidedAtUtc);
        Assert.Empty(await ItemsAsync(s.Session!.Id));

        // Rejecting again answers with the stored result.
        var again = await Reject(s.Owner, id, "duplicate");
        Assert.Equal(HttpStatusCode.OK, again.StatusCode);
        Assert.Equal("other", (await View(again)).RejectReason);
    }

    [Fact]
    public async Task Accepting_a_rejected_order_409_notPending()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var rejected = await PlaceOrderAsync(s.Code, Line(tea));
        var accepted = await PlaceOrderAsync(s.Code, Line(tea));
        var cancelled = await PlaceOrderAsync(s.Code, Line(tea));
        (await Reject(s.Owner, rejected, "outOfStock")).EnsureSuccessStatusCode();
        (await Accept(s.Owner, accepted)).EnsureSuccessStatusCode();
        (await factory.CreateClient().PostAsync($"/api/public/v1/o/{s.Code}/orders/{cancelled}/cancel", null)).EnsureSuccessStatusCode();

        var a = await Accept(s.Owner, rejected);
        Assert.Equal(HttpStatusCode.Conflict, a.StatusCode);
        Assert.Equal("notPending", await CodeOf(a));
        var b = await Reject(s.Owner, accepted, "wrongOrder");
        Assert.Equal(HttpStatusCode.Conflict, b.StatusCode);
        Assert.Equal("notPending", await CodeOf(b));
        var c = await Accept(s.Owner, cancelled);
        Assert.Equal(HttpStatusCode.Conflict, c.StatusCode);
        Assert.Equal("notPending", await CodeOf(c));
        Assert.Equal(HttpStatusCode.Conflict, (await Reject(s.Owner, cancelled, "duplicate")).StatusCode);
        Assert.Equal(5m, (await TestClients.BillAsync(s.Owner, s.Session!.Id)).ItemsTotal);
    }

    [Fact]
    public async Task Accepting_after_the_session_is_gone_409_noSession_but_reject_still_works()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var toAccept = await PlaceOrderAsync(s.Code, Line(tea));
        var toReject = await PlaceOrderAsync(s.Code, Line(tea));
        using (var scope = factory.Services.CreateScope())
        {
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            await db.Sessions.IgnoreQueryFilters().Where(x => x.Id == s.Session!.Id)
                .ExecuteUpdateAsync(u => u.SetProperty(x => x.Status, SessionStatus.Closed));
        }

        var a = await Accept(s.Owner, toAccept);
        Assert.Equal(HttpStatusCode.Conflict, a.StatusCode);
        Assert.Equal("noSession", await CodeOf(a));
        Assert.Equal(HttpStatusCode.OK, (await Reject(s.Owner, toReject, "other", "session ended")).StatusCode);
        Assert.Empty(await ItemsAsync(s.Session!.Id));
    }

    [Fact]
    public async Task Checkout_with_pending_order_409_pendingOrders()
    {
        var s = await SetupAsync(factory);
        await TestClients.OpenShiftAsync(s.Owner, s.Branch);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var id = await PlaceOrderAsync(s.Code, Line(tea));
        object body = new { discount = 0m, payments = new[] { new { method = "Cash", amount = 1000m } } };

        var blocked = await s.Owner.PostAsJsonAsync($"/api/v1/sessions/{s.Session!.Id}/checkout", body);

        Assert.Equal(HttpStatusCode.Conflict, blocked.StatusCode);
        Assert.Equal("pendingOrders", await CodeOf(blocked));

        (await Reject(s.Owner, id, "outOfStock")).EnsureSuccessStatusCode();
        var ok = await s.Owner.PostAsJsonAsync($"/api/v1/sessions/{s.Session.Id}/checkout", body);
        Assert.Equal(HttpStatusCode.OK, ok.StatusCode);
    }

    [Fact]
    public async Task Floor_snapshot_counts_pending_orders()
    {
        var s = await SetupAsync(factory);
        var idle = await TestClients.CreateDeviceAsync(s.Owner, s.Branch, "PS5-idle");
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var first = await PlaceOrderAsync(s.Code, Line(tea));
        await PlaceOrderAsync(s.Code, Line(tea));

        Assert.Equal(2, await PendingOn(s.Owner, s.Branch, s.Device.Id));
        Assert.Equal(0, await PendingOn(s.Owner, s.Branch, idle.Id));

        (await Accept(s.Owner, first)).EnsureSuccessStatusCode();
        Assert.Equal(1, await PendingOn(s.Owner, s.Branch, s.Device.Id));
    }

    [Fact]
    public async Task List_defaults_to_pending_oldest_first_and_all_covers_24_hours()
    {
        var s = await SetupAsync(factory);
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var old = await PlaceOrderAsync(s.Code, Line(tea));
        factory.Clock.Advance(TimeSpan.FromHours(25));
        var first = await PlaceOrderAsync(s.Code, Line(tea));
        (await Reject(s.Owner, first, "duplicate")).EnsureSuccessStatusCode();
        factory.Clock.Advance(TimeSpan.FromMinutes(1));
        var second = await PlaceOrderAsync(s.Code, Line(tea));
        factory.Clock.Advance(TimeSpan.FromMinutes(1));
        var third = await PlaceOrderAsync(s.Code, Line(tea));
        var (cashier, _, _) = await TestClients.AsRole(factory, s.Owner, "Cashier");

        var pending = await cashier.GetFromJsonAsync<OrderView[]>($"/api/v1/branches/{s.Branch}/orders");
        var all = await cashier.GetFromJsonAsync<OrderView[]>($"/api/v1/branches/{s.Branch}/orders?status=all");

        // Pending has no time limit; "all" is the last 24 hours.
        Assert.Equal([old, second, third], pending!.Select(o => o.Id));
        Assert.Equal([first, second, third], all!.Select(o => o.Id));
    }

    [Fact]
    public async Task Unknown_status_filter_422_and_other_branch_404()
    {
        var s = await SetupAsync(factory);
        var other = await SetupAsync(factory, shop: "Another Shop");

        Assert.Equal((HttpStatusCode)422, (await s.Owner.GetAsync($"/api/v1/branches/{s.Branch}/orders?status=bogus")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await s.Owner.GetAsync($"/api/v1/branches/{other.Branch}/orders")).StatusCode);
    }

    [Fact]
    public async Task Other_shops_order_404()
    {
        var s = await SetupAsync(factory);
        var other = await SetupAsync(factory, shop: "Another Shop");
        var tea = await PublicOrderHelpers.ProductAsync(other.Owner, "Tea", 5m);
        var id = await PlaceOrderAsync(other.Code, Line(tea));

        Assert.Equal(HttpStatusCode.NotFound, (await Accept(s.Owner, id)).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await Reject(s.Owner, id, "outOfStock")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await Accept(s.Owner, Guid.NewGuid())).StatusCode);
    }

    [Fact]
    public async Task Cashier_can_accept_and_reject()
    {
        var s = await SetupAsync(factory);
        var (cashier, _, _) = await TestClients.AsRole(factory, s.Owner, "Cashier");
        var tea = await PublicOrderHelpers.ProductAsync(s.Owner, "Tea", 5m);
        var a = await PlaceOrderAsync(s.Code, Line(tea));
        var b = await PlaceOrderAsync(s.Code, Line(tea));

        Assert.Equal(HttpStatusCode.OK, (await Accept(cashier, a)).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await Reject(cashier, b, "wrongOrder")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await Accept(factory.CreateClient(), a)).StatusCode);
    }

    // --- Realtime ---

    private async Task<(HubConnection Hub, Guid Branch, HttpClient Owner, PublicOrderHelpers.Setup Setup)> HubSetupAsync()
    {
        var phone = TestClients.NewPhone();
        var reg = await factory.CreateClient().PostAsJsonAsync("/api/v1/auth/register-shop",
            new { shopName = "Push shop", ownerName = "Owner", phone, password = TestClients.Password });
        reg.EnsureSuccessStatusCode();
        var token = (await reg.Content.ReadFromJsonAsync<AuthTokens>())!.AccessToken;
        var owner = TestClients.Staying(factory, phone, token);
        var branch = await TestClients.CreateBranchAsync(owner);
        var device = await TestClients.CreateDeviceAsync(owner, branch);
        var code = (await OrderCodeTests.IssueAsync(owner, device.Id)).Code;
        var session = await TestClients.StartSessionAsync(owner, device.Id);
        var hub = new HubConnectionBuilder()
            .WithUrl(new Uri(factory.Server.BaseAddress, "/hubs/floor"), o =>
            {
                o.Transports = HttpTransportType.LongPolling;
                o.HttpMessageHandlerFactory = _ => factory.Server.CreateHandler();
                o.AccessTokenProvider = () => Task.FromResult<string?>(token);
            })
            .Build();
        return (hub, branch, owner, new PublicOrderHelpers.Setup(owner, branch, device, code, session));
    }

    [Fact]
    public async Task Accept_pushes_OrderUpdated_and_device_state()
    {
        var (hub, branch, owner, s) = await HubSetupAsync();
        await using var _ = hub;
        var tea = await PublicOrderHelpers.ProductAsync(owner, "Tea", 5m);
        var id = await PlaceOrderAsync(s.Code, Line(tea));
        var orders = Channel.CreateUnbounded<OrderView>();
        var devices = Channel.CreateUnbounded<PushedDevice>();
        hub.On<OrderView>("OrderUpdated", o => orders.Writer.TryWrite(o));
        hub.On<PushedDevice>("DeviceStateChanged", d => devices.Writer.TryWrite(d));
        await hub.StartAsync();
        await hub.InvokeAsync("JoinBranch", branch);

        (await Accept(owner, id)).EnsureSuccessStatusCode();

        using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(10));
        var pushed = await orders.Reader.ReadAsync(cts.Token);
        Assert.Equal((id, "Accepted"), (pushed.Id, pushed.Status));
        var device = await devices.Reader.ReadAsync(cts.Token);
        Assert.Equal((s.Device.Id, 0), (device.DeviceId, device.PendingOrders));
    }

    [Fact]
    public async Task Cancel_after_move_clears_the_badge_on_the_new_device()
    {
        var (hub, branch, owner, s) = await HubSetupAsync();
        await using var _ = hub;
        var other = await TestClients.CreateDeviceAsync(owner, branch, "PS5-2");
        var tea = await PublicOrderHelpers.ProductAsync(owner, "Tea", 5m);
        var id = await PlaceOrderAsync(s.Code, Line(tea));
        (await owner.PostAsJsonAsync($"/api/v1/sessions/{s.Session!.Id}/move", new { deviceId = other.Id })).EnsureSuccessStatusCode();
        var devices = Channel.CreateUnbounded<PushedDevice>();
        var orders = Channel.CreateUnbounded<OrderView>();
        hub.On<PushedDevice>("DeviceStateChanged", d => devices.Writer.TryWrite(d));
        hub.On<OrderView>("OrderUpdated", o => orders.Writer.TryWrite(o));
        await hub.StartAsync();
        await hub.InvokeAsync("JoinBranch", branch);

        (await factory.CreateClient().PostAsync($"/api/public/v1/o/{s.Code}/orders/{id}/cancel", null)).EnsureSuccessStatusCode();

        using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(10));
        var pushed = await orders.Reader.ReadAsync(cts.Token);
        Assert.Equal((other.Id, "PS5-2"), (pushed.DeviceId, pushed.DeviceName));
        var seen = new Dictionary<Guid, int>();
        while (!seen.ContainsKey(other.Id) || !seen.ContainsKey(s.Device.Id))
        {
            var d = await devices.Reader.ReadAsync(cts.Token);
            seen[d.DeviceId] = d.PendingOrders;
        }
        Assert.Equal(0, seen[other.Id]);
        Assert.Equal(0, seen[s.Device.Id]);
    }

    [Fact]
    public async Task Place_and_cancel_push_the_device_count()
    {
        var (hub, branch, owner, s) = await HubSetupAsync();
        await using var _ = hub;
        var tea = await PublicOrderHelpers.ProductAsync(owner, "Tea", 5m);
        var devices = Channel.CreateUnbounded<PushedDevice>();
        hub.On<PushedDevice>("DeviceStateChanged", d => devices.Writer.TryWrite(d));
        await hub.StartAsync();
        await hub.InvokeAsync("JoinBranch", branch);
        var http = factory.CreateClient();

        var id = await PlaceOrderAsync(s.Code, Line(tea));
        using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(10));
        Assert.Equal(1, (await devices.Reader.ReadAsync(cts.Token)).PendingOrders);

        (await http.PostAsync($"/api/public/v1/o/{s.Code}/orders/{id}/cancel", null)).EnsureSuccessStatusCode();
        Assert.Equal(0, (await devices.Reader.ReadAsync(cts.Token)).PendingOrders);
    }
}
