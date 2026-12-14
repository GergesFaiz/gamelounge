using System.Net;
using GameLounge.Api.Tests.Support;

namespace GameLounge.Api.Tests;

public class OrderPageTests(ApiFactory factory) : IClassFixture<ApiFactory>
{
    private const string Csp =
        "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self'; " +
        "frame-ancestors 'none'; base-uri 'none'; form-action 'none'";

    private static void AssertPageHeaders(HttpResponseMessage r)
    {
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        Assert.Equal([Csp], r.Headers.GetValues("Content-Security-Policy"));
        Assert.Equal("no-cache", r.Headers.CacheControl?.ToString());
    }

    [Theory]
    [InlineData("abc")]
    [InlineData("not-a-real-code_123")]
    public async Task Order_page_served_for_any_code_with_csp(string code)
    {
        var r = await factory.CreateClient().GetAsync($"/o/{code}");

        AssertPageHeaders(r);
        Assert.Equal("text/html", r.Content.Headers.ContentType?.MediaType);
        var html = await r.Content.ReadAsStringAsync();
        Assert.Contains("/order/app.js", html);
        Assert.Contains("/order/app.css", html);
        Assert.DoesNotContain("<style", html);
        Assert.DoesNotContain("onclick", html);
    }

    [Theory]
    [InlineData("/order/app.js", "text/javascript")]
    [InlineData("/order/app.css", "text/css")]
    [InlineData("/order/strings.json", "application/json")]
    [InlineData("/order/font.woff2", "font/woff2")]
    public async Task Order_page_assets_served(string path, string mediaType)
    {
        var r = await factory.CreateClient().GetAsync(path);

        AssertPageHeaders(r);
        Assert.Equal(mediaType, r.Content.Headers.ContentType?.MediaType);
        Assert.NotEmpty(await r.Content.ReadAsByteArrayAsync());
    }
}
