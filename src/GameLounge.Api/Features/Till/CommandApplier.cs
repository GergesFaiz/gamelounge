using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Features.Orders;
using GameLounge.Api.Features.Payments;
using GameLounge.Api.Features.Products;
using GameLounge.Api.Features.Sales;
using GameLounge.Api.Features.Sessions;
using GameLounge.Api.Features.Shifts;
using GameLounge.Domain.Billing;
using GameLounge.Domain.Drawer;
using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace GameLounge.Api.Features.Till;

/// <summary>
/// Records what a till already did. Oddities are flagged, not refused: the drinks were drunk and the money taken.
/// Refused are only commands that cannot be stored, and they never block the ones after them.
/// Each command and its log row are saved in one transaction.
/// </summary>
public sealed partial class CommandApplier(AppDbContext db, Guid branchId, Guid senderId, bool senderIsCashier, ILogger logger)
{
    public const decimal MaxMoney = 1_000_000m;
    public static readonly TimeSpan FutureTolerance = TimeSpan.FromMinutes(5);
    public static readonly TimeSpan OldestPlausible = TimeSpan.FromDays(14);

    private const string Applied = "applied";
    private const string Rejected = "rejected";
    private static readonly string[] Types =
        ["openShift", "expense", "closeShift", "start", "pause", "resume", "mode", "move", "item", "accept", "reject", "checkout", "sale"];

    private sealed class Refused(string code, string detail) : Exception(detail)
    {
        public string Code { get; } = code;
    }

    /// <summary>One command's context: who did it, when, and what was odd about it.</summary>
    private sealed record Step(TillCommand Command, AppUser By, DateTimeOffset At, SortedSet<string> Flags);

    public HashSet<Guid> Devices { get; } = [];
    public HashSet<Guid> Orders { get; } = [];
    public bool ShiftChanged { get; private set; }

    public async Task<CommandResult> ApplyAsync(TillCommand command)
    {
        for (var attempt = 1; ; attempt++)
        {
            try
            {
                return await ApplyOnceAsync(command);
            }
            // Another request changed the same rows, or won the same unique key: read again and decide again.
            catch (DbUpdateConcurrencyException) when (attempt < 3) { }
            catch (DbUpdateException e) when (attempt < 3 && e.InnerException is PostgresException { SqlState: "23505" }) { }
            // Something in this command fails every time: refuse it, or the till resends it forever and nothing
            // behind it gets through. Trouble that passes (the database away, contention) still fails the batch.
            catch (Exception e) when (e is not DbUpdateConcurrencyException && !IsTransient(e))
            {
                logger.LogError(e, "Till command {Id} could not be recorded", command.Id);
                var now = db.Clock.GetUtcNow();
                var at = command.AtUtc.ToUniversalTime();
                return await RefuseAsync(command, at > now + FutureTolerance ? now : at, now,
                    e is DbUpdateException ? "conflict" : "error", "Could not be recorded.", new SortedSet<string>(StringComparer.Ordinal));
            }
        }
    }

    private static bool IsTransient(Exception? e)
    {
        for (; e is not null; e = e.InnerException)
        {
            if (e is PostgresException p) return p.IsTransient;
            if (e is NpgsqlException or TimeoutException or OperationCanceledException) return true;
        }
        return false;
    }

