using GameLounge.Api.Features.Floor;
using GameLounge.Api.Realtime;
using System.Security.Claims;
using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Http;
using GameLounge.Domain.Billing;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Sessions;

public sealed record StartSessionRequest(Guid SessionId, string Mode, int Controllers);
public sealed record ChangeModeRequest(string Mode);
public sealed record MoveSessionRequest(Guid DeviceId);

public static class SessionEndpoints
{
    public static void MapSessionEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapPost("/api/v1/devices/{deviceId:guid}/sessions", Start).Returns<SessionDto>(201).Produces<SessionDto>(200).RequireAuthorization(Policies.AnyStaff);
        var g = app.MapGroup("/api/v1/sessions/{id:guid}").RequireAuthorization(Policies.AnyStaff);
        g.MapGet("/bill", Bill).Returns<BillDto>();
        g.MapPost("/pause", Pause).Returns<SessionDto>();
        g.MapPost("/resume", Resume).Returns<SessionDto>();
        g.MapPost("/mode", ChangeMode).Returns<SessionDto>();
        g.MapPost("/move", Move).Returns<SessionDto>();
    }

    private static Task<Session?> LoadAsync(AppDbContext db, Guid id) =>
        db.Sessions.Include(s => s.Segments).SingleOrDefaultAsync(s => s.Id == id);

    private static Task<Session?> LoadActiveOnDeviceAsync(AppDbContext db, Guid deviceId) =>
        db.Sessions.Include(s => s.Segments).SingleOrDefaultAsync(s => s.DeviceId == deviceId && s.Status != SessionStatus.Closed);

    private static bool TryMode(string? value, out DeviceMode mode) =>
        Enum.TryParse(value, ignoreCase: true, out mode) && Enum.IsDefined(mode);

    private static async Task<IResult> Start(Guid deviceId, StartSessionRequest req, AppDbContext db, ClaimsPrincipal user, IFloorNotifier notifier)
    {
        var device = await db.Devices.SingleOrDefaultAsync(d => d.Id == deviceId);
        if (device is null) return ApiResults.NotFound();
        if (req.SessionId == Guid.Empty) return ApiResults.Invalid("sessionId", "Required.");
        if (!TryMode(req.Mode, out var mode)) return ApiResults.Invalid("mode", "Must be single or multi.");
        if (req.Controllers is < 1 or > SessionService.MaxControllers)
            return ApiResults.Invalid("controllers", $"Between 1 and {SessionService.MaxControllers}.");

        var existing = await LoadAsync(db, req.SessionId);
        if (existing is not null)
            return existing.DeviceId == deviceId && existing.Status != SessionStatus.Closed
                ? Results.Ok(SessionService.ToDto(existing))
                : ApiResults.Conflict("This session id is already used.");

        if (!device.IsActive) return ApiResults.Invalid("deviceId", "Device is disabled.");
        var active = await LoadActiveOnDeviceAsync(db, deviceId);
        if (active is not null)
            // The active session may be this very request's, started by a parallel retry a moment ago.
            return active.Id == req.SessionId
                ? Results.Ok(SessionService.ToDto(active))
                : ApiResults.Conflict("Device already has an active session.");

        if (SessionService.RateFor(device, mode) <= 0) return ApiResults.Invalid("mode", SessionService.UnpricedMessage);

        var now = db.Clock.GetUtcNow();
        var session = new Session
        {
            Id = req.SessionId,
            ShopId = device.ShopId,
            BranchId = device.BranchId,
            DeviceId = deviceId,
            Status = SessionStatus.Running,
            Mode = mode,
            Controllers = req.Controllers,
            StartedByUserId = Guid.Parse(user.FindFirstValue("sub")!),
            StartedAtUtc = now,
        };
        SessionService.AddSegment(db, session, deviceId, SessionService.RateFor(device, mode), now);
        db.Sessions.Add(session);

        if (await SaveOrConflictAsync(db) is { } conflict)
        {
            // A parallel retry with the same id may have won the race: answer it like a sequential retry.
            db.ChangeTracker.Clear();
            var winner = await LoadAsync(db, req.SessionId);
            return winner is not null && winner.DeviceId == deviceId && winner.Status != SessionStatus.Closed
                ? Results.Ok(SessionService.ToDto(winner))
                : conflict;
        }
        await FloorService.PublishDevicesAsync(db, notifier, deviceId);
        return Results.Created($"/api/v1/sessions/{session.Id}", SessionService.ToDto(session));
    }

    private static async Task<IResult> Bill(Guid id, AppDbContext db)
    {
        var s = await LoadAsync(db, id);
        if (s is null) return ApiResults.NotFound();
        var items = await db.SessionItems.Where(i => i.SessionId == id).ToListAsync();
        return Results.Ok(SessionService.ComputeBill(s, items, s.Discount, db.Clock.GetUtcNow()));
    }

    private static async Task<IResult> Pause(Guid id, AppDbContext db, IFloorNotifier notifier)
    {
        var s = await LoadAsync(db, id);
        if (s is null) return ApiResults.NotFound();
        if (s.Status != SessionStatus.Running) return ApiResults.Conflict("Only a running session can be paused.");

        SessionService.CloseOpenSegment(s, db.Clock.GetUtcNow());
        s.Status = SessionStatus.Paused;
        await db.SaveChangesAsync();
        await FloorService.PublishDevicesAsync(db, notifier, s.DeviceId);
        return Results.Ok(SessionService.ToDto(s));
    }

    private static async Task<IResult> Resume(Guid id, AppDbContext db, IFloorNotifier notifier)
    {
        var s = await LoadAsync(db, id);
        if (s is null) return ApiResults.NotFound();
        if (s.Status != SessionStatus.Paused) return ApiResults.Conflict("Only a paused session can be resumed.");

        // A pause does not change the agreed price: reuse the last rate unless device or mode changed meanwhile.
        var last = s.Segments.OrderBy(x => x.StartedAtUtc).Last();
        decimal rate;
        if (last.DeviceId == s.DeviceId && last.Mode == s.Mode)
        {
            rate = last.RatePerHour;
        }
        else
        {
            var device = await db.Devices.SingleAsync(d => d.Id == s.DeviceId);
            rate = SessionService.RateFor(device, s.Mode);
        }

        SessionService.AddSegment(db, s, s.DeviceId, rate, db.Clock.GetUtcNow());
        s.Status = SessionStatus.Running;
        await db.SaveChangesAsync();
        await FloorService.PublishDevicesAsync(db, notifier, s.DeviceId);
        return Results.Ok(SessionService.ToDto(s));
    }

    private static async Task<IResult> ChangeMode(Guid id, ChangeModeRequest req, AppDbContext db, IFloorNotifier notifier)
    {
        var s = await LoadAsync(db, id);
        if (s is null) return ApiResults.NotFound();
        if (!TryMode(req.Mode, out var mode)) return ApiResults.Invalid("mode", "Must be single or multi.");
        if (s.Status == SessionStatus.Closed) return ApiResults.Conflict("Session is closed.");
        if (s.Mode == mode) return Results.Ok(SessionService.ToDto(s));
        var device = await db.Devices.SingleAsync(d => d.Id == s.DeviceId);
        if (SessionService.RateFor(device, mode) <= 0) return ApiResults.Invalid("mode", SessionService.UnpricedMessage);

        s.Mode = mode;
        if (s.Status == SessionStatus.Running)
        {
            var now = db.Clock.GetUtcNow();
            SessionService.CloseOpenSegment(s, now);
            SessionService.AddSegment(db, s, s.DeviceId, SessionService.RateFor(device, mode), now);
        }
        await db.SaveChangesAsync();
        await FloorService.PublishDevicesAsync(db, notifier, s.DeviceId);
        return Results.Ok(SessionService.ToDto(s));
    }

    private static async Task<IResult> Move(Guid id, MoveSessionRequest req, AppDbContext db, IFloorNotifier notifier)
    {
        var s = await LoadAsync(db, id);
        if (s is null) return ApiResults.NotFound();
        if (s.Status == SessionStatus.Closed) return ApiResults.Conflict("Session is closed.");
        if (req.DeviceId == s.DeviceId) return Results.Ok(SessionService.ToDto(s));

        var target = await db.Devices.SingleOrDefaultAsync(d => d.Id == req.DeviceId);
        if (target is null) return ApiResults.Invalid("deviceId", "Unknown device.");
        if (target.BranchId != s.BranchId) return ApiResults.Invalid("deviceId", "Device is in another branch.");
        if (!target.IsActive) return ApiResults.Invalid("deviceId", "Device is disabled.");
        if (SessionService.RateFor(target, s.Mode) <= 0) return ApiResults.Invalid("deviceId", SessionService.UnpricedMessage);
        if (await db.Sessions.AnyAsync(x => x.DeviceId == target.Id && x.Status != SessionStatus.Closed))
            return ApiResults.Conflict("Target device already has an active session.");

        var fromDevice = s.DeviceId;
        s.DeviceId = target.Id;
        if (s.Status == SessionStatus.Running)
        {
            var now = db.Clock.GetUtcNow();
            SessionService.CloseOpenSegment(s, now);
            SessionService.AddSegment(db, s, target.Id, SessionService.RateFor(target, s.Mode), now);
        }

        if (await SaveOrConflictAsync(db) is { } conflict) return conflict;
        await FloorService.PublishDevicesAsync(db, notifier, fromDevice, target.Id);
        return Results.Ok(SessionService.ToDto(s));
    }

    /// <summary>Maps a unique violation (two active sessions on one device, or a reused id) to 409.</summary>
    private static async Task<IResult?> SaveOrConflictAsync(AppDbContext db)
    {
        try
        {
            await db.SaveChangesAsync();
            return null;
        }
        catch (DbUpdateException e) when (e.InnerException is Npgsql.PostgresException { SqlState: "23505" })
        {
            return ApiResults.Conflict("Device already has an active session.");
        }
    }
}
