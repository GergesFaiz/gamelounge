using System.Globalization;
using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Features.Shifts;
using GameLounge.Api.Http;
using GameLounge.Api.Tenancy;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Reports;

public sealed record RevenueRow(string Key, decimal Total, int Sessions, int Sales);
public sealed record RevenueReport(IReadOnlyList<RevenueRow> Rows, decimal GrandTotal);
/// <summary>A till command worth a look. <c>Detail</c> is the refusal code for a rejected one.</summary>
public sealed record FlagRow(DateTimeOffset AtUtc, string Type, string UserName, string Outcome, string[] Flags, string? Detail);

public static class ReportEndpoints
{
    public const int MaxRangeDays = 366;
    /// <summary>The deviceKind row for counter sales (no device).</summary>
    public const string CounterKey = "Counter";
    private static readonly string[] GroupBys = ["day", "deviceKind", "paymentMethod"];

    public static void MapReportEndpoints(this IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/v1/reports").RequireAuthorization(Policies.ManagerUp);
        g.MapGet("/revenue", Revenue).Returns<RevenueReport>();
        g.MapGet("/shifts", Shifts).Returns<ShiftSummaryDto[]>();
        g.MapGet("/voids", Voids).Returns<VoidsReport>();
        g.MapGet("/flags", Flags).Returns<FlagRow[]>();
    }

    /// <summary>Parses an inclusive local-date range; returns null and an error result when invalid.</summary>
    private static (DateOnly From, DateOnly To)? ParseRange(string? from, string? to, out IResult? error)
    {
        error = null;
        if (!DateOnly.TryParseExact(from, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var f))
            error = ApiResults.Invalid("from", "Use YYYY-MM-DD.");
        else if (!DateOnly.TryParseExact(to, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var t))
            error = ApiResults.Invalid("to", "Use YYYY-MM-DD.");
        else if (t < f) error = ApiResults.Invalid("to", "Must be on or after 'from'.");
        else if (t.DayNumber - f.DayNumber + 1 > MaxRangeDays) error = ApiResults.Invalid("to", $"Range is at most {MaxRangeDays} days.");
        else return (f, t);
        return null;
    }

    private static async Task<(TimeZoneInfo Zone, DateTimeOffset StartUtc, DateTimeOffset EndUtc)> BoundsAsync(AppDbContext db, DateOnly from, DateOnly to)
    {
        var zone = await ShopTime.ZoneAsync(db);
        return (zone, ShopTime.StartOfDayUtc(from, zone), ShopTime.StartOfDayUtc(to.AddDays(1), zone));
    }

    private static async Task<IResult> Revenue(string? from, string? to, string? groupBy, AppDbContext db)
    {
        if (ParseRange(from, to, out var error) is not { } range) return error!;
        groupBy ??= "day";
        if (!GroupBys.Contains(groupBy)) return ApiResults.Invalid("groupBy", "Must be day, deviceKind or paymentMethod.");

        var (zone, startUtc, endUtc) = await BoundsAsync(db, range.From, range.To);

        // Filter in SQL on the UTC bounds of the local range; bucket by local date in memory (DST-safe).
        var closed = db.Sessions.Where(s => s.Status == SessionStatus.Closed && s.ClosedAtUtc >= startUtc && s.ClosedAtUtc < endUtc);

        var sales = db.Sales.Where(s => s.CreatedAtUtc >= startUtc && s.CreatedAtUtc < endUtc);

        List<RevenueRow> rows;
        if (groupBy == "paymentMethod")
        {
            rows = (await db.Payments.Where(p => closed.Any(s => s.Id == p.SessionId) || sales.Any(s => s.Id == p.SaleId))
                    .GroupBy(p => p.Method)
                    .Select(g => new
                    {
                        g.Key,
                        Total = g.Sum(p => p.Amount),
                        Sessions = g.Where(p => p.SessionId != null).Select(p => p.SessionId).Distinct().Count(),
                        Sales = g.Where(p => p.SaleId != null).Select(p => p.SaleId).Distinct().Count(),
                    })
                    .ToListAsync())
                .Select(x => new RevenueRow(x.Key.ToString(), x.Total, x.Sessions, x.Sales)).ToList();
        }
        else
        {
            var sessionRows = await closed
                .Join(db.Devices, s => s.DeviceId, d => d.Id, (s, d) => new { s.ClosedAtUtc, Total = s.TotalAtClose ?? 0m, d.Kind })
                .ToListAsync();
            var saleRows = await sales.Select(s => new { s.CreatedAtUtc, s.Total }).ToListAsync();
            string KeyOf(DateTimeOffset at, string kind) => groupBy == "day"
                ? ShopTime.LocalDate(at, zone).ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)
                : kind;

            var parts = sessionRows.Select(s => (Key: KeyOf(s.ClosedAtUtc!.Value, s.Kind.ToString()), s.Total, IsSale: false))
                .Concat(saleRows.Select(s => (Key: KeyOf(s.CreatedAtUtc, CounterKey), s.Total, IsSale: true)));
            rows = parts.GroupBy(p => p.Key)
                .Select(g => new RevenueRow(g.Key, g.Sum(p => p.Total), g.Count(p => !p.IsSale), g.Count(p => p.IsSale)))
                .ToList();
        }

        rows = rows.OrderBy(r => r.Key, StringComparer.Ordinal).ToList();
        return Results.Ok(new RevenueReport(rows, rows.Sum(r => r.Total)));
    }

    private static async Task<IResult> Shifts(string? from, string? to, AppDbContext db)
    {
        if (ParseRange(from, to, out var error) is not { } range) return error!;
        var (_, startUtc, endUtc) = await BoundsAsync(db, range.From, range.To);

        var shifts = await db.Shifts.Where(s => s.OpenedAtUtc >= startUtc && s.OpenedAtUtc < endUtc)
            .OrderBy(s => s.OpenedAtUtc).ToListAsync();
        var list = new List<ShiftSummaryDto>(shifts.Count);
        foreach (var s in shifts) list.Add(await ShiftService.SummaryAsync(db, s));
        return Results.Ok(list);
    }

    private static async Task<IResult> Flags(string? from, string? to, AppDbContext db)
    {
        if (ParseRange(from, to, out var error) is not { } range) return error!;
        var (_, startUtc, endUtc) = await BoundsAsync(db, range.From, range.To);
        var logs = await db.TillCommands
            .Where(c => c.AtUtc >= startUtc && c.AtUtc < endUtc && (c.Flags != "" || c.Outcome == "rejected"))
            .OrderBy(c => c.AtUtc).ThenBy(c => c.ReceivedAtUtc).ToListAsync();
        var names = await db.Users.ToDictionaryAsync(u => u.Id, u => u.Name);
        return Results.Ok(logs.Select(c => new FlagRow(c.AtUtc, c.Type, names.GetValueOrDefault(c.ByUserId, ""), c.Outcome,
            c.Flags.Split(',', StringSplitOptions.RemoveEmptyEntries), c.Code)));
    }

    private static async Task<IResult> Voids(string? from, string? to, AppDbContext db)
    {
        if (ParseRange(from, to, out var error) is not { } range) return error!;
        var (_, startUtc, endUtc) = await BoundsAsync(db, range.From, range.To);
        return Results.Ok(await VoidsReportBuilder.BuildAsync(db, startUtc, endUtc));
    }
}
