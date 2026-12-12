namespace GameLounge.Domain.Drawer;

public enum PaymentMethod
{
    Cash,
    InstaPay,
    Wallet,
}

public enum DrawerEntryKind
{
    CashPayment,
    Expense,
    StaffAdvance,
}

/// <summary>A cash movement. Amount is always positive; the kind decides whether it adds or subtracts.</summary>
public sealed record DrawerEntry(DrawerEntryKind Kind, decimal Amount);

public static class DrawerCalculator
{
    public static decimal ExpectedCash(decimal openingCash, IEnumerable<DrawerEntry> entries)
    {
        var total = openingCash;
        foreach (var e in entries)
        {
            ArgumentOutOfRangeException.ThrowIfNegative(e.Amount);
            total += e.Kind == DrawerEntryKind.CashPayment ? e.Amount : -e.Amount;
        }
        return total;
    }
}