    private async Task<CommandResult> ApplyOnceAsync(TillCommand c)
    {
        db.ChangeTracker.Clear();
        var logged = await db.TillCommands.AsNoTracking().SingleOrDefaultAsync(x => x.Id == c.Id);
        if (logged is not null)
            return new CommandResult(c.Id, logged.Outcome == Applied ? "duplicate" : logged.Outcome, logged.Code, logged.Detail);

        var now = db.Clock.GetUtcNow();
        var at = c.AtUtc.ToUniversalTime();
        var flags = new SortedSet<string>(StringComparer.Ordinal);
        if (at > now + FutureTolerance) { flags.Add("futureTime"); at = now; }
        if (c.ClockSuspect || at < now - OldestPlausible) flags.Add("clockSuspect");

        try
        {
            if (!Types.Contains(c.Type)) throw new Refused("unknownType", "Unknown command.");
            var by = await db.Users.AsNoTracking().SingleOrDefaultAsync(u => u.Id == c.ByUserId)
                ?? throw new Refused("unknownUser", "Unknown user.");
            await RunAsync(new Step(c, by, at, flags));
            Log(c, at, now, Applied, null, null, flags);
            await db.SaveChangesAsync();
            return new CommandResult(c.Id, Applied, null, null);
        }
        catch (Refused e)
        {
            return await RefuseAsync(c, at, now, e.Code, e.Message, flags);
        }
        catch (DbUpdateException e) when (e.InnerException is PostgresException { SqlState: "22001" or "22003" or "23503" })
        {
            return await RefuseAsync(c, at, now, "invalid", "A value cannot be stored.", flags);
        }
    }

    private async Task<CommandResult> RefuseAsync(TillCommand c, DateTimeOffset at, DateTimeOffset now, string code, string detail, SortedSet<string> flags)
    {
        db.ChangeTracker.Clear();
        // A live refusal is shown to the cashier at once. Not storing it lets a resend after a lost answer
        // (no longer live, already reported done) be decided afresh.
        if (!c.Live)
        {
            Log(c, at, now, Rejected, code, detail, flags);
            await db.SaveChangesAsync();
        }
        return new CommandResult(c.Id, Rejected, code, detail);
    }

    private void Log(TillCommand c, DateTimeOffset at, DateTimeOffset now, string outcome, string? code, string? detail, SortedSet<string> flags) =>
        db.TillCommands.Add(new TillCommandLog
        {
            Id = c.Id, BranchId = branchId, Type = Types.Contains(c.Type) ? c.Type : "unknown", AtUtc = at, ReceivedAtUtc = now,
            ByUserId = c.ByUserId, SentByUserId = senderId, Outcome = outcome, Code = code, Detail = detail, Flags = string.Join(',', flags),
        });

    private Task RunAsync(Step s) => s.Command.Type switch
    {
        "start" => StartAsync(s),
        "pause" => PauseAsync(s),
        "resume" => ResumeAsync(s),
        "mode" => ModeAsync(s),
        "move" => MoveAsync(s),
        "item" => ItemAsync(s),
        "accept" => AcceptAsync(s),
        "reject" => RejectAsync(s),
        "checkout" => CheckoutAsync(s),
        "sale" => SaleAsync(s),
        "openShift" => OpenShiftCommandAsync(s),
        "expense" => ExpenseAsync(s),
        "closeShift" => CloseShiftAsync(s),
        _ => throw new Refused("unknownType", "Unknown command."),
    };

    // --- lookups ---

    private static Guid Required(Guid? id, string field) =>
        id is { } value && value != Guid.Empty ? value : throw new Refused("invalid", $"{field} is required.");

    private async Task<Session> SessionAsync(Step s, bool open = true)
    {
        var id = Required(s.Command.SessionId, "sessionId");
        var session = await db.Sessions.Include(x => x.Segments).SingleOrDefaultAsync(x => x.Id == id && x.BranchId == branchId)
            ?? throw new Refused("notFound", "Unknown session.");
        if (open && session.Status == SessionStatus.Closed) throw new Refused("sessionClosed", "Session is already checked out.");
        Devices.Add(session.DeviceId);
        return session;
    }

    private async Task<Device> DeviceAsync(Guid id) =>
        await db.Devices.SingleOrDefaultAsync(d => d.Id == id && d.BranchId == branchId) ?? throw new Refused("notFound", "Unknown device.");

    private async Task<Shift> OpenShiftAsync() =>
        await ShiftService.OpenShiftAsync(db, branchId) ?? throw new Refused("noShift", "No shift is open.");

    private static DeviceMode Mode(string? value) =>
        Enum.TryParse(value, ignoreCase: true, out DeviceMode mode) && Enum.IsDefined(mode)
            ? mode : throw new Refused("invalid", "Mode must be single or multi.");

