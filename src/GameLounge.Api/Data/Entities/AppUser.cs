namespace GameLounge.Api.Data.Entities;

public enum Role
{
    Owner,
    Manager,
    Cashier,
}

public class AppUser : TenantEntity
{
    public required string Name { get; set; }
    public required string Phone { get; set; }
    public string PasswordHash { get; set; } = "";
    public Role Role { get; set; }
    public decimal MonthlySalary { get; set; }
    public bool IsActive { get; set; } = true;
}
