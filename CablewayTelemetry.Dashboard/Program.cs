using CablewayTelemetry.Dashboard.Components;
using CablewayTelemetry.Dashboard.Services;
using CablewayTelemetry.DataLibrary.Data;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddRazorComponents().AddInteractiveServerComponents();
builder.Services.AddOptions<DashboardOptions>()
    .BindConfiguration("Dashboard")
    .Validate(options => options.HasValidFeedNames(),
        "Configure one distinct scale feed for each of Bay 1, Bay 2, and Bay 3.")
    .Validate(options => options.PairingWindowSeconds is >= 1 and <= 180,
        "Set the pairing window to 1–180 seconds.")
    .ValidateOnStart();

builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddSingleton(new DashboardData(builder.Configuration.GetConnectionString("CablewayTelemetry")));
builder.Services.AddSingleton<DashboardState>();
builder.Services.AddSingleton<DashboardQuery>();
builder.Services.AddHostedService<DashboardMonitor>();

var app = builder.Build();

app.UseAntiforgery();
app.MapStaticAssets();
app.MapRazorComponents<App>().AddInteractiveServerRenderMode();

app.Run();