    /// <summary>The till's rate is what the player was told; a difference from <paramref name="expected"/> is flagged.</summary>
    private static decimal Rate(Step s, decimal expected)
    {
        var rate = s.Command.RatePerHour ?? expected;
        if (rate <= 0 || rate > ProductEndpoints.MaxPrice) throw new Refused("unpriced", SessionService.UnpricedMessage);
        if (rate != expected) s.Flags.Add("rateChanged");
        return rate;
    }

    private static DateTimeOffset NotBefore(DateTimeOffset at, DateTimeOffset floor) => at < floor ? floor : at;

    private static void CloseSegment(Session session, DateTimeOffset at)
    {
        if (SessionService.OpenSegment(session) is { } open) open.EndedAtUtc = NotBefore(at, open.StartedAtUtc);
    }

    // --- sessions ---

    private async Task StartAsync(Step s)
    {
        var c = s.Command;
        var id = Required(c.SessionId, "sessionId");
        var device = await DeviceAsync(Required(c.DeviceId, "deviceId"));
        var mode = Mode(c.Mode);
        if (c.Controllers is not (>= 1 and <= SessionService.MaxControllers)) throw new Refused("invalid", "Controllers out of range.");

        if (await db.Sessions.SingleOrDefaultAsync(x => x.Id == id) is { } existing)
        {
            if (existing.DeviceId == device.Id && existing.Status != SessionStatus.Closed) return;
            throw new Refused("conflict", "This session id is already used.");
        }
        if (await db.Sessions.AnyAsync(x => x.DeviceId == device.Id && x.Status != SessionStatus.Closed))
            throw new Refused("deviceBusy", "Device already has an active session.");

        var rate = Rate(s, SessionService.RateFor(device, mode));
        if (!device.IsActive) s.Flags.Add("disabledDevice");

        var session = new Session
        {
            Id = id, ShopId = device.ShopId, BranchId = branchId, DeviceId = device.Id, Status = SessionStatus.Running,
            Mode = mode, Controllers = c.Controllers.Value, StartedByUserId = s.By.Id, StartedAtUtc = s.At,
        };
        SessionService.AddSegment(db, session, device.Id, rate, s.At);
        db.Sessions.Add(session);
        Devices.Add(device.Id);
    }

    private async Task PauseAsync(Step s)
    {
        var session = await SessionAsync(s);
        if (session.Status == SessionStatus.Paused) return;
        CloseSegment(session, s.At);
        session.Status = SessionStatus.Paused;
    }

    private async Task ResumeAsync(Step s)
    {
        var session = await SessionAsync(s);
        if (session.Status == SessionStatus.Running) return;
        var last = session.Segments.OrderBy(x => x.StartedAtUtc).Last();
        var expected = last.DeviceId == session.DeviceId && last.Mode == session.Mode
            ? last.RatePerHour
            : SessionService.RateFor(await DeviceAsync(session.DeviceId), session.Mode);
        SessionService.AddSegment(db, session, session.DeviceId, Rate(s, expected), NotBefore(s.At, last.EndedAtUtc ?? last.StartedAtUtc));
        session.Status = SessionStatus.Running;
    }

    private async Task ModeAsync(Step s)
    {
        var session = await SessionAsync(s);
        var mode = Mode(s.Command.Mode);
        if (session.Mode == mode) return;
        var rate = Rate(s, SessionService.RateFor(await DeviceAsync(session.DeviceId), mode));
        session.Mode = mode;
        SessionItemsService.Touch(db, session);
        if (session.Status != SessionStatus.Running) return;
        var at = NotBefore(s.At, SessionService.OpenSegment(session)!.StartedAtUtc);
        CloseSegment(session, at);
        SessionService.AddSegment(db, session, session.DeviceId, rate, at);
    }

