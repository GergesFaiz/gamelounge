using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Http;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Products;

public sealed record CreateProductRequest(string Name, decimal Price, string? Category);
public sealed record PatchProductRequest(string? Name, decimal? Price, string? Category, bool? IsActive);
public sealed record ProductDto(Guid Id, string Name, decimal Price, string? Category, bool IsActive);
public sealed record AddItemRequest(Guid ProductId, int Quantity);
public sealed record SessionItemDto(Guid ProductId, string Name, decimal UnitPrice, int Quantity);

public static class ProductEndpoints
{
    public const decimal MaxPrice = 100_000m;
    public const int MaxQuantityPerCall = 100;

    public static void MapProductEndpoints(this IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/v1/products");
        g.MapGet("/", List).Returns<ProductDto[]>().RequireAuthorization(Policies.AnyStaff);
        g.MapPost("/", Create).Returns<ProductDto>(201).RequireAuthorization(Policies.ManagerUp);
        g.MapPatch("/{id:guid}", Patch).Returns<ProductDto>().RequireAuthorization(Policies.ManagerUp);
        app.MapPost("/api/v1/sessions/{id:guid}/items", AddItem).Returns<SessionItemDto[]>().RequireAuthorization(Policies.AnyStaff);
    }

    private static ProductDto ToDto(Product p) => new(p.Id, p.Name, p.Price, p.Category, p.IsActive);

    public static SessionItemDto ToDto(SessionItem i) => new(i.ProductId, i.Name, i.UnitPrice, i.Quantity);

    private static async Task<IResult> List(AppDbContext db) =>
        Results.Ok((await db.Products.OrderBy(p => p.Category).ThenBy(p => p.Name).ToListAsync()).Select(ToDto));

    private static async Task<IResult> Create(CreateProductRequest req, AppDbContext db)
    {
        if (string.IsNullOrWhiteSpace(req.Name)) return ApiResults.Invalid("name", "Required.");
        if (req.Price is < 0 or > MaxPrice) return ApiResults.Invalid("price", $"Between 0 and {MaxPrice}.");
        var p = new Product { Name = req.Name.Trim(), Price = req.Price, Category = req.Category?.Trim() };
        db.Products.Add(p);
        await db.SaveChangesAsync();
        return Results.Created($"/api/v1/products/{p.Id}", ToDto(p));
    }

    private static async Task<IResult> Patch(Guid id, PatchProductRequest req, AppDbContext db)
    {
        var p = await db.Products.SingleOrDefaultAsync(x => x.Id == id);
        if (p is null) return ApiResults.NotFound();
        if (req.Name is not null)
        {
            if (string.IsNullOrWhiteSpace(req.Name)) return ApiResults.Invalid("name", "Required.");
            p.Name = req.Name.Trim();
        }
        if (req.Price is { } price)
        {
            if (price is < 0 or > MaxPrice) return ApiResults.Invalid("price", $"Between 0 and {MaxPrice}.");
            p.Price = price;
        }
        if (req.Category is not null) p.Category = req.Category.Trim();
        if (req.IsActive is { } active) p.IsActive = active;
        await db.SaveChangesAsync();
        return Results.Ok(ToDto(p));
    }

    /// <summary>Positive quantity adds, negative removes (newest lines first, never below zero).</summary>
    private static async Task<IResult> AddItem(Guid id, AddItemRequest req, AppDbContext db)
    {
        var session = await db.Sessions.SingleOrDefaultAsync(s => s.Id == id);
        if (session is null) return ApiResults.NotFound();
        if (session.Status == SessionStatus.Closed) return ApiResults.Conflict("Session is closed.");
        if (req.Quantity == 0 || Math.Abs(req.Quantity) > MaxQuantityPerCall)
            return ApiResults.Invalid("quantity", $"Non-zero, at most {MaxQuantityPerCall} per call.");

        var product = await db.Products.SingleOrDefaultAsync(p => p.Id == req.ProductId);
        if (product is null) return ApiResults.Invalid("productId", "Unknown product.");

        var lines = await db.SessionItems.Where(i => i.SessionId == id && i.ProductId == product.Id).ToListAsync();
        if (req.Quantity > 0)
        {
            if (!product.IsActive) return ApiResults.Invalid("productId", "Product is not available.");
            var line = lines.FirstOrDefault(l => l.UnitPrice == product.Price);
            if (line is null)
            {
                db.SessionItems.Add(new SessionItem
                {
                    SessionId = id, ProductId = product.Id, Name = product.Name, UnitPrice = product.Price, Quantity = req.Quantity,
                });
            }
            else
            {
                line.Quantity += req.Quantity;
            }
        }
        else
        {
            var toRemove = -req.Quantity;
            foreach (var line in lines.OrderByDescending(l => l.UnitPrice == product.Price))
            {
                var take = Math.Min(toRemove, line.Quantity);
                line.Quantity -= take;
                toRemove -= take;
                if (line.Quantity == 0) db.SessionItems.Remove(line);
                if (toRemove == 0) break;
            }
        }

        // Touch the session so the save carries its xmin check: parallel adds and a racing checkout
        // then fail with DbUpdateConcurrencyException (→ 409) instead of losing units or billing a closed session.
        db.Entry(session).Property(x => x.Status).IsModified = true;
        await db.SaveChangesAsync();
        var items = await db.SessionItems.Where(i => i.SessionId == id).OrderBy(i => i.Name).ToListAsync();
        return Results.Ok(items.Select(ToDto));
    }
}
