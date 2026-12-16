using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Domain.Drawer;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Shifts;

public sealed record ShiftDto(Guid Id, Guid BranchId, Guid OpenedByUserId, DateTimeOffset OpenedAtUtc, decimal OpeningCash, decimal ExpectedCash, DateTimeOffset? ClosedAtUtc);
public sealed record ShiftSummaryDto(Guid ShiftId, decimal OpeningCash, decimal ExpectedCash, decimal? CountedCash, decimal? Difference, Dictionary<string, decimal> PaymentsByMethod);

public static class ShiftService
{
    public static Task<Shift?> OpenShiftAsync(AppDbContext db, Guid branchId) =>
        db.Shifts.SingleOrDefaultAsync(s => s.BranchId == branchId && s.ClosedAtUtc == null);

    public static async Task<decimal> ExpectedCashAsync(AppDbContext db, Shift shift)
    {
        var entries = await db.DrawerEntries.Where(e => e.ShiftId == shift.Id)
            .Select(e => new DrawerEntry(e.Kind, e.Amount)).ToListAsync();
        return DrawerCalculator.ExpectedCash(shift.OpeningCash, entries);
    }

    public static void AddEntry(AppDbContext db, Shift shift, DrawerEntryKind kind, decimal amount, Guid userId,
        string? note = null, Guid? sessionId = null, Guid? saleId = null, DateTimeOffset? at = null) =>
        db.DrawerEntries.Add(new DrawerEntryRow
        {
            ShiftId = shift.Id, Kind = kind, Amount = amount, Note = note, CreatedByUserId = userId,
            CreatedAtUtc = at ?? db.Clock.GetUtcNow(), SessionId = sessionId, SaleId = saleId,
        });

    public static async Task<ShiftDto> ToDtoAsync(AppDbContext db, Shift s) =>
        new(s.Id, s.BranchId, s.OpenedByUserId, s.OpenedAtUtc, s.OpeningCash,
            s.ExpectedCashAtClose ?? await ExpectedCashAsync(db, s), s.ClosedAtUtc);

    /// <summary>Payment totals per method for the shift. Empty until checkout records payments.</summary>
    public static async Task<Dictionary<string, decimal>> PaymentsByMethodAsync(AppDbContext db, Shift shift) =>
        (await db.Payments.Where(p => p.ShiftId == shift.Id)
            .GroupBy(p => p.Method)
            .Select(g => new { g.Key, Total = g.Sum(p => p.Amount) })
            .ToListAsync())
        .ToDictionary(x => x.Key.ToString(), x => x.Total);

    public static async Task<ShiftSummaryDto> SummaryAsync(AppDbContext db, Shift s)
    {
        var expected = s.ExpectedCashAtClose ?? await ExpectedCashAsync(db, s);
        // While the shift is open nothing has been counted yet: no count and no difference, not a fake shortfall.
        return new ShiftSummaryDto(s.Id, s.OpeningCash, expected, s.CountedCash, s.CountedCash - expected, await PaymentsByMethodAsync(db, s));
    }
}
