using System.Globalization;
using System.Threading.RateLimiting;
using GameLounge.Api.Features.PublicOrders;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Http;

public static class Hardening
{
    public const string AuthPolicy = "auth";
    public const string PublicPolicy = "public";
    public const string PublicOrderPolicy = "publicOrder";
    public const string PublicStatusPolicy = "publicStatus";
    public const string CorsPolicy = "apps";

    public const string OrderPageCsp =
        "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self'; " +
        "frame-ancestors 'none'; base-uri 'none'; form-action 'none'";

    public static IServiceCollection AddGameLoungeHardening(this IServiceCollection services, IConfiguration config)
    {
        var permits = config.GetValue("RateLimiting:AuthPermitsPerMinute", 10);
        var publicPermits = config.GetValue("RateLimiting:PublicPermitsPerMinute", 60);
        var statusPermits = config.GetValue("RateLimiting:PublicStatusPermitsPerMinute", 300);
        var ordersPerCode = config.GetValue("RateLimiting:OrdersPerCodePer10Minutes", 10);
        services.AddRateLimiter(o =>
        {
            o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
            o.OnRejected = (ctx, _) =>
            {
                ctx.HttpContext.Response.Headers.RetryAfter = "60";
                return ValueTask.CompletedTask;
            };
            // Per client IP. Behind a reverse proxy, configure ForwardedHeaders with the proxy's address
            // first, or every client shares the proxy's IP (see docs/security.md).
            o.AddPolicy(AuthPolicy, ctx => RateLimitPartition.GetFixedWindowLimiter(
                ctx.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                _ => new FixedWindowRateLimiterOptions { PermitLimit = permits, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 }));
            o.AddPolicy(PublicPolicy, ctx => RateLimitPartition.GetFixedWindowLimiter(
                ctx.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                _ => new FixedWindowRateLimiterOptions { PermitLimit = publicPermits, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 }));
            // The page polls the status route every few seconds, and a café's phones share one public IP.
            o.AddPolicy(PublicStatusPolicy, ctx => RateLimitPartition.GetFixedWindowLimiter(
                ctx.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                _ => new FixedWindowRateLimiterOptions { PermitLimit = statusPermits, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 }));
            // Per order code, on the public POST routes. An endpoint's policy replaces its group's, so the
            // per-IP limit of those POSTs sits in the global limiter below and both apply.
            o.AddPolicy(PublicOrderPolicy, ctx => RateLimitPartition.GetFixedWindowLimiter(
                "code:" + (ctx.Request.RouteValues["code"] is string code && OrderCode.IsWellFormed(code) ? code : "malformed"),
                _ => new FixedWindowRateLimiterOptions { PermitLimit = ordersPerCode, Window = TimeSpan.FromMinutes(10), QueueLimit = 0 }));
            o.GlobalLimiter = PartitionedRateLimiter.Create<HttpContext, string>(ctx =>
                HttpMethods.IsPost(ctx.Request.Method) && ctx.Request.Path.StartsWithSegments("/api/public/v1/o")
                    ? RateLimitPartition.GetFixedWindowLimiter(
                        "post-ip:" + (ctx.Connection.RemoteIpAddress?.ToString() ?? "unknown"),
                        _ => new FixedWindowRateLimiterOptions { PermitLimit = publicPermits, Window = TimeSpan.FromMinutes(1), QueueLimit = 0 })
                    : RateLimitPartition.GetNoLimiter("none"));
        });

        var origins = config.GetSection("Cors:AllowedOrigins").Get<string[]>() ?? [];
        services.AddCors(o => o.AddPolicy(CorsPolicy, p => p.WithOrigins(origins).AllowAnyHeader().AllowAnyMethod()));

        services.AddExceptionHandler<ConcurrencyExceptionHandler>();
        return services;
    }

    public static WebApplication UseGameLoungeHardening(this WebApplication app)
    {
        app.UseExceptionHandler();
        app.Use((ctx, next) =>
        {
            ctx.Response.OnStarting(() =>
            {
                var h = ctx.Response.Headers;
                h.XContentTypeOptions = "nosniff";
                h.XFrameOptions = "DENY";
                h["Referrer-Policy"] = "no-referrer";
                // API answers carry tokens and money: never cache them.
                if (ctx.Request.Path.StartsWithSegments("/api")) h.CacheControl = "no-store";
                // The customer order page and its assets: locked-down CSP, always revalidated.
                else if (ctx.Request.Path.StartsWithSegments("/o") || ctx.Request.Path.StartsWithSegments("/order"))
                {
                    h.ContentSecurityPolicy = OrderPageCsp;
                    h.CacheControl = "no-cache";
                }
                return Task.CompletedTask;
            });
            return next(ctx);
        });
        app.UseCors(CorsPolicy);
        app.UseRateLimiter();
        return app;
    }

    /// <summary>A row changed under us (optimistic concurrency): the client should reload and retry.</summary>
    private sealed class ConcurrencyExceptionHandler(IProblemDetailsService problems) : IExceptionHandler
    {
        public async ValueTask<bool> TryHandleAsync(HttpContext ctx, Exception exception, CancellationToken ct)
        {
            if (exception is not DbUpdateConcurrencyException) return false;
            ctx.Response.StatusCode = StatusCodes.Status409Conflict;
            return await problems.TryWriteAsync(new ProblemDetailsContext
            {
                HttpContext = ctx,
                ProblemDetails = { Status = 409, Title = "Conflict", Detail = "The record changed meanwhile; reload and try again." },
            });
        }
    }
}
