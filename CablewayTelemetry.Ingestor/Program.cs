using CablewayTelemetry.DataLibrary.Data;
using CablewayTelemetry.Ingestor;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Hosting;

string? connectionString;
string[] feedNames;

if (args.Contains("--all", StringComparer.OrdinalIgnoreCase))
{
    // Use the same connection string and feed overrides as the dashboard.
    var configuration = Host.CreateApplicationBuilder().Configuration;
    connectionString = configuration.GetConnectionString("CablewayTelemetry");
    if (string.IsNullOrWhiteSpace(connectionString))
    {
        Console.Error.WriteLine("Set ConnectionStrings:CablewayTelemetry in the Dashboard user secrets before starting all bays.");
        return 1;
    }

    feedNames =
    [
        configuration["Dashboard:Bay1FeedName"]?.Trim() ?? "Bay 1",
        configuration["Dashboard:Bay2FeedName"]?.Trim() ?? "Bay 2",
        configuration["Dashboard:Bay3FeedName"]?.Trim() ?? "Bay 3: TS"
    ];
}
else
{
    Console.Write("Enter the SQL Server name you use in SSMS: ");
    var server = Console.ReadLine()?.Trim();
    if (string.IsNullOrWhiteSpace(server))
    {
        Console.Error.WriteLine("A SQL Server name is required.");
        return 1;
    }

    connectionString = new SqlConnectionStringBuilder
    {
        DataSource = server,
        InitialCatalog = "CablewayTelemetaryDev",
        IntegratedSecurity = true
    }.ConnectionString;

    Console.Write("Feed name, for example Bay 1: ");
    feedNames = [Console.ReadLine()?.Trim() ?? ""];
}

if (feedNames.Any(name => name.Length is < 1 or > 80) ||
    feedNames.Distinct(StringComparer.OrdinalIgnoreCase).Count() != feedNames.Length)
{
    Console.Error.WriteLine("Each feed needs a distinct name of 1–80 characters.");
    return 1;
}

using var stop = new CancellationTokenSource();
ConsoleCancelEventHandler stopHandler = (_, eventArgs) =>
{
    eventArgs.Cancel = true;
    stop.Cancel();
};
Console.CancelKeyPress += stopHandler;

try
{
    var collector = new ScaleCollector(new ScaleRawFrameData(connectionString));
    Console.WriteLine($"Collecting {string.Join(", ", feedNames)}. Press Ctrl+C to stop.");
    await Task.WhenAll(feedNames.Select(feed => collector.RunAsync(feed, stop.Token)));
}
catch (OperationCanceledException) when (stop.IsCancellationRequested)
{
    Console.WriteLine("Collector stopped.");
}
finally
{
    Console.CancelKeyPress -= stopHandler;
}

return 0;
