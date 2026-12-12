using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Features.Branches;
using GameLounge.Api.Features.Devices;
using GameLounge.Api.Features.Floor;
using GameLounge.Api.Features.Products;
using GameLounge.Api.Features.Reports;
using GameLounge.Api.Features.Sessions;
using GameLounge.Api.Features.Shifts;
using GameLounge.Api.Features.Staff;
using GameLounge.Api.Features.StaffMoney;
using GameLounge.Api.Realtime;
using GameLounge.Api.Tenancy;
using Microsoft.EntityFrameworkCore;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddHttpContextAccessor();
builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddScoped<ITenantContext, TenantContext>();
builder.Services.AddDbContext<AppDbContext>(o =>
    o.UseNpgsql(builder.Configuration.GetConnectionString("Default")));
builder.Services.AddGameLoungeAuth(builder.Configuration);
builder.Services.AddProblemDetails();
builder.Services.AddSignalR();
builder.Services.AddOpenApi();
builder.Services.AddSingleton<IFloorNotifier, FloorNotifier>();
builder.Services.AddHealthChecks();

var app = builder.Build();

app.UseAuthentication();
app.UseAuthorization();

app.MapHealthChecks("/health");
app.MapAuthEndpoints();
app.MapBranchEndpoints();
app.MapStaffEndpoints();
app.MapDeviceEndpoints();
app.MapSessionEndpoints();
app.MapCheckoutEndpoint();
app.MapProductEndpoints();
app.MapShiftEndpoints();
app.MapStaffMoneyEndpoints();
app.MapReportEndpoints();
app.MapFloorEndpoints();
app.MapHub<FloorHub>(FloorHub.Path);

// The contract is served in Development only; contracts/openapi.v1.json is the published copy.
if (app.Environment.IsDevelopment()) app.MapOpenApi();

app.Run();

public partial class Program;
