using System.Text.Json;
using System.Text.Json.Nodes;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

/// <summary>
/// The committed contract is what the Flutter client is checked against. When an API change is intended,
/// regenerate it with <c>UPDATE_CONTRACT=1 dotnet test --filter OpenApiContractTests</c> and review the diff.
/// </summary>
public class OpenApiContractTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private static readonly JsonSerializerOptions Indented = new() { WriteIndented = true };

    private static string ContractPath()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir is not null && !File.Exists(Path.Combine(dir.FullName, "GameLounge.sln"))) dir = dir.Parent;
        return Path.Combine(dir?.FullName ?? throw new InvalidOperationException("Repo root not found."), "contracts", "openapi.v1.json");
    }

    /// <summary>Drops host-dependent parts so the snapshot is stable across machines.</summary>
    private static string Normalize(string json)
    {
        var node = JsonNode.Parse(json)!.AsObject();
        node.Remove("servers");
        return node.ToJsonString(Indented).ReplaceLineEndings("\n") + "\n";
    }

    [Fact]
    public async Task Generated_openapi_matches_committed_contract()
    {
        var generated = Normalize(await factory.CreateClient().GetStringAsync("/openapi/v1.json"));
        var path = ContractPath();

        if (Environment.GetEnvironmentVariable("UPDATE_CONTRACT") == "1")
            await File.WriteAllTextAsync(path, generated);

        Assert.True(File.Exists(path), $"Missing {path}; run with UPDATE_CONTRACT=1 to create it.");
        Assert.Equal(await File.ReadAllTextAsync(path), generated);
    }

    [Fact]
    public async Task Contract_lists_every_public_route()
    {
        var doc = JsonNode.Parse(await factory.CreateClient().GetStringAsync("/openapi/v1.json"))!;
        var paths = doc["paths"]!.AsObject().Select(p => p.Key).ToHashSet();

        string[] expected =
        [
            "/api/v1/auth/register-shop", "/api/v1/auth/login", "/api/v1/auth/refresh", "/api/v1/auth/logout", "/api/v1/me",
            "/api/v1/branches", "/api/v1/staff", "/api/v1/staff/{id}",
            "/api/v1/devices/{id}/order-code", "/api/v1/branches/{branchId}/order-codes", "/api/v1/branches/{branchId}/qr-ordering", "/api/public/v1/o/{code}/menu", "/api/v1/branches/{branchId}/orders", "/api/v1/orders/{id}/accept", "/api/v1/orders/{id}/reject",
            "/api/v1/branches/{branchId}/devices", "/api/v1/devices/{id}", "/api/v1/devices/{id}/rates",
            "/api/v1/devices/{deviceId}/sessions", "/api/v1/sessions/{id}/bill", "/api/v1/sessions/{id}/pause",
            "/api/v1/sessions/{id}/resume", "/api/v1/sessions/{id}/mode", "/api/v1/sessions/{id}/move",
            "/api/v1/sessions/{id}/checkout", "/api/v1/sessions/{id}/items", "/api/v1/products", "/api/v1/products/{id}", "/api/v1/branches/{branchId}/sales",
            "/api/v1/branches/{branchId}/shifts/open", "/api/v1/branches/{branchId}/shifts/current",
            "/api/v1/shifts/{id}/drawer-entries", "/api/v1/shifts/{id}/close",
            "/api/v1/staff/{id}/attendance", "/api/v1/staff/{id}/advances", "/api/v1/staff/{id}/payroll",
            "/api/v1/reports/revenue", "/api/v1/reports/shifts", "/api/v1/reports/voids", "/api/v1/branches/{branchId}/floor",
            "/api/v1/branches/{branchId}/till", "/api/v1/branches/{branchId}/till/commands", "/api/v1/reports/flags",
        ];
        var missing = expected.Where(p => !paths.Contains(p)).ToList();
        Assert.True(missing.Count == 0, "Missing routes: " + string.Join(", ", missing));
    }

    [Fact]
    public async Task Every_operation_documents_its_success_body_and_errors()
    {
        var doc = JsonNode.Parse(await factory.CreateClient().GetStringAsync("/openapi/v1.json"))!;
        var problems = new List<string>();
        foreach (var (path, item) in doc["paths"]!.AsObject())
        foreach (var (method, op) in item!.AsObject())
        {
            var responses = op!["responses"]!.AsObject();
            var success = responses.Where(r => r.Key.StartsWith('2')).ToList();
            if (success.Count == 0) problems.Add($"{method} {path}: no 2xx response");
            else if (success.All(r => r.Key != "204" && r.Value?["content"] is null)) problems.Add($"{method} {path}: 2xx without a body schema");
            if (!path.StartsWith("/api/public/") && path != "/api/v1/auth/login" && path != "/api/v1/auth/register-shop" && path != "/api/v1/auth/refresh"
                && !responses.ContainsKey("401")) problems.Add($"{method} {path}: 401 not documented");
        }
        Assert.True(problems.Count == 0, string.Join("\n", problems));
    }
}
