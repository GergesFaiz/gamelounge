using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Http;
using GameLounge.Domain.Phone;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Staff;

public sealed record CreateStaffRequest(string Name, string Phone, string Password, string Role, decimal MonthlySalary);
public sealed record PatchStaffRequest(string? Name, string? Role, decimal? MonthlySalary, bool? IsActive);
public sealed record StaffDto(Guid Id, string Name, string Phone, string Role, decimal MonthlySalary, bool IsActive);

public static class StaffEndpoints
{
    public static void MapStaffEndpoints(this IEndpointRouteBuilder app)
    {
        var g = app.MapGroup("/api/v1/staff");
        g.MapGet("/", List).Returns<StaffDto[]>().RequireAuthorization(Policies.ManagerUp);
        g.MapPost("/", Create).Returns<StaffDto>(201).RequireAuthorization(Policies.OwnerOnly);
        g.MapPatch("/{id:guid}", Patch).Returns<StaffDto>().RequireAuthorization(Policies.OwnerOnly);
    }

    private static StaffDto ToDto(AppUser u) => new(u.Id, u.Name, u.Phone, u.Role.ToString(), u.MonthlySalary, u.IsActive);

    private static async Task<IResult> List(AppDbContext db) =>
        Results.Ok((await db.Users.OrderBy(u => u.Name).ToListAsync()).Select(ToDto));

    private static async Task<IResult> Create(CreateStaffRequest req, AppDbContext db, IPasswordHasher<AppUser> hasher)
    {
        if (string.IsNullOrWhiteSpace(req.Name)) return ApiResults.Invalid("name", "Required.");
        if (!TryStaffRole(req.Role, out var role)) return ApiResults.Invalid("role", "Must be Manager or Cashier.");
        if (req.MonthlySalary < 0) return ApiResults.Invalid("monthlySalary", "Must be zero or more.");
        if ((req.Password ?? "").Length < AuthEndpoints.MinPasswordLength)
            return ApiResults.Invalid("password", $"At least {AuthEndpoints.MinPasswordLength} characters.");
        string phone;
        try { phone = PhoneNumber.Normalize(req.Phone ?? ""); }
        catch (FormatException) { return ApiResults.Invalid("phone", "Invalid Egyptian mobile number."); }

        if (await db.Users.IgnoreQueryFilters().AnyAsync(u => u.Phone == phone))
            return ApiResults.Conflict("Phone number already registered.");

        var user = new AppUser { Name = req.Name.Trim(), Phone = phone, Role = role, MonthlySalary = req.MonthlySalary };
        user.PasswordHash = hasher.HashPassword(user, req.Password!);
        db.Users.Add(user);
        await db.SaveChangesAsync();
        return Results.Created($"/api/v1/staff/{user.Id}", ToDto(user));
    }

    private static async Task<IResult> Patch(Guid id, PatchStaffRequest req, AppDbContext db)
    {
        var user = await db.Users.SingleOrDefaultAsync(u => u.Id == id);
        if (user is null) return ApiResults.NotFound();
        if (user.Role == Role.Owner) return ApiResults.Invalid("id", "The owner account cannot be changed here.");

        if (req.Name is not null)
        {
            if (string.IsNullOrWhiteSpace(req.Name)) return ApiResults.Invalid("name", "Required.");
            user.Name = req.Name.Trim();
        }
        if (req.Role is not null)
        {
            if (!TryStaffRole(req.Role, out var role)) return ApiResults.Invalid("role", "Must be Manager or Cashier.");
            user.Role = role;
        }
        if (req.MonthlySalary is { } salary)
        {
            if (salary < 0) return ApiResults.Invalid("monthlySalary", "Must be zero or more.");
            user.MonthlySalary = salary;
        }
        if (req.IsActive is { } active) user.IsActive = active;

        await db.SaveChangesAsync();
        return Results.Ok(ToDto(user));
    }

    private static bool TryStaffRole(string? value, out Role role) =>
        Enum.TryParse(value, ignoreCase: true, out role) && role is Role.Manager or Role.Cashier;
}
