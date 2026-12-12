using GameLounge.Domain.Drawer;

namespace GameLounge.Domain.Tests;

public class DrawerCalculatorTests
{
    [Fact]
    public void Expected_cash_is_opening_plus_cash_minus_expenses_and_advances()
    {
        var entries = new[]
        {
            new DrawerEntry(DrawerEntryKind.CashPayment, 150m),
            new DrawerEntry(DrawerEntryKind.Expense, 50m),
            new DrawerEntry(DrawerEntryKind.StaffAdvance, 100m),
        };

        Assert.Equal(200m, DrawerCalculator.ExpectedCash(200m, entries));
    }

    [Fact]
    public void Expected_cash_with_no_entries_is_opening_cash()
    {
        Assert.Equal(75m, DrawerCalculator.ExpectedCash(75m, []));
    }

    [Fact]
    public void Negative_amount_is_rejected()
    {
        Assert.Throws<ArgumentOutOfRangeException>(() =>
            DrawerCalculator.ExpectedCash(0m, [new DrawerEntry(DrawerEntryKind.Expense, -5m)]));
    }
}
