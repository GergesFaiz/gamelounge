using GameLounge.Api.Auth;
using GameLounge.Api.Data;
using GameLounge.Api.Features.Branches;
using GameLounge.Api.Features.Devices;
using GameLounge.Api.Features.Floor;
using GameLounge.Api.Features.Orders;
using GameLounge.Api.Features.Products;
using GameLounge.Api.Features.PublicOrders;
using GameLounge.Api.Features.Sales;
using GameLounge.Api.Features.Reports;
using GameLounge.Api.Features.Sessions;
using GameLounge.Api.Features.Shifts;
using GameLounge.Api.Features.Staff;
using GameLounge.Api.Features.StaffMoney;
using GameLounge.Api.Features.Till;
using GameLounge.Api.Http;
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
builder.Services.AddGameLoungeHardening(builder.Configuration);
if (!builder.Environment.IsDevelopment()) builder.Logging.AddJsonConsole();
builder.Services.AddSignalR();
builder.Services.AddOpenApi();
builder.Services.AddSingleton<IFloorNotifier, FloorNotifier>();
builder.Services.AddHealthChecks();

var app = builder.Build();

// Opt-in (docker-compose sets it). Production deployments should run migrations as a separate release step.
if (app.Configuration.GetValue<bool>("Database:MigrateOnStartup"))
{
    using var scope = app.Services.CreateScope();
    scope.ServiceProvider.GetRequiredService<AppDbContext>().Database.Migrate();
}

app.UseGameLoungeHardening();
app.UseStaticFiles();

app.UseAuthentication();
app.UseAuthorization();

app.MapHealthChecks("/health");
// The customer page for any code: the page itself asks the API and shows "invalid code" for unknown ones.
app.MapGet("/o/{code}", (IWebHostEnvironment env) =>
    Results.File(env.WebRootFileProvider.GetFileInfo("order/index.html").CreateReadStream(), "text/html; charset=utf-8"))
    .AllowAnonymous().ExcludeFromDescription();
app.MapAuthEndpoints();
app.MapBranchEndpoints();
app.MapStaffEndpoints();
app.MapDeviceEndpoints();
app.MapSessionEndpoints();
app.MapCheckoutEndpoint();
app.MapProductEndpoints();
app.MapSaleEndpoints();
app.MapOrderCodeEndpoints();
app.MapOrderEndpoints();
app.MapPublicOrderEndpoints();
app.MapShiftEndpoints();
app.MapStaffMoneyEndpoints();
app.MapReportEndpoints();
app.MapFloorEndpoints();
app.MapTillEndpoints();
app.MapHub<FloorHub>(FloorHub.Path);

// The contract is served in Development only; contracts/openapi.v1.json is the published copy.
if (app.Environment.IsDevelopment()) app.MapOpenApi();

app.Run();

public partial class Program;
