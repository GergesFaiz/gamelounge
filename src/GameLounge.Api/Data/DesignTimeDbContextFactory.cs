using GameLounge.Api.Tenancy;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;

namespace GameLounge.Api.Data;

/// <summary>Used only by <c>dotnet ef</c> to build migrations.</summary>
public sealed class DesignTimeDbContextFactory : IDesignTimeDbContextFactory<AppDbContext>
{
    public AppDbContext CreateDbContext(string[] args) =>
        new(new DbContextOptionsBuilder<AppDbContext>()
                .UseNpgsql("Host=localhost;Database=gamelounge_design;Username=postgres;Password=postgres")
                .Options,
            new NoTenant(), TimeProvider.System);

    private sealed class NoTenant : ITenantContext
    {
        public Guid? ShopId => null;
    }
}
