namespace GameLounge.Domain.Payroll;

public sealed record PayrollSummary(decimal DailyRate, decimal AbsenceDeduction, decimal AdvancesTotal, decimal Remaining);

public static class PayrollCalculator
{
    public const int DaysPerMonth = 30;

    /// <summary>Daily rate = salary / 30 (rounded to piasters); remaining = salary − absences − advances, never below zero.</summary>
    public static PayrollSummary Summarize(decimal monthlySalary, int absentDays, decimal advancesTotal)
    {
        ArgumentOutOfRangeException.ThrowIfNegative(monthlySalary);
        ArgumentOutOfRangeException.ThrowIfNegative(absentDays);
        ArgumentOutOfRangeException.ThrowIfNegative(advancesTotal);

        var daily = Math.Round(monthlySalary / DaysPerMonth, 2, MidpointRounding.AwayFromZero);
        var deduction = Math.Min(monthlySalary, daily * absentDays);
        var remaining = Math.Max(0m, monthlySalary - deduction - advancesTotal);
        return new PayrollSummary(daily, deduction, advancesTotal, remaining);
    }
}
