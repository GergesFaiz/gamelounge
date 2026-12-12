using GameLounge.Domain.Payroll;

namespace GameLounge.Domain.Tests;

public class PayrollCalculatorTests
{
    [Fact]
    public void Salary_3000_two_absences_advance_500_remaining_2300()
    {
        var s = PayrollCalculator.Summarize(3000m, absentDays: 2, advancesTotal: 500m);

        Assert.Equal(100m, s.DailyRate);
        Assert.Equal(200m, s.AbsenceDeduction);
        Assert.Equal(500m, s.AdvancesTotal);
        Assert.Equal(2300m, s.Remaining);
    }

    [Fact]
    public void Remaining_never_below_zero()
    {
        Assert.Equal(0m, PayrollCalculator.Summarize(3000m, 10, 5000m).Remaining);
    }

    [Fact]
    public void Daily_rate_is_rounded_to_piasters()
    {
        Assert.Equal(33.33m, PayrollCalculator.Summarize(1000m, 0, 0m).DailyRate);
    }
}
