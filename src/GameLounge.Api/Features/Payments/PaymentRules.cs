using GameLounge.Api.Data;
using GameLounge.Api.Data.Entities;
using GameLounge.Api.Http;
using GameLounge.Domain.Drawer;

namespace GameLounge.Api.Features.Payments;

public sealed record PaymentLine(string Method, decimal Amount);

/// <summary>What a valid set of payment lines means for a bill. <c>NetCash</c> is the cash kept after change.</summary>
public sealed record PaymentOutcome(IReadOnlyList<(PaymentMethod Method, decimal Amount)> Lines, decimal Paid, decimal Change, decimal NetCash);

/// <summary>Payment rules shared by session checkout and counter sales.</summary>
public static class PaymentRules
{
    /// <summary>Validates <paramref name="payments"/> against <paramref name="total"/>; null and <paramref name="error"/> when invalid.</summary>
    public static PaymentOutcome? Evaluate(PaymentLine[]? payments, decimal total, out IResult? error)
    {
        error = null;
        var lines = new List<(PaymentMethod Method, decimal Amount)>();
        foreach (var p in payments ?? [])
        {
            if (!Enum.TryParse<PaymentMethod>(p.Method, ignoreCase: true, out var method) || !Enum.IsDefined(method))
            {
                error = ApiResults.Invalid("payments", $"Unknown payment method '{p.Method}'.");
                return null;
            }
            if (p.Amount <= 0)
            {
                error = ApiResults.Invalid("payments", "Each payment must be more than zero.");
                return null;
            }
            lines.Add((method, p.Amount));
        }

        var nonCash = lines.Where(l => l.Method != PaymentMethod.Cash).Sum(l => l.Amount);
        var cash = lines.Where(l => l.Method == PaymentMethod.Cash).Sum(l => l.Amount);
        if (nonCash > total)
        {
            error = ApiResults.Invalid("payments", "Non-cash payments cannot exceed the total.");
            return null;
        }
        if (nonCash + cash < total)
        {
            error = ApiResults.Invalid("payments", "Paid amount is less than the total.");
            return null;
        }

        var change = nonCash + cash - total;
        return new PaymentOutcome(lines, nonCash + cash, change, cash - change);
    }

    /// <summary>Adds one payment row per method (cash net of change); exactly one of session or sale owns them.</summary>
    public static void AddPayments(AppDbContext db, PaymentOutcome outcome, Guid shiftId, DateTimeOffset now, Guid? sessionId = null, Guid? saleId = null)
    {
        foreach (var g in outcome.Lines.GroupBy(l => l.Method))
        {
            var amount = g.Key == PaymentMethod.Cash ? outcome.NetCash : g.Sum(l => l.Amount);
            if (amount > 0)
                db.Payments.Add(new Payment { SessionId = sessionId, SaleId = saleId, ShiftId = shiftId, Method = g.Key, Amount = amount, CreatedAtUtc = now });
        }
    }
}