    private async Task MoveAsync(Step s)
    {
        var session = await SessionAsync(s);
        var target = await DeviceAsync(Required(s.Command.DeviceId, "deviceId"));
        if (target.Id == session.DeviceId) return;
        if (await db.Sessions.AnyAsync(x => x.DeviceId == target.Id && x.Status != SessionStatus.Closed))
            throw new Refused("deviceBusy", "Target device already has an active session.");
        var rate = Rate(s, SessionService.RateFor(target, session.Mode));
        if (!target.IsActive) s.Flags.Add("disabledDevice");

        session.DeviceId = target.Id;
        Devices.Add(target.Id);
        if (session.Status != SessionStatus.Running) return;
        var at = NotBefore(s.At, SessionService.OpenSegment(session)!.StartedAtUtc);
        CloseSegment(session, at);
        SessionService.AddSegment(db, session, target.Id, rate, at);
    }

    // --- items and orders ---

    private async Task ItemAsync(Step s)
    {
        var c = s.Command;
        var session = await SessionAsync(s);
        var quantity = c.Quantity ?? 0;
        if (quantity == 0 || Math.Abs(quantity) > ProductEndpoints.MaxQuantityPerCall) throw new Refused("invalid", "Quantity out of range.");
        var id = Required(c.ProductId, "productId");
        var product = await db.Products.SingleOrDefaultAsync(p => p.Id == id) ?? throw new Refused("notFound", "Unknown product.");

        if (quantity < 0)
        {
            await SessionItemsService.RemoveAsync(db, session, product.Id, -quantity, s.By.Id, s.At);
            return;
        }
        await SessionItemsService.AddAsync(db, session, product.Id, product.Name, Price(s, product, c.UnitPrice), quantity, fromOrder: false);
    }

    /// <summary>The price the till charged, flagged when the catalogue has since changed.</summary>
    private static decimal Price(Step s, Product product, decimal? charged)
    {
        var price = charged ?? product.Price;
        if (price < 0 || price > ProductEndpoints.MaxPrice) throw new Refused("invalid", "Price out of range.");
        if (price != product.Price) s.Flags.Add("priceChanged");
        if (!product.IsActive) s.Flags.Add("disabledProduct");
        return price;
    }

    private async Task<Order> OrderAsync(Step s)
    {
        var id = Required(s.Command.OrderId, "orderId");
        var order = await db.Orders.Include(o => o.Lines).SingleOrDefaultAsync(o => o.Id == id && o.BranchId == branchId)
            ?? throw new Refused("notFound", "Unknown order.");
        Orders.Add(order.Id);
        Devices.Add(order.DeviceId);
        return order;
    }

    private async Task AcceptAsync(Step s)
    {
        var order = await OrderAsync(s);
        if (order.Status == OrderStatus.Accepted) return;
        // Cancelled from the phone while the till could not hear it: the till served it, so it goes on the bill.
        if (order.Status == OrderStatus.Cancelled && !s.Command.Live) s.Flags.Add("cancelledByPlayer");
        else if (order.Status != OrderStatus.Pending) throw new Refused(OrderErrorCodes.NotPending, "The order was already decided.");

        var session = await db.Sessions.SingleOrDefaultAsync(x => x.Id == order.SessionId);
        if (session is null || session.Status == SessionStatus.Closed)
            throw new Refused(OrderErrorCodes.NoSession, "The order's session is no longer open.");
        foreach (var line in order.Lines)
            await SessionItemsService.AddAsync(db, session, line.ProductId, line.Name, line.UnitPrice, line.Quantity, fromOrder: true);
        order.Status = OrderStatus.Accepted;
        Decide(order, s);
        Devices.Add(session.DeviceId);
    }

    private async Task RejectAsync(Step s)
    {
        var reason = s.Command.Reason ?? "";
        var note = string.IsNullOrWhiteSpace(s.Command.Note) ? null : s.Command.Note.Trim();
        if (!OrderEndpoints.RejectReasons.Contains(reason)) throw new Refused("invalid", "Unknown reason.");
        if (reason == "other" && note is null) throw new Refused("invalid", "A note is required.");
        if (note is { Length: > OrderEndpoints.MaxRejectNoteLength }) throw new Refused("invalid", "The note is too long.");

        var order = await OrderAsync(s);
        if (order.Status is OrderStatus.Rejected or OrderStatus.Cancelled) return;
        if (order.Status != OrderStatus.Pending) throw new Refused(OrderErrorCodes.NotPending, "The order was already decided.");
        order.Status = OrderStatus.Rejected;
        order.RejectReason = reason;
        order.RejectNote = note;
        Decide(order, s);
        var device = await db.Sessions.Where(x => x.Id == order.SessionId).Select(x => (Guid?)x.DeviceId).SingleOrDefaultAsync();
        if (device is { } d) Devices.Add(d);
    }

