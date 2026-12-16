using GameLounge.Api.Data.Entities;
using GameLounge.Api.Tenancy;
using Microsoft.EntityFrameworkCore;

namespace GameLounge.Api.Data;

public class AppDbContext(DbContextOptions<AppDbContext> options, ITenantContext tenant, TimeProvider clock)
    : DbContext(options)
{
    /// <summary>Referenced by the tenant query filters; EF re-evaluates it per context instance.</summary>
    public Guid? CurrentShopId => tenant.ShopId;

    public TimeProvider Clock => clock;

    public DbSet<Shop> Shops => Set<Shop>();
    public DbSet<Branch> Branches => Set<Branch>();
    public DbSet<AppUser> Users => Set<AppUser>();
    public DbSet<RefreshToken> RefreshTokens => Set<RefreshToken>();
    public DbSet<Device> Devices => Set<Device>();
    public DbSet<Session> Sessions => Set<Session>();
    public DbSet<SessionSegment> SessionSegments => Set<SessionSegment>();
    public DbSet<Product> Products => Set<Product>();
    public DbSet<SessionItem> SessionItems => Set<SessionItem>();
    public DbSet<Shift> Shifts => Set<Shift>();
    public DbSet<DrawerEntryRow> DrawerEntries => Set<DrawerEntryRow>();
    public DbSet<Sale> Sales => Set<Sale>();
    public DbSet<SaleLine> SaleLines => Set<SaleLine>();
    public DbSet<Order> Orders => Set<Order>();
    public DbSet<OrderLine> OrderLines => Set<OrderLine>();
    public DbSet<ItemRemoval> ItemRemovals => Set<ItemRemoval>();
    public DbSet<Payment> Payments => Set<Payment>();
    public DbSet<AttendanceRecord> Attendance => Set<AttendanceRecord>();
    public DbSet<Advance> Advances => Set<Advance>();
    public DbSet<TillCommandLog> TillCommands => Set<TillCommandLog>();

    protected override void ConfigureConventions(ModelConfigurationBuilder builder)
    {
        builder.Properties<decimal>().HavePrecision(12, 2);
    }

    protected override void OnModelCreating(ModelBuilder modelBuilder)
    {
        modelBuilder.ApplyConfigurationsFromAssembly(typeof(AppDbContext).Assembly);

        modelBuilder.Entity<Shop>().Property(x => x.Name).HasMaxLength(120);
        modelBuilder.Entity<Branch>().Property(x => x.Name).HasMaxLength(120);
        modelBuilder.Entity<AppUser>(e =>
        {
            e.Property(x => x.Name).HasMaxLength(120);
            e.Property(x => x.Phone).HasMaxLength(20);
            e.Property(x => x.Role).HasConversion<string>().HasMaxLength(20);
            e.HasIndex(x => x.Phone).IsUnique();
        });
        modelBuilder.Entity<Device>(e =>
        {
            e.Property(x => x.Name).HasMaxLength(60);
            e.Property(x => x.Kind).HasConversion<string>().HasMaxLength(20);
            e.HasIndex(x => new { x.BranchId, x.Name }).IsUnique();
            e.Property(x => x.OrderCode).HasMaxLength(43);
            e.HasIndex(x => x.OrderCode).IsUnique().HasFilter("\"OrderCode\" IS NOT NULL");
            e.HasOne<Branch>().WithMany().HasForeignKey(x => x.BranchId).OnDelete(DeleteBehavior.Restrict);
        });
        modelBuilder.Entity<Session>(e =>
        {
            e.Property(x => x.Id).ValueGeneratedNever();
            e.Property(x => x.Version).IsRowVersion();
            e.Property(x => x.Status).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.Mode).HasConversion<string>().HasMaxLength(20);
            e.HasIndex(x => x.DeviceId).IsUnique()
                .HasFilter("\"Status\" <> 'Closed'")
                .HasDatabaseName("ux_session_active_per_device");
            e.HasIndex(x => new { x.BranchId, x.ClosedAtUtc });
            e.HasOne<Device>().WithMany().HasForeignKey(x => x.DeviceId).OnDelete(DeleteBehavior.Restrict);
            e.HasMany(x => x.Segments).WithOne().HasForeignKey(x => x.SessionId).OnDelete(DeleteBehavior.Cascade);
        });
        modelBuilder.Entity<SessionSegment>(e =>
        {
            e.Property(x => x.Mode).HasConversion<string>().HasMaxLength(20);
        });
        modelBuilder.Entity<Product>(e =>
        {
            e.Property(x => x.Name).HasMaxLength(80);
            e.Property(x => x.Category).HasMaxLength(40);
        });
        modelBuilder.Entity<SessionItem>(e =>
        {
            e.Property(x => x.Name).HasMaxLength(80);
            e.HasIndex(x => x.SessionId);
            e.HasOne<Session>().WithMany().HasForeignKey(x => x.SessionId).OnDelete(DeleteBehavior.Cascade);
        });
        modelBuilder.Entity<Shift>(e =>
        {
            e.HasIndex(x => x.BranchId).IsUnique()
                .HasFilter("\"ClosedAtUtc\" IS NULL")
                .HasDatabaseName("ux_shift_open_per_branch");
            e.HasIndex(x => new { x.BranchId, x.OpenedAtUtc });
            e.HasOne<Branch>().WithMany().HasForeignKey(x => x.BranchId).OnDelete(DeleteBehavior.Restrict);
        });
        modelBuilder.Entity<DrawerEntryRow>(e =>
        {
            e.ToTable("DrawerEntries");
            e.Property(x => x.Kind).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.Note).HasMaxLength(200);
            e.HasIndex(x => x.ShiftId);
            e.HasOne<Shift>().WithMany().HasForeignKey(x => x.ShiftId).OnDelete(DeleteBehavior.Cascade);
        });
        modelBuilder.Entity<Payment>(e =>
        {
            e.Property(x => x.Method).HasConversion<string>().HasMaxLength(20);
            e.HasIndex(x => x.ShiftId);
            e.HasIndex(x => x.SessionId);
            e.HasIndex(x => x.SaleId);
            e.HasOne<Session>().WithMany().HasForeignKey(x => x.SessionId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<Sale>().WithMany().HasForeignKey(x => x.SaleId).OnDelete(DeleteBehavior.Restrict);
            e.ToTable(t => t.HasCheckConstraint("ck_payment_one_owner", "(\"SessionId\" IS NULL) <> (\"SaleId\" IS NULL)"));
        });
        modelBuilder.Entity<Sale>(e =>
        {
            e.Property(x => x.Id).ValueGeneratedNever();
            e.HasIndex(x => new { x.BranchId, x.CreatedAtUtc });
            e.HasOne<Branch>().WithMany().HasForeignKey(x => x.BranchId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<Shift>().WithMany().HasForeignKey(x => x.ShiftId).OnDelete(DeleteBehavior.Restrict);
            e.HasMany(x => x.Lines).WithOne().HasForeignKey(x => x.SaleId).OnDelete(DeleteBehavior.Cascade);
        });
        modelBuilder.Entity<SaleLine>(e =>
        {
            e.Property(x => x.Name).HasMaxLength(80);
            e.HasIndex(x => x.SaleId);
        });
        modelBuilder.Entity<Order>(e =>
        {
            e.Property(x => x.Id).ValueGeneratedNever();
            e.Property(x => x.Version).IsRowVersion();
            e.Property(x => x.Status).HasConversion<string>().HasMaxLength(20);
            e.Property(x => x.Note).HasMaxLength(140);
            e.Property(x => x.RejectReason).HasMaxLength(40);
            e.Property(x => x.RejectNote).HasMaxLength(200);
            e.HasIndex(x => new { x.SessionId, x.Status });
            e.HasIndex(x => new { x.BranchId, x.Status });
            e.HasOne<Branch>().WithMany().HasForeignKey(x => x.BranchId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<Device>().WithMany().HasForeignKey(x => x.DeviceId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<Session>().WithMany().HasForeignKey(x => x.SessionId).OnDelete(DeleteBehavior.Restrict);
            e.HasMany(x => x.Lines).WithOne().HasForeignKey(x => x.OrderId).OnDelete(DeleteBehavior.Cascade);
        });
        modelBuilder.Entity<OrderLine>(e =>
        {
            e.Property(x => x.Name).HasMaxLength(80);
            e.HasIndex(x => x.OrderId);
        });
        modelBuilder.Entity<ItemRemoval>(e =>
        {
            e.Property(x => x.Name).HasMaxLength(80);
            e.HasIndex(x => x.AtUtc);
            e.HasOne<Session>().WithMany().HasForeignKey(x => x.SessionId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<Device>().WithMany().HasForeignKey(x => x.DeviceId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<AppUser>().WithMany().HasForeignKey(x => x.RemovedByUserId).OnDelete(DeleteBehavior.Restrict);
        });
        modelBuilder.Entity<AttendanceRecord>(e =>
        {
            e.ToTable("Attendance");
            e.Property(x => x.Status).HasConversion<string>().HasMaxLength(20);
            e.HasIndex(x => new { x.UserId, x.Date }).IsUnique();
            e.HasOne<AppUser>().WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Restrict);
        });
        modelBuilder.Entity<Advance>(e =>
        {
            e.Property(x => x.Note).HasMaxLength(200);
            e.HasIndex(x => new { x.UserId, x.Date });
            e.HasOne<AppUser>().WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Restrict);
        });
        modelBuilder.Entity<TillCommandLog>(e =>
        {
            e.ToTable("TillCommands");
            e.Property(x => x.Id).ValueGeneratedNever();
            e.Property(x => x.Type).HasMaxLength(20);
            e.Property(x => x.Outcome).HasMaxLength(20);
            e.Property(x => x.Code).HasMaxLength(30);
            e.Property(x => x.Detail).HasMaxLength(200);
            e.Property(x => x.Flags).HasMaxLength(200);
            e.HasIndex(x => new { x.BranchId, x.AtUtc });
            e.HasOne<Branch>().WithMany().HasForeignKey(x => x.BranchId).OnDelete(DeleteBehavior.Restrict);
        });
        modelBuilder.Entity<RefreshToken>(e =>
        {
            e.Property(x => x.TokenHash).HasMaxLength(64);
            e.HasIndex(x => x.TokenHash).IsUnique();
            e.HasIndex(x => x.FamilyId);
        });

        foreach (var type in modelBuilder.Model.GetEntityTypes()
                     .Where(t => typeof(TenantEntity).IsAssignableFrom(t.ClrType) && t.BaseType is null))
        {
            typeof(AppDbContext)
                .GetMethod(nameof(ApplyTenantFilter), System.Reflection.BindingFlags.NonPublic | System.Reflection.BindingFlags.Instance)!
                .MakeGenericMethod(type.ClrType)
                .Invoke(this, [modelBuilder]);
        }
    }

    private void ApplyTenantFilter<T>(ModelBuilder modelBuilder) where T : TenantEntity
    {
        modelBuilder.Entity<T>().HasIndex(e => e.ShopId);
        modelBuilder.Entity<T>().HasQueryFilter(e => e.ShopId == CurrentShopId);
    }

    public override int SaveChanges(bool acceptAllChangesOnSuccess)
    {
        StampTenant();
        return base.SaveChanges(acceptAllChangesOnSuccess);
    }

    public override Task<int> SaveChangesAsync(bool acceptAllChangesOnSuccess, CancellationToken cancellationToken = default)
    {
        StampTenant();
        return base.SaveChangesAsync(acceptAllChangesOnSuccess, cancellationToken);
    }

    private void StampTenant()
    {
        foreach (var entry in ChangeTracker.Entries<TenantEntity>())
        {
            if (entry.State is not (EntityState.Added or EntityState.Modified)) continue;

            var current = tenant.ShopId;
            var entity = entry.Entity;

            if (entity.ShopId == Guid.Empty)
            {
                entity.ShopId = current
                    ?? throw new InvalidOperationException($"Cannot save {entry.Metadata.ClrType.Name} without a shop.");
            }
            else if (current is { } shop && entity.ShopId != shop)
            {
                throw new InvalidOperationException($"{entry.Metadata.ClrType.Name} belongs to another shop.");
            }
        }
    }
}
