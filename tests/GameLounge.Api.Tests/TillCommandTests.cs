using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Nodes;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Tests.Support;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace GameLounge.Api.Tests;

/// <summary>A branch with one device (40/60 per hour), one product (Tea, 5) and the ids a till would know.</summary>
public sealed record Till(HttpClient Owner, Guid OwnerId, Guid Branch, DeviceDto Device, Guid Tea, string Code)
{
    public static async Task<Till> CreateAsync(ApiFactory factory, string shop, bool openShift = true)
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory, shop);
        var branch = await TestClients.CreateBranchAsync(owner);
        var device = await TestClients.CreateDeviceAsync(owner, branch, single: 40m, multi: 60m);
        var tea = await PublicOrderHelpers.ProductAsync(owner, "Tea", 5m);
        var code = (await OrderCodeTests.IssueAsync(owner, device.Id)).Code;
        if (openShift) await TestClients.OpenShiftAsync(owner, branch, 100m);
        return new Till(owner, await UserIdAsync(owner), branch, device, tea, code);
    }

    public static async Task<Guid> UserIdAsync(HttpClient c) =>
        JsonDocument.Parse(await c.GetStringAsync("/api/v1/me")).RootElement.GetProperty("userId").GetGuid();

    /// <summary>One command; <paramref name="more"/> adds the type's own fields.</summary>
    public JsonObject Command(string type, DateTimeOffset at, object? more = null, Guid? by = null)
    {
        var c = JsonSerializer.SerializeToNode(more ?? new { }, JsonSerializerOptions.Web)!.AsObject();
        c["id"] = Guid.NewGuid();
        c["type"] = type;
        c["atUtc"] = at;
        c["byUserId"] = by ?? OwnerId;
        return c;
    }

    public async Task<JsonElement> SendAsync(HttpClient client, params JsonObject[] commands)
    {
        var r = await client.PostAsJsonAsync($"/api/v1/branches/{Branch}/till/commands",
            new JsonObject { ["commands"] = new JsonArray(commands.Select(c => c.DeepClone()).ToArray()) });
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        return JsonDocument.Parse(await r.Content.ReadAsStringAsync()).RootElement.Clone();
    }

    public Task<JsonElement> SendAsync(params JsonObject[] commands) => SendAsync(Owner, commands);

    public static string[] Outcomes(JsonElement response) =>
        response.GetProperty("results").EnumerateArray().Select(r =>
            r.GetProperty("outcome").GetString() == "rejected" ? "rejected:" + r.GetProperty("code").GetString() : r.GetProperty("outcome").GetString()!).ToArray();
}

