using System.Security.Claims;
using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Features.Floor;
using GameLounge.Api.Features.Payments;
using GameLounge.Api.Features.Products;
using GameLounge.Api.Features.Shifts;
using GameLounge.Api.Http;
using GameLounge.Api.Realtime;
using GameLounge.Domain.Drawer;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Sales;

public sealed record SaleLineRequest(Guid ProductId, int Quantity);
public sealed record CreateSaleRequest(Guid SaleId, SaleLineRequest[] Lines, decimal Discount, PaymentLine[]? Payments);
public sealed record SaleLineDto(Guid ProductId, string Name, decimal UnitPrice, int Quantity);
public sealed record SaleDto(Guid Id, Guid BranchId, decimal Total, decimal Paid, decimal Change, DateTimeOffset CreatedAtUtc, SaleLineDto[] Lines);

public static class SaleEndpoints
{
    public const int MaxLines = 50;

    public static void MapSaleEndpoints(this IEndpointRouteBuilder app) =>
        app.MapPost("/api/v1/branches/{branchId:guid}/sales", Create).Returns<SaleDto>(201).Produces<SaleDto>(200).RequireAuthorization(Policies.AnyStaff);

    private static SaleDto ToDto(Sale s) => new(s.Id, s.BranchId, s.Total, s.Paid, s.Change, s.CreatedAtUtc,
        s.Lines.OrderBy(l => l.Name, StringComparer.Ordinal).ThenBy(l => l.UnitPrice)
            .Select(l => new SaleLineDto(l.ProductId, l.Name, l.UnitPrice, l.Quantity)).ToArray());

    private static Task<Sale?> LoadAsync(AppDbContext db, Guid id) =>
        db.Sales.Include(s => s.Lines).SingleOrDefaultAsync(s => s.Id == id);

    /// <summary>A repeated sale id answers with the stored sale; the same id on another branch is a clash.</summary>
    private static IResult Replay(Sale existing, Guid branchId) =>
        existing.BranchId == branchId ? Results.Ok(ToDto(existing)) : ApiResults.Conflict("This sale id is already used.");

    private static async Task<IResult> Create(Guid branchId, CreateSaleRequest req, AppDbContext db, ClaimsPrincipal user, IFloorNotifier notifier)
    {
        if (!await db.Branches.AnyAsync(b => b.Id == branchId)) return ApiResults.NotFound();
        if (req.SaleId == Guid.Empty) return ApiResults.Invalid("saleId", "Required.");

        var existing = await LoadAsync(db, req.SaleId);
        if (existing is not null) return Replay(existing, branchId);

        if (req.Lines is not { Length: > 0 and <= MaxLines }) return ApiResults.Invalid("lines", $"Between 1 and {MaxLines} lines.");
        if (req.Lines.Any(l => l.Quantity is < 1 or > ProductEndpoints.MaxQuantityPerCall))
            return ApiResults.Invalid("lines", $"Quantity between 1 and {ProductEndpoints.MaxQuantityPerCall}.");
        if (req.Discount < 0) return ApiResults.Invalid("discount", "Must be zero or more.");
        if (req.Discount > 0 && !(user.IsInRole("Owner") || user.IsInRole("Manager"))) return Results.Forbid();

        var shift = await ShiftService.OpenShiftAsync(db, branchId);
        if (shift is null) return ApiResults.Conflict("Open a shift before selling.");

        var wanted = req.Lines.GroupBy(l => l.ProductId).Select(g => (ProductId: g.Key, Quantity: g.Sum(l => l.Quantity))).ToList();
        var ids = wanted.Select(w => w.ProductId).ToList();
        var products = await db.Products.Where(p => ids.Contains(p.Id)).ToDictionaryAsync(p => p.Id);
        if (wanted.Any(w => !products.TryGetValue(w.ProductId, out var p) || !p.IsActive))
            return ApiResults.Invalid("lines", "Unknown or unavailable product.");

        var lines = wanted.Select(w => new SaleLine
        {
            ProductId = w.ProductId, Name = products[w.ProductId].Name, UnitPrice = products[w.ProductId].Price, Quantity = w.Quantity,
        }).ToList();
        var subtotal = lines.Sum(l => l.UnitPrice * l.Quantity);
        if (req.Discount > subtotal) return ApiResults.Invalid("discount", "Discount is larger than the bill.");
        var total = subtotal - req.Discount;

        if (PaymentRules.Evaluate(req.Payments, total, out var error) is not { } paid) return error!;

        var now = db.Clock.GetUtcNow();
        var userId = Guid.Parse(user.FindFirstValue("sub")!);
        var sale = new Sale
        {
            Id = req.SaleId, BranchId = branchId, ShiftId = shift.Id, CreatedByUserId = userId, CreatedAtUtc = now,
            Discount = req.Discount, Total = total, Paid = paid.Paid, Change = paid.Change, Lines = lines,
        };
        db.Sales.Add(sale);
        PaymentRules.AddPayments(db, paid, shift.Id, now, saleId: sale.Id);
        if (paid.NetCash > 0) ShiftService.AddEntry(db, shift, DrawerEntryKind.CashPayment, paid.NetCash, userId, saleId: sale.Id);

        try
        {
            await db.SaveChangesAsync();
        }
        catch (DbUpdateException e) when (e.InnerException is Npgsql.PostgresException { SqlState: "23505" })
        {
            // A parallel retry with the same id won the race (the whole save rolled back): answer like a sequential retry.
            db.ChangeTracker.Clear();
            var winner = await LoadAsync(db, req.SaleId);
            return winner is not null ? Replay(winner, branchId) : ApiResults.Conflict("This sale id is already used.");
        }
        await FloorService.PublishShiftAsync(db, notifier, branchId);
        return Results.Created($"/api/v1/branches/{branchId}/sales/{sale.Id}", ToDto(sale));
    }
}
