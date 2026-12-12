namespace GameLounge.Api.Http;

/// <summary>Response metadata for the OpenAPI contract (handlers return IResult, so types are declared here).</summary>
public static class OpenApiDocs
{
    public static RouteHandlerBuilder Returns<T>(this RouteHandlerBuilder b, int status = StatusCodes.Status200OK, bool authenticated = true) =>
        b.Produces<T>(status).WithErrors(authenticated);

    public static RouteHandlerBuilder ReturnsNoContent(this RouteHandlerBuilder b, bool authenticated = true) =>
        b.Produces(StatusCodes.Status204NoContent).WithErrors(authenticated);

    /// <summary>The error shapes every endpoint may answer with: ProblemDetails for 404/409, ValidationProblem for 422.</summary>
    private static RouteHandlerBuilder WithErrors(this RouteHandlerBuilder b, bool authenticated)
    {
        b.ProducesValidationProblem(StatusCodes.Status422UnprocessableEntity)
            .ProducesProblem(StatusCodes.Status404NotFound)
            .ProducesProblem(StatusCodes.Status409Conflict);
        if (authenticated) b.Produces(StatusCodes.Status401Unauthorized).Produces(StatusCodes.Status403Forbidden);
        return b;
    }
}
