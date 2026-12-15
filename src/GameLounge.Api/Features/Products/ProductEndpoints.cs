using System.Security.Claims;
using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Features.Sessions;
using GameLounge.Api.Http;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Products;

public sealed record CreateProductRequest(string Name, decimal Price, string? Category);
public sealed record PatchProductRequest(string? Name, decimal? Price, string? Category, bool? IsActive);
public sealed record ProductDto(Guid Id, string Name, decimal Price, string? Category, bool IsActive);
public sealed record AddItemRequest(Guid ProductId, int Quantity);
public sealed record SessionItemDto(Guid ProductId, string Name, decimal UnitPrice, int Quantity, bool FromOrder);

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
        app.MapGet("/api/v1/sessions/{id:guid}/items", Items).Returns<SessionItemDto[]>().RequireAuthorization(Policies.AnyStaff);
        app.MapPost("/api/v1/sessions/{id:guid}/items", AddItem).Returns<SessionItemDto[]>().RequireAuthorization(Policies.AnyStaff);
    }

    private static ProductDto ToDto(Product p) => new(p.Id, p.Name, p.Price, p.Category, p.IsActive);

    public static SessionItemDto ToDto(SessionItem i) => new(i.ProductId, i.Name, i.UnitPrice, i.Quantity, i.FromOrder);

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
    private static async Task<IResult> AddItem(Guid id, AddItemRequest req, AppDbContext db, ClaimsPrincipal user)
    {
        var session = await db.Sessions.SingleOrDefaultAsync(s => s.Id == id);
        if (session is null) return ApiResults.NotFound();
        if (session.Status == SessionStatus.Closed) return ApiResults.Conflict("Session is closed.");
        if (req.Quantity == 0 || Math.Abs(req.Quantity) > MaxQuantityPerCall)
            return ApiResults.Invalid("quantity", $"Non-zero, at most {MaxQuantityPerCall} per call.");

        var product = await db.Products.SingleOrDefaultAsync(p => p.Id == req.ProductId);
        if (product is null) return ApiResults.Invalid("productId", "Unknown product.");

        if (req.Quantity > 0)
        {
            if (!product.IsActive) return ApiResults.Invalid("productId", "Product is not available.");
            await SessionItemsService.AddAsync(db, session, product.Id, product.Name, product.Price, req.Quantity, fromOrder: false);
        }
        else
        {
            await SessionItemsService.RemoveAsync(db, session, product.Id, -req.Quantity, Guid.Parse(user.FindFirstValue("sub")!));
        }

        SessionItemsService.Touch(db, session);
        await db.SaveChangesAsync();
        return Results.Ok((await ItemsOf(db, id)).Select(ToDto));
    }

    /// <summary>The session's lines, counter lines before QR-order lines of the same product.</summary>
    private static async Task<IResult> Items(Guid id, AppDbContext db)
    {
        if (!await db.Sessions.AnyAsync(s => s.Id == id)) return ApiResults.NotFound();
        return Results.Ok((await ItemsOf(db, id)).Select(ToDto));
    }

    private static Task<List<SessionItem>> ItemsOf(AppDbContext db, Guid sessionId) =>
        db.SessionItems.Where(i => i.SessionId == sessionId).OrderBy(i => i.Name).ThenBy(i => i.FromOrder).ThenBy(i => i.UnitPrice).ToListAsync();
}
