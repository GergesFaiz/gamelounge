using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Sessions;

/// <summary>Adds product lines to a session's bill. Callers save.</summary>
public static class SessionItemsService
{
    /// <summary>Adds units, merging into the line with the same product, price and origin (counter or order).</summary>
    public static async Task AddAsync(AppDbContext db, Session s, Guid productId, string name, decimal unitPrice, int quantity, bool fromOrder)
    {
        var line = await db.SessionItems.FirstOrDefaultAsync(i =>
            i.SessionId == s.Id && i.ProductId == productId && i.UnitPrice == unitPrice && i.FromOrder == fromOrder);
        if (line is null)
        {
            db.SessionItems.Add(new SessionItem
            {
                SessionId = s.Id, ProductId = productId, Name = name, UnitPrice = unitPrice, Quantity = quantity, FromOrder = fromOrder,
            });
        }
        else
        {
            line.Quantity += quantity;
        }
        Touch(db, s);
    }

    /// <summary>Removes units (the lines at the product's current price first, never below zero) and logs each slice. Callers save.</summary>
    public static async Task RemoveAsync(AppDbContext db, Session s, Guid productId, int quantity, Guid userId, DateTimeOffset? at = null)
    {
        var price = await db.Products.Where(p => p.Id == productId).Select(p => p.Price).SingleAsync();
        var lines = await db.SessionItems.Where(i => i.SessionId == s.Id && i.ProductId == productId).ToListAsync();
        var toRemove = quantity;
        var now = at ?? db.Clock.GetUtcNow();
        foreach (var line in lines.OrderByDescending(l => l.UnitPrice == price))
        {
            var take = Math.Min(toRemove, line.Quantity);
            line.Quantity -= take;
            toRemove -= take;
            if (take > 0)
            {
                db.ItemRemovals.Add(new ItemRemoval
                {
                    SessionId = s.Id, DeviceId = s.DeviceId, ProductId = productId, Name = line.Name, UnitPrice = line.UnitPrice,
                    Quantity = take, RemovedByUserId = userId, AtUtc = now,
                });
            }
            if (line.Quantity == 0) db.SessionItems.Remove(line);
            if (toRemove == 0) break;
        }
        Touch(db, s);
    }

    /// <summary>Marks the session modified so the save carries its xmin check: parallel adds and a racing checkout
    /// then fail with DbUpdateConcurrencyException (→ 409) instead of losing units or billing a closed session.</summary>
    public static void Touch(AppDbContext db, Session s) => db.Entry(s).Property(x => x.Status).IsModified = true;
}