public class TillCommandTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private async Task<T> Db<T>(Func<AppDbContext, Task<T>> read)
    {
        using var scope = factory.Services.CreateScope();
        return await read(scope.ServiceProvider.GetRequiredService<AppDbContext>());
    }

    private Task<List<TillCommandLog>> Log(Till t) =>
        Db(db => db.TillCommands.IgnoreQueryFilters().Where(c => c.BranchId == t.Branch).OrderBy(c => c.ReceivedAtUtc).ToListAsync());

    private Task<Session> Session(Guid id) =>
        Db(db => db.Sessions.IgnoreQueryFilters().Include(s => s.Segments).SingleAsync(s => s.Id == id));

    private static JsonObject[] Day(Till t, Guid session, Guid device2, DateTimeOffset from) =>
    [
        t.Command("start", from, new { sessionId = session, deviceId = t.Device.Id, mode = "single", controllers = 2, ratePerHour = 40m }),
        t.Command("item", from.AddMinutes(5), new { sessionId = session, productId = t.Tea, quantity = 2, unitPrice = 5m }),
        t.Command("pause", from.AddMinutes(30), new { sessionId = session }),
        t.Command("resume", from.AddMinutes(45), new { sessionId = session, ratePerHour = 40m }),
        t.Command("move", from.AddMinutes(75), new { sessionId = session, deviceId = device2, ratePerHour = 40m }),
        t.Command("checkout", from.AddMinutes(105), new { sessionId = session, total = 70m, payments = new[] { new { method = "Cash", amount = 100m } } }),
    ];

    [Fact]
    public async Task An_offline_day_replayed_keeps_the_tills_times_and_totals()
    {
        var t = await Till.CreateAsync(factory, "Offline Day");
        var device2 = await TestClients.CreateDeviceAsync(t.Owner, t.Branch, "PS5-2", single: 40m, multi: 60m);
        var from = factory.Clock.GetUtcNow();
        factory.Clock.Advance(TimeSpan.FromHours(3));
        var session = Guid.NewGuid();

        var response = await t.SendAsync(Day(t, session, device2.Id, from));

        Assert.Equal(Enumerable.Repeat("applied", 6), Till.Outcomes(response));
        var s = await Session(session);
        Assert.Equal(SessionStatus.Closed, s.Status);
        Assert.Equal(from, s.StartedAtUtc);
        Assert.Equal(from.AddMinutes(105), s.ClosedAtUtc);
        // 90 played minutes at 40 = 60, plus two teas.
        Assert.Equal(70m, s.TotalAtClose);
        Assert.Equal(3, s.Segments.Count);
        var shift = response.GetProperty("snapshot").GetProperty("shift");
        Assert.Equal(170m, shift.GetProperty("expectedCash").GetDecimal());
        Assert.Empty(response.GetProperty("snapshot").GetProperty("sessions").EnumerateArray());
        Assert.All(await Log(t), l => Assert.Equal("", l.Flags));
    }

    [Fact]
    public async Task The_same_batch_twice_applies_once()
    {
        var t = await Till.CreateAsync(factory, "Twice Shop");
        var device2 = await TestClients.CreateDeviceAsync(t.Owner, t.Branch, "PS5-2", single: 40m, multi: 60m);
        var from = factory.Clock.GetUtcNow();
        factory.Clock.Advance(TimeSpan.FromHours(3));
        var batch = Day(t, Guid.NewGuid(), device2.Id, from);
        await t.SendAsync(batch);

        var again = await t.SendAsync(batch);

        Assert.Equal(Enumerable.Repeat("duplicate", 6), Till.Outcomes(again));
        Assert.Equal(170m, again.GetProperty("snapshot").GetProperty("shift").GetProperty("expectedCash").GetDecimal());
        Assert.Equal(6, (await Log(t)).Count);
    }

    [Fact]
    public async Task A_rejected_command_does_not_stop_the_next_and_stays_rejected_when_resent()
    {
        var t = await Till.CreateAsync(factory, "Busy Shop");
        await TestClients.StartSessionAsync(t.Owner, t.Device.Id);
        var device2 = await TestClients.CreateDeviceAsync(t.Owner, t.Branch, "PS5-2", single: 40m, multi: 60m);
        var now = factory.Clock.GetUtcNow();
        var batch = new[]
        {
            t.Command("start", now, new { sessionId = Guid.NewGuid(), deviceId = t.Device.Id, mode = "single", controllers = 2 }),
            t.Command("start", now, new { sessionId = Guid.NewGuid(), deviceId = device2.Id, mode = "single", controllers = 2 }),
        };

        Assert.Equal(["rejected:deviceBusy", "applied"], Till.Outcomes(await t.SendAsync(batch)));
        Assert.Equal(["rejected:deviceBusy", "duplicate"], Till.Outcomes(await t.SendAsync(batch)));
    }

    [Fact]
    public async Task Checkout_replayed_offline_rejects_orders_the_till_never_saw()
    {
        var t = await Till.CreateAsync(factory, "Unseen Shop");
        var session = (await TestClients.StartSessionAsync(t.Owner, t.Device.Id)).Id;
        var order = Guid.NewGuid();
        (await PublicOrderHelpers.PlaceAsync(factory.CreateClient(), t.Code, order, [PublicOrderHelpers.Line(t.Tea)])).EnsureSuccessStatusCode();
        var now = factory.Clock.GetUtcNow();
        object checkout = new { sessionId = session, total = 0m };

        var live = t.Command("checkout", now, checkout);
        live["live"] = true;
        Assert.Equal(["rejected:pendingOrders"], Till.Outcomes(await t.SendAsync(live)));
        // The answer to a live send may be lost: the resend, no longer live, is decided afresh.
        live["live"] = false;
        Assert.Equal(["applied"], Till.Outcomes(await t.SendAsync(live)));

        var stored = await Db(db => db.Orders.IgnoreQueryFilters().SingleAsync(o => o.Id == order));
        Assert.Equal(OrderStatus.Rejected, stored.Status);
        Assert.Contains("autoRejectedOrders", (await Log(t)).Last().Flags);
    }

    [Fact]
    public async Task Accept_and_reject_replay_and_a_cancelled_order_accepted_offline_is_still_billed()
    {
        var t = await Till.CreateAsync(factory, "Orders Replay");
        var session = (await TestClients.StartSessionAsync(t.Owner, t.Device.Id)).Id;
        var http = factory.CreateClient();
        var accepted = Guid.NewGuid();
        var rejected = Guid.NewGuid();
        var cancelled = Guid.NewGuid();
        foreach (var id in new[] { accepted, rejected, cancelled })
            (await PublicOrderHelpers.PlaceAsync(http, t.Code, id, [PublicOrderHelpers.Line(t.Tea)])).EnsureSuccessStatusCode();
        (await http.PostAsync($"/api/public/v1/o/{t.Code}/orders/{cancelled}/cancel", null)).EnsureSuccessStatusCode();
        var now = factory.Clock.GetUtcNow();

        var response = await t.SendAsync(
            t.Command("accept", now, new { orderId = accepted }),
            t.Command("reject", now, new { orderId = rejected, reason = "outOfStock" }),
            t.Command("accept", now, new { orderId = cancelled }));

        Assert.Equal(["applied", "applied", "applied"], Till.Outcomes(response));
        Assert.Equal(10m, (await TestClients.BillAsync(t.Owner, session)).ItemsTotal);
        Assert.Contains("cancelledByPlayer", (await Log(t)).Last().Flags);
    }

    [Fact]
    public async Task Odd_commands_are_applied_as_the_till_did_them_and_flagged()
    {
        var t = await Till.CreateAsync(factory, "Flag Shop");
        var session = Guid.NewGuid();
        var now = factory.Clock.GetUtcNow();
        (await t.Owner.PatchAsJsonAsync($"/api/v1/devices/{t.Device.Id}", new { isActive = false })).EnsureSuccessStatusCode();
        (await t.Owner.PatchAsJsonAsync($"/api/v1/products/{t.Tea}", new { isActive = false, price = 9m })).EnsureSuccessStatusCode();
        var suspect = t.Command("pause", now, new { sessionId = session });
        suspect["clockSuspect"] = true;

        var response = await t.SendAsync(
            t.Command("start", now.AddHours(2), new { sessionId = session, deviceId = t.Device.Id, mode = "single", controllers = 2, ratePerHour = 30m }),
            t.Command("item", now, new { sessionId = session, productId = t.Tea, quantity = 1, unitPrice = 5m }),
            suspect,
            t.Command("checkout", now, new { sessionId = session, total = 4m, discount = 1m, payments = new[] { new { method = "Cash", amount = 4m } } }));

        Assert.Equal(Enumerable.Repeat("applied", 4), Till.Outcomes(response));
        var s = await Session(session);
        Assert.Equal(now, s.StartedAtUtc);   // a time from the future is pulled back to now
        Assert.Equal(30m, s.Segments.Single().RatePerHour);
        Assert.Equal(4m, s.TotalAtClose);
        var flags = (await Log(t)).SelectMany(l => l.Flags.Split(',', StringSplitOptions.RemoveEmptyEntries)).ToHashSet();
        Assert.Superset(new HashSet<string> { "futureTime", "rateChanged", "disabledDevice", "priceChanged", "disabledProduct", "clockSuspect" }, flags);
    }

    [Fact]
    public async Task A_total_that_differs_from_the_servers_is_kept_and_flagged()
    {
        var t = await Till.CreateAsync(factory, "Mismatch Shop");
        var session = (await TestClients.StartSessionAsync(t.Owner, t.Device.Id)).Id;
        factory.Clock.Advance(TimeSpan.FromHours(1));

        await t.SendAsync(t.Command("checkout", factory.Clock.GetUtcNow(), new { sessionId = session, total = 25m, payments = new[] { new { method = "Cash", amount = 25m } } }));

        Assert.Equal(25m, (await Session(session)).TotalAtClose);
        Assert.Contains("totalMismatch", (await Log(t)).Single().Flags);
    }

    [Fact]
    public async Task A_cashier_cannot_discount_even_through_the_batch()
    {
        var t = await Till.CreateAsync(factory, "Discount Shop");
        var (cashier, cashierId, _) = await TestClients.AsRole(factory, t.Owner, "Cashier");
        var session = (await TestClients.StartSessionAsync(t.Owner, t.Device.Id)).Id;
        factory.Clock.Advance(TimeSpan.FromHours(1));
        var now = factory.Clock.GetUtcNow();
        object checkout = new { sessionId = session, total = 30m, discount = 10m, payments = new[] { new { method = "Cash", amount = 30m } } };

        Assert.Equal(["rejected:forbidden"], Till.Outcomes(await t.SendAsync(cashier, t.Command("checkout", now, checkout, by: cashierId))));
        // A manager's discount uploaded from a cashier's sign-in goes through, visibly.
        Assert.Equal(["applied"], Till.Outcomes(await t.SendAsync(cashier, t.Command("checkout", now, checkout))));
        Assert.Contains("cashierDiscount", (await Log(t)).Last().Flags);
    }

    [Fact]
    public async Task Commands_are_attributed_to_the_named_user_of_the_same_shop_only()
    {
        var t = await Till.CreateAsync(factory, "Attribution Shop");
        var other = await Till.CreateAsync(factory, "Stranger Shop");
        var (_, cashierId, _) = await TestClients.AsRole(factory, t.Owner, "Cashier");
        var session = Guid.NewGuid();
        var now = factory.Clock.GetUtcNow();
        object start = new { sessionId = session, deviceId = t.Device.Id, mode = "single", controllers = 2 };

        Assert.Equal(["rejected:unknownUser"], Till.Outcomes(await t.SendAsync(t.Command("start", now, start, by: other.OwnerId))));
        Assert.Equal(["applied"], Till.Outcomes(await t.SendAsync(t.Command("start", now, start, by: cashierId))));
        Assert.Equal(cashierId, (await Session(session)).StartedByUserId);
    }

    [Fact]
    public async Task Another_shops_ids_and_branch_are_refused()
    {
        var mine = await Till.CreateAsync(factory, "Mine Cmd");
        var theirs = await Till.CreateAsync(factory, "Their Cmd");
        var session = (await TestClients.StartSessionAsync(theirs.Owner, theirs.Device.Id)).Id;
        var now = factory.Clock.GetUtcNow();

        Assert.Equal(["rejected:notFound", "rejected:notFound"], Till.Outcomes(await mine.SendAsync(
            mine.Command("pause", now, new { sessionId = session }),
            mine.Command("start", now, new { sessionId = Guid.NewGuid(), deviceId = theirs.Device.Id, mode = "single", controllers = 2 }))));
        var r = await mine.Owner.PostAsJsonAsync($"/api/v1/branches/{theirs.Branch}/till/commands", new { commands = Array.Empty<object>() });
        Assert.Equal(HttpStatusCode.NotFound, r.StatusCode);
    }
    [Fact]
    public async Task A_mode_change_and_a_removed_item_replay()
    {
        var t = await Till.CreateAsync(factory, "Mode Shop");
        var session = Guid.NewGuid();
        var from = factory.Clock.GetUtcNow();
        factory.Clock.Advance(TimeSpan.FromHours(2));

        var response = await t.SendAsync(
            t.Command("start", from, new { sessionId = session, deviceId = t.Device.Id, mode = "single", controllers = 2 }),
            t.Command("mode", from.AddMinutes(30), new { sessionId = session, mode = "multi", ratePerHour = 60m }),
            t.Command("item", from.AddMinutes(30), new { sessionId = session, productId = t.Tea, quantity = 3 }),
            t.Command("item", from.AddMinutes(31), new { sessionId = session, productId = t.Tea, quantity = -1 }),
            t.Command("checkout", from.AddMinutes(60), new { sessionId = session, total = 60m, payments = new[] { new { method = "Cash", amount = 60m } } }));

        Assert.Equal(Enumerable.Repeat("applied", 5), Till.Outcomes(response));
        // 30 minutes at 40, 30 at 60, two teas.
        Assert.Equal(60m, (await Session(session)).TotalAtClose);
        Assert.Equal(1, await Db(db => db.ItemRemovals.IgnoreQueryFilters().CountAsync(r => r.SessionId == session && r.AtUtc == from.AddMinutes(31))));
        Assert.All(await Log(t), l => Assert.Equal("", l.Flags));
    }

    [Fact]
    public async Task A_shift_run_offline_matches_the_drawer()
    {
        var t = await Till.CreateAsync(factory, "Shift Replay", openShift: false);
        var from = factory.Clock.GetUtcNow();
        factory.Clock.Advance(TimeSpan.FromHours(2));
        var shift = Guid.NewGuid();
        var sale = Guid.NewGuid();
        object sell = new { saleId = sale, lines = new[] { new { productId = t.Tea, quantity = 4, unitPrice = 5m } }, total = 20m, payments = new[] { new { method = "Cash", amount = 20m } } };

        var response = await t.SendAsync(
            t.Command("openShift", from, new { shiftId = shift, amount = 100m }),
            t.Command("sale", from.AddMinutes(10), sell),
            t.Command("expense", from.AddMinutes(20), new { amount = 30m, note = "ice" }),
            t.Command("sale", from.AddMinutes(30), sell),
            t.Command("closeShift", from.AddMinutes(60), new { shiftId = shift, amount = 90m }));

        Assert.Equal(Enumerable.Repeat("applied", 5), Till.Outcomes(response));
        Assert.Equal(JsonValueKind.Null, response.GetProperty("snapshot").GetProperty("shift").ValueKind);
        var stored = await Db(db => db.Shifts.IgnoreQueryFilters().SingleAsync(s => s.Id == shift));
        Assert.Equal(from, stored.OpenedAtUtc);
        Assert.Equal(from.AddMinutes(60), stored.ClosedAtUtc);
        // 100 + one sale of 20 (the repeat sold nothing) - 30
        Assert.Equal(90m, stored.ExpectedCashAtClose);
        Assert.Equal(90m, stored.CountedCash);
        Assert.Equal(1, await Db(db => db.Sales.IgnoreQueryFilters().CountAsync(s => s.Id == sale)));
    }

    [Fact]
    public async Task A_second_open_shift_and_money_without_a_shift_are_refused()
    {
        var open = await Till.CreateAsync(factory, "Open Already");
        var closed = await Till.CreateAsync(factory, "No Shift", openShift: false);
        var now = factory.Clock.GetUtcNow();

        Assert.Equal(["rejected:shiftOpen"], Till.Outcomes(await open.SendAsync(open.Command("openShift", now, new { shiftId = Guid.NewGuid(), amount = 1m }))));
        Assert.Equal(["rejected:noShift", "rejected:noShift"], Till.Outcomes(await closed.SendAsync(
            closed.Command("expense", now, new { amount = 30m, note = "ice" }),
            closed.Command("sale", now, new { saleId = Guid.NewGuid(), lines = new[] { new { productId = closed.Tea, quantity = 1 } }, total = 5m, payments = new[] { new { method = "Cash", amount = 5m } } }))));
    }

    [Fact]
    public async Task Flags_report_lists_flagged_and_refused_commands_for_managers_only()
    {
        var t = await Till.CreateAsync(factory, "Report Shop");
        var (cashier, _, _) = await TestClients.AsRole(factory, t.Owner, "Cashier");
        var now = factory.Clock.GetUtcNow();
        var live = t.Command("pause", now, new { sessionId = Guid.NewGuid() });
        live["live"] = true;
        await t.SendAsync(
            t.Command("start", now, new { sessionId = Guid.NewGuid(), deviceId = t.Device.Id, mode = "single", controllers = 2, ratePerHour = 1m }),
            t.Command("expense", now, new { amount = 5m, note = "ok" }),
            t.Command("pause", now, new { sessionId = Guid.NewGuid() }),
            live);
        var day = DateOnly.FromDateTime(now.UtcDateTime).ToString("yyyy-MM-dd");

        var rows = JsonDocument.Parse(await t.Owner.GetStringAsync($"/api/v1/reports/flags?from={day}&to={day}")).RootElement.EnumerateArray().ToArray();

        // The clean expense and the live refusal (the cashier saw it happen) are not listed.
        Assert.Equal(["start", "pause"], rows.Select(r => r.GetProperty("type").GetString()));
        Assert.Equal("Owner", rows[0].GetProperty("userName").GetString());
        Assert.Equal(["rateChanged"], rows[0].GetProperty("flags").EnumerateArray().Select(f => f.GetString()));
        Assert.Equal("rejected", rows[1].GetProperty("outcome").GetString());
        Assert.Equal("notFound", rows[1].GetProperty("detail").GetString());
        Assert.Equal(HttpStatusCode.Forbidden, (await cashier.GetAsync($"/api/v1/reports/flags?from={day}&to={day}")).StatusCode);
    }

    [Fact]
    public async Task A_command_that_breaks_the_server_is_refused_and_the_rest_still_apply()
    {
        var other = await Till.CreateAsync(factory, "Poison A");
        var taken = Guid.NewGuid();
        await other.SendAsync(other.Command("start", factory.Clock.GetUtcNow(),
            new { sessionId = taken, deviceId = other.Device.Id, mode = "single", controllers = 2, ratePerHour = 40m }));
        var t = await Till.CreateAsync(factory, "Poison B");
        var now = factory.Clock.GetUtcNow();

        var response = await t.SendAsync(
            // An id another shop holds: invisible to this one, and the database will refuse it every time.
            t.Command("start", now, new { sessionId = taken, deviceId = t.Device.Id, mode = "single", controllers = 2, ratePerHour = 40m }),
            t.Command("sale", now, new { saleId = Guid.NewGuid(), lines = new object?[] { null }, total = 5m, payments = new[] { new { method = "Cash", amount = 5m } } }),
            t.Command("expense", now, new { amount = 10m, note = "ice" }));

        var outcomes = Till.Outcomes(response);
        Assert.StartsWith("rejected:", outcomes[0]);
        Assert.StartsWith("rejected:", outcomes[1]);
        Assert.Equal("applied", outcomes[2]);
        Assert.Equal(3, (await Log(t)).Count);
    }
}
