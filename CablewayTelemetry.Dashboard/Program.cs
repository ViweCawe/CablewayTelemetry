using CablewayTelemetry.Dashboard.Components;
using CablewayTelemetry.Dashboard.Services;
using CablewayTelemetry.DataLibrary.Data;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddRazorComponents().AddInteractiveServerComponents();
builder.Services.AddMemoryCache();
builder.Services.AddOptions<DashboardOptions>()
    .BindConfiguration("Dashboard")
    .Validate(options => options.HasValidFeedNames(),
        "Configure one distinct scale feed for each of Bay 1, Bay 2, and Bay 3.")
    .Validate(options => options.PairingWindowSeconds is >= 1 and <= 180,
        "Set the pairing window to 1–180 seconds.")
    .ValidateOnStart();

builder.Services.AddSingleton(TimeProvider.System);
builder.Services.AddSingleton(new DashboardData(builder.Configuration.GetConnectionString("CablewayTelemetry")));
builder.Services.AddOptions<ControlRoomCsvOptions>()
    .BindConfiguration("ControlRoomCsv")
    .Validate(options => options.PollIntervalSeconds is >= 5 and <= 300,
        "Set the control-room CSV polling interval to 5–300 seconds.")
    .Validate(options => options.TopDockFirstBandMinMetres is >= 1190m and <= 1199m
        && options.LowerDockMaxMetres is > 0m and <= 10m && !string.IsNullOrWhiteSpace(options.TimestampColumn),
        "Check the control-room CSV timestamp column and docking bands.")
    .ValidateOnStart();
builder.Services.AddSingleton(new ControlRoomCsvData(builder.Configuration.GetConnectionString("CablewayTelemetry")));
builder.Services.AddSingleton<ControlRoomMonitor>();
builder.Services.AddHostedService(services => services.GetRequiredService<ControlRoomMonitor>());
builder.Services.AddSingleton<DashboardState>();
builder.Services.AddSingleton<DashboardQuery>();
builder.Services.AddHostedService<DashboardMonitor>();

var app = builder.Build();

app.UseAntiforgery();
app.MapStaticAssets();
app.MapRazorComponents<App>().AddInteractiveServerRenderMode();

app.Run();
