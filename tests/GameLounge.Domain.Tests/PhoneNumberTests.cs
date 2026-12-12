using GameLounge.Domain.Phone;

namespace GameLounge.Domain.Tests;

public class PhoneNumberTests
{
    [Theory]
    [InlineData("01012345678")]
    [InlineData("+201012345678")]
    [InlineData("201012345678")]
    [InlineData("٠١٠١٢٣٤٥٦٧٨")]
    [InlineData("010-1234 5678")]
    [InlineData("۰۱۰۱۲۳۴۵۶۷۸")]
    [InlineData("00201012345678")]
    public void Normalize_accepts_egyptian_mobile_forms(string input)
    {
        Assert.Equal("+201012345678", PhoneNumber.Normalize(input));
    }

    [Theory]
    [InlineData("123")]
    [InlineData("+441234567890")]
    [InlineData("01312345678")]
    [InlineData("")]
    [InlineData("010123456789")]
    public void Normalize_rejects_non_egyptian_mobile(string input)
    {
        Assert.Throws<FormatException>(() => PhoneNumber.Normalize(input));
    }
}
