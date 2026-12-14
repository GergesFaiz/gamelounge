namespace GameLounge.Api.Http;

/// <summary>Shared ProblemDetails shapes so every endpoint answers errors the same way.</summary>
public static class ApiResults
{
    public static IResult Invalid(string field, string message) =>
        Results.ValidationProblem(new Dictionary<string, string[]> { [field] = [message] }, statusCode: 422);

    public static IResult Conflict(string detail) => Results.Problem(detail, statusCode: 409, title: "Conflict");

    /// <summary>A 409 the client must branch on: <c>extensions.code</c> names the case.</summary>
    public static IResult ConflictCode(string code, string detail) =>
        Results.Problem(detail, statusCode: 409, title: "Conflict", extensions: new Dictionary<string, object?> { ["code"] = code });

    public static IResult NotFound() => Results.Problem(statusCode: 404, title: "Not found");
}
