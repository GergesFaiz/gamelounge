using System.Text;
using System.Text.RegularExpressions;

namespace GameLounge.Domain.Phone;

public static partial class PhoneNumber
{
    /// <summary>
    /// Normalizes an Egyptian mobile number to E.164 (<c>+201XXXXXXXXX</c>).
    /// Accepts local (<c>01…</c>), international (<c>+20…</c>, <c>0020…</c>, <c>20…</c>) forms,
    /// Arabic-Indic and Persian digits, spaces and dashes.
    /// </summary>
    /// <exception cref="FormatException">The input is not an Egyptian mobile number.</exception>
    public static string Normalize(string input)
    {
        var digits = new StringBuilder();
        var plus = false;
        foreach (var c in input ?? "")
        {
            if (c is ' ' or '-' or '(' or ')') continue;
            if (c == '+' && digits.Length == 0 && !plus) { plus = true; continue; }
            var d = ToAsciiDigit(c) ?? throw new FormatException("Invalid phone number.");
            digits.Append(d);
        }

        var s = digits.ToString();
        if (s.StartsWith("0020")) s = s[4..];
        else if (s.StartsWith("20") && s.Length == 12) s = s[2..];
        else if (plus) throw new FormatException("Only Egyptian numbers are supported.");
        else if (s.StartsWith('0')) s = s[1..];

        if (!NationalMobile().IsMatch(s)) throw new FormatException("Invalid Egyptian mobile number.");
        return "+20" + s;
    }

    private static char? ToAsciiDigit(char c) => c switch
    {
        >= '0' and <= '9' => c,
        >= '٠' and <= '٩' => (char)('0' + (c - '٠')),
        >= '۰' and <= '۹' => (char)('0' + (c - '۰')),
        _ => null,
    };

    [GeneratedRegex(@"^1[0125]\d{8}$")]
    private static partial Regex NationalMobile();
}