    private static void Decide(Order order, Step s)
    {
        order.DecidedAtUtc = NotBefore(s.At, order.CreatedAtUtc);
        order.DecidedByUserId = s.By.Id;
    }

    // --- money ---

    /// <summary>The till never offers a cashier a discount; one that a cashier both did and sends is refused,
    /// and any other that passed through a cashier's sign-in is flagged.</summary>
    private decimal Discount(Step s)
    {
        var discount = s.Command.Discount ?? 0;
        if (discount < 0) throw new Refused("invalid", "Discount must be zero or more.");
        if (discount == 0) return 0;
        var actorIsCashier = s.By.Role == Role.Cashier;
        if (actorIsCashier && senderIsCashier) throw new Refused("forbidden", "A cashier cannot discount.");
        if (actorIsCashier || senderIsCashier) s.Flags.Add("cashierDiscount");
        return discount;
    }

    private static PaymentOutcome Payments(Step s, decimal total) =>
        PaymentRules.Evaluate(s.Command.Payments, total, out _) ?? throw new Refused("invalid", "The payments do not cover the bill.");

    private static decimal Total(Step s, decimal computed)
    {
        var total = s.Command.Total ?? computed;
        if (total < 0 || total > MaxMoney) throw new Refused("invalid", "Total out of range.");
        if (Math.Abs(total - computed) >= 0.01m) s.Flags.Add("totalMismatch");
        return total;
    }

    private async Task CheckoutAsync(Step s)
    {
        var session = await SessionAsync(s);
        var pending = await db.Orders.Where(o => o.SessionId == session.Id && o.Status == OrderStatus.Pending).ToListAsync();
        if (pending.Count > 0 && s.Command.Live)
            throw new Refused(CheckoutEndpoint.PendingOrdersCode, "Decide the waiting orders before checking out.");

        var shift = await OpenShiftAsync();
        var discount = Discount(s);
        var open = SessionService.OpenSegment(session);
        var at = NotBefore(s.At, open?.StartedAtUtc ?? session.StartedAtUtc);
        CloseSegment(session, at);
        var items = await db.SessionItems.Where(i => i.SessionId == session.Id).ToListAsync();
        var total = Total(s, SessionService.ComputeBill(session, items, discount, at).Total);
        var paid = Payments(s, total);

        PaymentRules.AddPayments(db, paid, shift.Id, at, sessionId: session.Id);
        if (paid.NetCash > 0) ShiftService.AddEntry(db, shift, DrawerEntryKind.CashPayment, paid.NetCash, s.By.Id, sessionId: session.Id, at: at);

        session.Status = SessionStatus.Closed;
        session.ClosedAtUtc = at;
        session.ClosedByUserId = s.By.Id;
        session.ShiftId = shift.Id;
        session.Discount = discount;
        session.TotalAtClose = total;

        // Orders the till never saw: nobody served them.
        foreach (var order in pending)
        {
            order.Status = OrderStatus.Rejected;
            order.RejectReason = "other";
            Decide(order, s);
            Orders.Add(order.Id);
        }
        if (pending.Count > 0) s.Flags.Add("autoRejectedOrders");
        ShiftChanged = true;
    }

