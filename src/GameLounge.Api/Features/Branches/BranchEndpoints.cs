using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Http;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Branches;

public sealed record CreateBranchRequest(string Name);
public sealed record BranchDto(Guid Id, string Name, bool QrOrderingPaused);

public static class BranchEndpoints
{
    public static void MapBranchEndpoints(this IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/v1/branches");
        g.MapGet("/", List).Returns<BranchDto[]>().RequireAuthorization(Policies.AnyStaff);
        g.MapPost("/", Create).Returns<BranchDto>(201).RequireAuthorization(Policies.OwnerOnly);
    }

    private static async Task<IResult> List(AppDbContext db) =>
        Results.Ok(await db.Branches.OrderBy(b => b.Name).Select(b => new BranchDto(b.Id, b.Name, b.QrOrderingPaused)).ToListAsync());

    private static async Task<IResult> Create(CreateBranchRequest req, AppDbContext db)
    {
        if (string.IsNullOrWhiteSpace(req.Name)) return ApiResults.Invalid("name", "Required.");
        var branch = new Branch { Name = req.Name.Trim() };
        db.Branches.Add(branch);
        await db.SaveChangesAsync();
        return Results.Created($"/api/v1/branches/{branch.Id}", new BranchDto(branch.Id, branch.Name, branch.QrOrderingPaused));
    }
}
