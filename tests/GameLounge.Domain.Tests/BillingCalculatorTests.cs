using System.Text.Json;
using GameLounge.Domain.Billing;

namespace GameLounge.Domain.Tests;

public class BillingCalculatorTests
{
    private sealed record VectorSegment(string DeviceId, string Mode, decimal RatePerHour, DateTimeOffset StartedAtUtc, DateTimeOffset? EndedAtUtc);
    private sealed record Vector(string Name, DateTimeOffset NowUtc, decimal ExpectedTimeCost, VectorSegment[] Segments);

    private static readonly Vector[] Vectors = JsonSerializer.Deserialize<Vector[]>(
        File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "billing-vectors.json")),
        new JsonSerializerOptions(JsonSerializerDefaults.Web))!;

    public static TheoryData<string> VectorNames()
    {
        var data = new TheoryData<string>();
        foreach (var v in Vectors) data.Add(v.Name);
        return data;
    }

    [Theory]
    [MemberData(nameof(VectorNames))]
    public void TimeCost_matches_vector(string name)
    {
        var v = Vectors.Single(x => x.Name == name);
        var segments = v.Segments
            .Select(s => new Segment(
                DeterministicGuid(s.DeviceId),
                s.Mode == "multi" ? DeviceMode.Multi : DeviceMode.Single,
                s.RatePerHour, s.StartedAtUtc, s.EndedAtUtc))
            .ToList();

        Assert.Equal(v.ExpectedTimeCost, BillingCalculator.TimeCost(segments, v.NowUtc));
    }

    [Fact]
    public void Vectors_file_has_all_named_cases()
    {
        Assert.Equal(9, Vectors.Length);
    }

    private static Guid DeterministicGuid(string s) =>
        new(System.Security.Cryptography.MD5.HashData(System.Text.Encoding.UTF8.GetBytes(s)));
}
