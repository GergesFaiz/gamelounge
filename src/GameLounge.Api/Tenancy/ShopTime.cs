using GameLounge.Api.Data;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Tenancy;

/// <summary>Converts between UTC instants and the current shop's local calendar.</summary>
public static class ShopTime
{
    public static async Task<TimeZoneInfo> ZoneAsync(AppDbContext db)
    {
        var id = await db.Shops.Where(s => s.Id == db.CurrentShopId).Select(s => s.TimeZoneId).SingleAsync();
        return TimeZoneInfo.FindSystemTimeZoneById(id);
    }

    public static DateOnly LocalDate(DateTimeOffset utc, TimeZoneInfo zone) =>
        DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(utc, zone).DateTime);

    /// <summary>The UTC instant at which the given local date begins in the zone.</summary>
    public static DateTimeOffset StartOfDayUtc(DateOnly date, TimeZoneInfo zone)
    {
        var local = date.ToDateTime(TimeOnly.MinValue, DateTimeKind.Unspecified);
        return new DateTimeOffset(local, zone.GetUtcOffset(local)).ToUniversalTime();
    }
}
