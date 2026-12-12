using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;

namespace GameLounge.Api.Tests.Support;

/// <summary>
/// Test clients outlive the 15-minute access token when tests advance the fake clock.
/// Like the real apps, on 401 this logs in again once and retries the request.
/// </summary>
public sealed class ReloginHandler(ApiFactory factory, string phone, string accessToken) : DelegatingHandler
{
    private string _token = accessToken;

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
    {
        var body = request.Content is null ? null : await request.Content.ReadAsByteArrayAsync(ct);
        var mediaType = request.Content?.Headers.ContentType;

        var response = await base.SendAsync(WithToken(request, body, mediaType), ct);
        if (response.StatusCode != HttpStatusCode.Unauthorized) return response;

        var login = await factory.CreateClient().PostAsJsonAsync("/api/v1/auth/login",
            new { phone, password = TestClients.Password }, ct);
        if (!login.IsSuccessStatusCode) return response;
        _token = (await login.Content.ReadFromJsonAsync<AuthTokens>(ct))!.AccessToken;

        var retry = new HttpRequestMessage(request.Method, request.RequestUri);
        return await base.SendAsync(WithToken(retry, body, mediaType), ct);
    }

    private HttpRequestMessage WithToken(HttpRequestMessage request, byte[]? body, MediaTypeHeaderValue? mediaType)
    {
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", _token);
        if (body is not null)
        {
            request.Content = new ByteArrayContent(body);
            request.Content.Headers.ContentType = mediaType;
        }
        return request;
    }
}
