using GameLounge.Api.Features.Floor;
using GameLounge.Api.Realtime;
using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Http;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Features.Devices;

public sealed record CreateDeviceRequest(string Name, string Kind);
public sealed record PatchDeviceRequest(string? Name, bool? IsActive);
public sealed record DeviceRatesRequest(decimal Single, decimal Multi);
public sealed record DeviceDto(Guid Id, Guid BranchId, string Name, string Kind, bool IsActive, decimal SingleRatePerHour, decimal MultiRatePerHour);

public static class DeviceEndpoints
{
    public const decimal MaxRate = 10_000m;

    public static void MapDeviceEndpoints(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/v1/branches/{branchId:guid}/devices", List).Returns<DeviceDto[]>().RequireAuthorization(Policies.AnyStaff);
        app.MapPost("/api/v1/branches/{branchId:guid}/devices", Create).Returns<DeviceDto>(201).RequireAuthorization(Policies.ManagerUp);
        app.MapPatch("/api/v1/devices/{id:guid}", Patch).Returns<DeviceDto>().RequireAuthorization(Policies.ManagerUp);
        app.MapPut("/api/v1/devices/{id:guid}/rates", SetRates).Returns<DeviceDto>().RequireAuthorization(Policies.ManagerUp);
    }

    public static DeviceDto ToDto(Device d) =>
        new(d.Id, d.BranchId, d.Name, d.Kind.ToString(), d.IsActive, d.SingleRatePerHour, d.MultiRatePerHour);

    private static async Task<IResult> List(Guid branchId, AppDbContext db)
    {
        if (!await db.Branches.AnyAsync(b => b.Id == branchId)) return ApiResults.NotFound();
        var devices = await db.Devices.Where(d => d.BranchId == branchId).OrderBy(d => d.Name).ToListAsync();
        return Results.Ok(devices.Select(ToDto));
    }

    private static async Task<IResult> Create(Guid branchId, CreateDeviceRequest req, AppDbContext db, IFloorNotifier notifier)
    {
        if (!await db.Branches.AnyAsync(b => b.Id == branchId)) return ApiResults.NotFound();
        if (string.IsNullOrWhiteSpace(req.Name)) return ApiResults.Invalid("name", "Required.");
        if (!Enum.TryParse<DeviceKind>(req.Kind, ignoreCase: true, out var kind) || !Enum.IsDefined(kind))
            return ApiResults.Invalid("kind", "Unknown device kind.");

        var name = req.Name.Trim();
        if (await db.Devices.AnyAsync(d => d.BranchId == branchId && d.Name == name))
            return ApiResults.Conflict("A device with this name already exists in the branch.");

        var device = new Device { BranchId = branchId, Name = name, Kind = kind };
        db.Devices.Add(device);
        await db.SaveChangesAsync();
        await FloorService.PublishDevicesAsync(db, notifier, device.Id);
        return Results.Created($"/api/v1/devices/{device.Id}", ToDto(device));
    }

    private static async Task<IResult> Patch(Guid id, PatchDeviceRequest req, AppDbContext db, IFloorNotifier notifier)
    {
        var device = await db.Devices.SingleOrDefaultAsync(d => d.Id == id);
        if (device is null) return ApiResults.NotFound();

        if (req.Name is not null)
        {
            var name = req.Name.Trim();
            if (name.Length == 0) return ApiResults.Invalid("name", "Required.");
            if (await db.Devices.AnyAsync(d => d.BranchId == device.BranchId && d.Name == name && d.Id != id))
                return ApiResults.Conflict("A device with this name already exists in the branch.");
            device.Name = name;
        }
        if (req.IsActive is { } active) device.IsActive = active;

        await db.SaveChangesAsync();
        await FloorService.PublishDevicesAsync(db, notifier, device.Id);
        return Results.Ok(ToDto(device));
    }

    private static async Task<IResult> SetRates(Guid id, DeviceRatesRequest req, AppDbContext db, IFloorNotifier notifier)
    {
        var device = await db.Devices.SingleOrDefaultAsync(d => d.Id == id);
        if (device is null) return ApiResults.NotFound();
        if (req.Single is < 0 or > MaxRate) return ApiResults.Invalid("single", $"Between 0 and {MaxRate}.");
        if (req.Multi is < 0 or > MaxRate) return ApiResults.Invalid("multi", $"Between 0 and {MaxRate}.");

        device.SingleRatePerHour = req.Single;
        device.MultiRatePerHour = req.Multi;
        await db.SaveChangesAsync();
        await FloorService.PublishDevicesAsync(db, notifier, device.Id);
        return Results.Ok(ToDto(device));
    }
}
