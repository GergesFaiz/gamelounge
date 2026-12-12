namespace GameLounge.Api.Data.Entities;

public class Shop
{
    public Guid Id { get; set; } = Guid.NewGuid();
    public required string Name { get; set; }
    public string TimeZoneId { get; set; } = "Africa/Cairo";
}
