namespace GameLounge.Api.Data.Entities;

public class Branch : TenantEntity
{
    public required string Name { get; set; }
    public bool QrOrderingPaused { get; set; }
}
