using GameLounge.Api.Data;
using GameLounge.Api.Tenancy;
using Microsoft.EntityFrameworkCore;
using Npgsql;

namespace GameLounge.Api.Tests.Support;

/// <summary>A throwaway PostgreSQL database, migrated unless <paramref name="migrate"/> is false. Dropped on dispose.</summary>
public sealed class TestDatabase : IAsyncLifetime
{
    private readonly bool migrate;

    /// <summary>xUnit class fixtures need a single public, parameterless constructor.</summary>
    public TestDatabase() : this(migrate: true) { }

    internal TestDatabase(bool migrate) => this.migrate = migrate;

    private static string ServerConnectionString =>
        Environment.GetEnvironmentVariable("GL_TEST_PG")
        ?? "Host=localhost;Username=postgres;Password=postgres";

    private readonly string _name = "gl_test_" + Guid.NewGuid().ToString("N");

    public string ConnectionString =>
        new NpgsqlConnectionStringBuilder(ServerConnectionString) { Database = _name }.ConnectionString;

    public async Task InitializeAsync()
    {
        await using (var conn = new NpgsqlConnection(ServerConnectionString))
        {
            await conn.OpenAsync();
            await using var cmd = new NpgsqlCommand($"CREATE DATABASE \"{_name}\"", conn);
            await cmd.ExecuteNonQueryAsync();
        }

        if (!migrate) return;
        await using var db = CreateContext(new FixedTenant(null));
        await db.Database.MigrateAsync();
    }

    public AppDbContext CreateContext(ITenantContext tenant, TimeProvider? clock = null) =>
        new(new DbContextOptionsBuilder<AppDbContext>().UseNpgsql(ConnectionString).Options,
            tenant, clock ?? TimeProvider.System);

    public async Task DisposeAsync()
    {
        NpgsqlConnection.ClearAllPools();
        await using var conn = new NpgsqlConnection(ServerConnectionString);
        await conn.OpenAsync();
        await using var cmd = new NpgsqlCommand($"DROP DATABASE IF EXISTS \"{_name}\" WITH (FORCE)", conn);
        await cmd.ExecuteNonQueryAsync();
    }
}

public sealed class FixedTenant(Guid? shopId) : ITenantContext
{
    public Guid? ShopId { get; } = shopId;
}
