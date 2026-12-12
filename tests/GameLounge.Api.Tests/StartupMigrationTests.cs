using System.Net;
using GameLounge.Api.Tests.Support;
using Microsoft.AspNetCore.Hosting;

namespace GameLounge.Api.Tests;

public sealed class UnmigratedApiFactory : ApiFactory
{
    protected override bool MigrateDatabase => false;

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        base.ConfigureWebHost(builder);
        builder.UseSetting("Database:MigrateOnStartup", "true");
    }
}

public class StartupMigrationTests(UnmigratedApiFactory factory) : IClassFixture<UnmigratedApiFactory>
{
    [Fact]
    public async Task MigrateOnStartup_creates_the_schema_on_an_empty_database()
    {
        var (owner, _, _) = await TestClients.RegisterShopAsync(factory);

        Assert.Equal(HttpStatusCode.OK, (await owner.GetAsync("/api/v1/branches")).StatusCode);
    }
}
