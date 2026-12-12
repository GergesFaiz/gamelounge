using System.Net;
using System.Net.Http.Json;
using GameLounge.Api.Tests.Support;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace GameLounge.Api.Tests;

/// <summary>The production auth limit (10/min), plus test-only routes that throw, to exercise error handling.</summary>
public sealed class StrictApiFactory : ApiFactory
{
    protected override int AuthPermitsPerMinute => 10;

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        base.ConfigureWebHost(builder);
        builder.ConfigureTestServices(s => s.AddSingleton<IStartupFilter, ThrowingRoutes>());
    }

    private sealed class ThrowingRoutes : IStartupFilter
    {
        public Action<IApplicationBuilder> Configure(Action<IApplicationBuilder> next) => app =>
        {
            next(app);
            app.Map("/__test/concurrency", a => a.Run(_ => throw new DbUpdateConcurrencyException("row changed")));
            app.Map("/__test/boom", a => a.Run(_ => throw new InvalidOperationException("secret-internal-detail")));
        };
    }
}

public class HardeningTests(StrictApiFactory factory) : IClassFixture<StrictApiFactory>
{
    private const string Allowed = "https://app.gamelounge.test";

    [Fact]
    public async Task Eleventh_login_attempt_in_a_minute_returns_429()
    {
        var http = factory.CreateClient();
        var body = new { phone = "01011111111", password = "wrong-password" };

        for (var i = 0; i < 10; i++)
            Assert.Equal(HttpStatusCode.Unauthorized, (await http.PostAsJsonAsync("/api/v1/auth/login", body)).StatusCode);
        var eleventh = await http.PostAsJsonAsync("/api/v1/auth/login", body);

        Assert.Equal(HttpStatusCode.TooManyRequests, eleventh.StatusCode);
        Assert.True(eleventh.Headers.RetryAfter is not null, "Retry-After header expected");
        // Non-auth routes are not throttled by the auth limiter.
        Assert.Equal(HttpStatusCode.OK, (await http.GetAsync("/health")).StatusCode);
    }

    [Fact]
    public async Task Auth_responses_are_no_store()
    {
        var r = await factory.CreateClient().PostAsJsonAsync("/api/v1/auth/refresh", new { refreshToken = "nope" });

        Assert.True(r.Headers.CacheControl?.NoStore, "Cache-Control: no-store expected");
    }

    [Fact]
    public async Task Every_response_carries_security_headers()
    {
        var r = await factory.CreateClient().GetAsync("/api/v1/does-not-exist");

        Assert.Equal("nosniff", Assert.Single(r.Headers.GetValues("X-Content-Type-Options")));
        Assert.Equal("DENY", Assert.Single(r.Headers.GetValues("X-Frame-Options")));
        Assert.Equal("no-referrer", Assert.Single(r.Headers.GetValues("Referrer-Policy")));
    }

    private Task<HttpResponseMessage> Preflight(string origin)
    {
        var req = new HttpRequestMessage(HttpMethod.Options, "/api/v1/branches");
        req.Headers.Add("Origin", origin);
        req.Headers.Add("Access-Control-Request-Method", "POST");
        req.Headers.Add("Access-Control-Request-Headers", "authorization,content-type");
        return factory.CreateClient().SendAsync(req);
    }

    [Fact]
    public async Task Listed_origin_gets_CORS_headers()
    {
        var r = await Preflight(Allowed);

        Assert.Equal(Allowed, Assert.Single(r.Headers.GetValues("Access-Control-Allow-Origin")));
    }

    [Fact]
    public async Task Unlisted_origin_gets_no_CORS_headers()
    {
        var r = await Preflight("https://evil.example");

        Assert.False(r.Headers.Contains("Access-Control-Allow-Origin"));
    }

    [Fact]
    public async Task Concurrency_conflict_maps_to_409_problem()
    {
        var r = await factory.CreateClient().GetAsync("/__test/concurrency");

        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
        Assert.Equal("application/problem+json", r.Content.Headers.ContentType?.MediaType);
    }

    [Fact]
    public async Task Unhandled_error_returns_problem_500_without_internals()
    {
        var r = await factory.CreateClient().GetAsync("/__test/boom");
        var body = await r.Content.ReadAsStringAsync();

        Assert.Equal(HttpStatusCode.InternalServerError, r.StatusCode);
        Assert.Equal("application/problem+json", r.Content.Headers.ContentType?.MediaType);
        Assert.DoesNotContain("secret-internal-detail", body);
    }
}
