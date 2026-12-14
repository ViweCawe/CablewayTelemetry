using CablewayTelemetry.Dashboard.Components;
using CablewayTelemetry.Dashboard.Services;
using CablewayTelemetry.DataLibrary.Data;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddRazorComponents().AddInteractiveServerComponents();
builder.Services.AddOptions<DashboardOptions>()
    .BindConfiguration("Dashboard")
    .Validate(options => DashboardOptions.IsFeedName(options.TopFeedName)
        && DashboardOptions.IsFeedName(options.LowerFeedName)
        && !string.Equals(options.TopFeedName.Trim(), options.LowerFeedName.Trim(), StringComparison.OrdinalIgnoreCase),
        "Configure two distinct feed names, each with 1 to 80 characters.")
    .Validate(options => options.PairingWindowSeconds is >= 1 and <= 180,
        "Set the pairing window to 1–180 seconds.")
    .ValidateOnStart();

builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddSingleton(new DashboardData(builder.Configuration.GetConnectionString("CablewayTelemetry")));
builder.Services.AddSingleton<DashboardState>();
builder.Services.AddHostedService<DashboardMonitor>();

var app = builder.Build();

app.UseAntiforgery();
app.MapStaticAssets();
app.MapRazorComponents<App>().AddInteractiveServerRenderMode();

app.Run();