    private async Task SaleAsync(Step s)
    {
        var c = s.Command;
        var id = Required(c.SaleId, "saleId");
        if (await db.Sales.SingleOrDefaultAsync(x => x.Id == id) is { } existing)
        {
            if (existing.BranchId == branchId) return;
            throw new Refused("conflict", "This sale id is already used.");
        }
        if (c.Lines is not { Length: > 0 and <= SaleEndpoints.MaxLines }
            || c.Lines.Any(l => l.Quantity is < 1 or > ProductEndpoints.MaxQuantityPerCall))
            throw new Refused("invalid", "Lines out of range.");

        var shift = await OpenShiftAsync();
        var ids = c.Lines.Select(l => l.ProductId).ToList();
        var products = await db.Products.Where(p => ids.Contains(p.Id)).ToDictionaryAsync(p => p.Id);
        var lines = c.Lines.Select(l =>
        {
            var product = products.GetValueOrDefault(l.ProductId) ?? throw new Refused("notFound", "Unknown product.");
            return new SaleLine { ProductId = product.Id, Name = product.Name, UnitPrice = Price(s, product, l.UnitPrice), Quantity = l.Quantity };
        }).ToList();

        var discount = Discount(s);
        var subtotal = lines.Sum(l => l.UnitPrice * l.Quantity);
        if (discount > subtotal) throw new Refused("invalid", "Discount is larger than the bill.");
        var total = Total(s, subtotal - discount);
        var paid = Payments(s, total);

        db.Sales.Add(new Sale
        {
            Id = id, BranchId = branchId, ShiftId = shift.Id, CreatedByUserId = s.By.Id, CreatedAtUtc = s.At,
            Discount = discount, Total = total, Paid = paid.Paid, Change = paid.Change, Lines = lines,
        });
        PaymentRules.AddPayments(db, paid, shift.Id, s.At, saleId: id);
        if (paid.NetCash > 0) ShiftService.AddEntry(db, shift, DrawerEntryKind.CashPayment, paid.NetCash, s.By.Id, saleId: id, at: s.At);
        ShiftChanged = true;
    }

    // --- shift ---

    private static decimal Money(decimal? value) =>
        value is { } v && v >= 0 && v <= MaxMoney ? v : throw new Refused("invalid", "Amount out of range.");

    private async Task OpenShiftCommandAsync(Step s)
    {
        var id = Required(s.Command.ShiftId, "shiftId");
        var cash = Money(s.Command.Amount);
        if (await ShiftService.OpenShiftAsync(db, branchId) is not null) throw new Refused("shiftOpen", "A shift is already open.");
        db.Shifts.Add(new Shift { Id = id, BranchId = branchId, OpenedByUserId = s.By.Id, OpenedAtUtc = s.At, OpeningCash = cash });
        ShiftChanged = true;
    }

    private async Task ExpenseAsync(Step s)
    {
        var amount = Money(s.Command.Amount);
        var note = s.Command.Note?.Trim() ?? "";
        if (amount == 0 || note.Length is 0 or > 200) throw new Refused("invalid", "An expense needs an amount and a note.");
        ShiftService.AddEntry(db, await OpenShiftAsync(), DrawerEntryKind.Expense, amount, s.By.Id, note, at: s.At);
        ShiftChanged = true;
    }

    private async Task CloseShiftAsync(Step s)
    {
        var counted = Money(s.Command.Amount);
        var shift = await OpenShiftAsync();
        // Never close a shift other than the one the till was looking at.
        if (s.Command.ShiftId is { } id && id != shift.Id) throw new Refused("noShift", "That shift is no longer open.");
        if (s.By.Role == Role.Cashier && senderIsCashier && shift.OpenedByUserId != s.By.Id)
            throw new Refused("forbidden", "A cashier closes only their own shift.");
        if (await db.Sessions.AnyAsync(x => x.BranchId == branchId && x.Status != SessionStatus.Closed))
            throw new Refused("activeSessions", "Check out all sessions before closing the shift.");

        shift.ExpectedCashAtClose = await ShiftService.ExpectedCashAsync(db, shift);
        shift.CountedCash = counted;
        shift.ClosedAtUtc = NotBefore(s.At, shift.OpenedAtUtc);
        shift.ClosedByUserId = s.By.Id;
        ShiftChanged = true;
    }
}
