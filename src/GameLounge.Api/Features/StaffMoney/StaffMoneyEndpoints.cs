using System.Globalization;
using System.Security.Claims;
using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Features.Floor;
using GameLounge.Api.Features.Shifts;
using GameLounge.Api.Realtime;
using GameLounge.Api.Http;
using GameLounge.Api.Tenancy;
using GameLounge.Domain.Drawer;
using GameLounge.Domain.Payroll;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.StaffMoney;

public sealed record AttendanceRequest(string? Date, string? Status, string? CheckIn, string? CheckOut);
public sealed record AttendanceDto(Guid Id, Guid UserId, DateOnly Date, string Status, TimeOnly? CheckIn, TimeOnly? CheckOut);
public sealed record AdvanceRequest(decimal Amount, string? Note, bool PayFromDrawer, Guid? BranchId);
public sealed record AdvanceDto(Guid Id, Guid UserId, decimal Amount, string? Note, DateOnly Date, Guid? ShiftId);
public sealed record PayrollDto(string Month, decimal MonthlySalary, int AbsentDays, decimal DailyRate, decimal AbsenceDeduction,
    decimal AdvancesTotal, decimal Remaining, IReadOnlyList<AttendanceDto> Attendance, IReadOnlyList<AdvanceDto> Advances);

public static class StaffMoneyEndpoints
{
    public const decimal MaxAdvance = 1_000_000m;

    public static void MapStaffMoneyEndpoints(this IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/v1/staff/{id:guid}").RequireAuthorization(Policies.ManagerUp);
        g.MapPost("/attendance", RecordAttendance).Returns<AttendanceDto>();
        g.MapPost("/advances", GiveAdvance).Returns<AdvanceDto>(201);
        g.MapGet("/payroll", Payroll).Returns<PayrollDto>();
    }

    private static Guid UserId(ClaimsPrincipal user) => Guid.Parse(user.FindFirstValue("sub")!);

    private static AttendanceDto ToDto(AttendanceRecord a) => new(a.Id, a.UserId, a.Date, a.Status.ToString(), a.CheckIn, a.CheckOut);
    private static AdvanceDto ToDto(Advance a) => new(a.Id, a.UserId, a.Amount, a.Note, a.Date, a.ShiftId);

    private static bool TryTime(string? s, out TimeOnly? t)
    {
        t = null;
        if (string.IsNullOrWhiteSpace(s)) return true;
        if (!TimeOnly.TryParseExact(s, ["HH:mm", "HH:mm:ss"], CultureInfo.InvariantCulture, DateTimeStyles.None, out var v)) return false;
        t = v;
        return true;
    }

    private static async Task<IResult> RecordAttendance(Guid id, AttendanceRequest req, AppDbContext db, ClaimsPrincipal user)
    {
        if (!await db.Users.AnyAsync(u => u.Id == id)) return ApiResults.NotFound();
        if (!DateOnly.TryParseExact(req.Date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var date))
            return ApiResults.Invalid("date", "Use YYYY-MM-DD.");
        if (!Enum.GetNames<AttendanceStatus>().Contains(req.Status) || !Enum.TryParse<AttendanceStatus>(req.Status, out var status))
            return ApiResults.Invalid("status", "Must be Present or Absent.");
        if (!TryTime(req.CheckIn, out var checkIn)) return ApiResults.Invalid("checkIn", "Use HH:mm.");
        if (!TryTime(req.CheckOut, out var checkOut)) return ApiResults.Invalid("checkOut", "Use HH:mm.");

        var record = await db.Attendance.SingleOrDefaultAsync(a => a.UserId == id && a.Date == date);
        if (record is null)
        {
            record = new AttendanceRecord { UserId = id, Date = date };
            db.Attendance.Add(record);
        }
        record.Status = status;
        record.CheckIn = status == AttendanceStatus.Present ? checkIn : null;
        record.CheckOut = status == AttendanceStatus.Present ? checkOut : null;
        record.RecordedByUserId = UserId(user);

        try { await db.SaveChangesAsync(); }
        catch (DbUpdateException e) when (e.InnerException is Npgsql.PostgresException { SqlState: "23505" })
        {
            return ApiResults.Conflict("Attendance for this day was recorded concurrently; retry.");
        }
        return Results.Ok(ToDto(record));
    }

    private static async Task<IResult> GiveAdvance(Guid id, AdvanceRequest req, AppDbContext db, ClaimsPrincipal user, IFloorNotifier notifier)
    {
        if (!await db.Users.AnyAsync(u => u.Id == id)) return ApiResults.NotFound();
        if (req.Amount <= 0 || req.Amount > MaxAdvance) return ApiResults.Invalid("amount", "Must be more than zero.");
        if (req.Note is { Length: > 200 }) return ApiResults.Invalid("note", "At most 200 characters.");

        var now = db.Clock.GetUtcNow();
        var advance = new Advance
        {
            UserId = id, Amount = req.Amount, Note = req.Note?.Trim(), CreatedAtUtc = now, CreatedByUserId = UserId(user),
            Date = ShopTime.LocalDate(now, await ShopTime.ZoneAsync(db)),
        };

        if (req.PayFromDrawer)
        {
            if (req.BranchId is not { } branchId) return ApiResults.Invalid("branchId", "Required when paying from the drawer.");
            if (!await db.Branches.AnyAsync(b => b.Id == branchId)) return ApiResults.NotFound();
            var shift = await ShiftService.OpenShiftAsync(db, branchId);
            if (shift is null) return ApiResults.Conflict("No open shift in this branch.");
            advance.ShiftId = shift.Id;
            ShiftService.AddEntry(db, shift, DrawerEntryKind.StaffAdvance, req.Amount, advance.CreatedByUserId,
                note: advance.Note);
        }

        db.Advances.Add(advance);
        await db.SaveChangesAsync();
        if (req.PayFromDrawer) await FloorService.PublishShiftAsync(db, notifier, req.BranchId!.Value);
        return Results.Created($"/api/v1/staff/{id}/advances/{advance.Id}", ToDto(advance));
    }

    private static async Task<IResult> Payroll(Guid id, string? month, AppDbContext db)
    {
        var staff = await db.Users.SingleOrDefaultAsync(u => u.Id == id);
        if (staff is null) return ApiResults.NotFound();
        if (!DateOnly.TryParseExact(month + "-01", "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var first))
            return ApiResults.Invalid("month", "Use YYYY-MM.");
        var next = first.AddMonths(1);

        var attendance = await db.Attendance.Where(a => a.UserId == id && a.Date >= first && a.Date < next)
            .OrderBy(a => a.Date).ToListAsync();
        var advances = await db.Advances.Where(a => a.UserId == id && a.Date >= first && a.Date < next)
            .OrderBy(a => a.CreatedAtUtc).ToListAsync();

        var absent = attendance.Count(a => a.Status == AttendanceStatus.Absent);
        var s = PayrollCalculator.Summarize(staff.MonthlySalary, absent, advances.Sum(a => a.Amount));
        return Results.Ok(new PayrollDto(first.ToString("yyyy-MM", CultureInfo.InvariantCulture), staff.MonthlySalary, absent,
            s.DailyRate, s.AbsenceDeduction, s.AdvancesTotal, s.Remaining,
            attendance.Select(ToDto).ToList(), advances.Select(ToDto).ToList()));
    }
}
