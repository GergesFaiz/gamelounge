using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Time.Testing;

namespace GameLounge.Api.Tests.Support;

/// <summary>The API on its own throwaway database, with a controllable clock.</summary>
public class ApiFactory : WebApplicationFactory<Program>, IAsyncLifetime
{
    public TestDatabase Database { get; }

    public ApiFactory() => Database = new TestDatabase(MigrateDatabase);

    /// <summary>False leaves the database empty, for tests of the app's own startup migration.</summary>
    protected virtual bool MigrateDatabase => true;

    public FakeTimeProvider Clock { get; } = new(new DateTimeOffset(2027, 1, 15, 10, 0, 0, TimeSpan.Zero));

    /// <summary>Generous by default so ordinary tests can log in freely; hardening tests lower it.</summary>
    protected virtual int AuthPermitsPerMinute => 100_000;

    protected virtual int PublicPermitsPerMinute => 100_000;

    protected virtual int OrdersPerCodePer10Minutes => 100_000;

    protected virtual int PublicStatusPermitsPerMinute => 100_000;

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseSetting("ConnectionStrings:Default", Database.ConnectionString);
        builder.UseSetting("Jwt:SigningKey", "test-signing-key-test-signing-key-0123456789");
        builder.UseSetting("RateLimiting:AuthPermitsPerMinute", AuthPermitsPerMinute.ToString(System.Globalization.CultureInfo.InvariantCulture));
        builder.UseSetting("RateLimiting:PublicPermitsPerMinute", PublicPermitsPerMinute.ToString(System.Globalization.CultureInfo.InvariantCulture));
        builder.UseSetting("RateLimiting:OrdersPerCodePer10Minutes", OrdersPerCodePer10Minutes.ToString(System.Globalization.CultureInfo.InvariantCulture));
        builder.UseSetting("RateLimiting:PublicStatusPermitsPerMinute", PublicStatusPermitsPerMinute.ToString(System.Globalization.CultureInfo.InvariantCulture));
        builder.UseSetting("Cors:AllowedOrigins:0", "https://app.gamelounge.test");
        builder.ConfigureTestServices(services =>
        {
            services.RemoveAll<TimeProvider>();
            services.AddSingleton<TimeProvider>(Clock);
        });
    }

    public Task InitializeAsync() => Database.InitializeAsync();

    async Task IAsyncLifetime.DisposeAsync()
    {
        await base.DisposeAsync();
        await Database.DisposeAsync();
    }
}
