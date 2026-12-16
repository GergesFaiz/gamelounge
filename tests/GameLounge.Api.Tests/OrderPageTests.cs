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

    // The page has no JS test harness; these pin two behaviours of the served script (the e2e run covers the rest).
    private async Task<string> ScriptAsync() => await factory.CreateClient().GetStringAsync("/order/app.js");

    private static string Between(string text, string from, string to)
    {
        var start = text.IndexOf(from, StringComparison.Ordinal);
        Assert.True(start >= 0, $"'{from}' not found");
        var end = text.IndexOf(to, start, StringComparison.Ordinal);
        Assert.True(end > start, $"'{to}' not found after '{from}'");
        return text[start..end];
    }

    [Fact]
    public async Task Order_page_api_turns_a_rejected_body_read_into_status_zero()
    {
        var api = Between(await ScriptAsync(), "function api(", "function orderPath(");

        Assert.Contains(".catch(function () { return { status: 0, data: null }; })", api);
    }

    [Fact]
    public async Task Order_page_poll_stops_and_shows_invalid_on_404()
    {
        var poll = Between(await ScriptAsync(), "function poll()", "function cancelOrder(");

        var notFound = Between(poll, "r.status === 404", "} else if");
        Assert.Contains("clearTimeout(pollTimer)", notFound);
        Assert.Contains("renderInvalid()", notFound);
    }
}
