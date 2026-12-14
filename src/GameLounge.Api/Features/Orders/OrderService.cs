using GameLounge.Api.Data.Entities;

namespace GameLounge.Api.Features.Orders;

public sealed record OrderLineDto(Guid ProductId, string Name, decimal UnitPrice, int Quantity);

/// <summary>An order as staff see it: what the tills receive by push and what the order list returns.</summary>
public sealed record OrderDto(
    Guid Id, Guid DeviceId, string DeviceName, Guid SessionId, string Status, string? Note, string? RejectReason, string? RejectNote,
    decimal Total, DateTimeOffset CreatedAtUtc, DateTimeOffset? DecidedAtUtc, OrderLineDto[] Lines);

public static class OrderService
{
    public static OrderDto ToDto(Order o, string deviceName) => new(
        o.Id, o.DeviceId, deviceName, o.SessionId, o.Status.ToString(), o.Note, o.RejectReason, o.RejectNote,
        Total(o), o.CreatedAtUtc, o.DecidedAtUtc,
        o.Lines.OrderBy(l => l.Name, StringComparer.Ordinal).ThenBy(l => l.UnitPrice)
            .Select(l => new OrderLineDto(l.ProductId, l.Name, l.UnitPrice, l.Quantity)).ToArray());

    public static decimal Total(Order o) => o.Lines.Sum(l => l.UnitPrice * l.Quantity);
}
