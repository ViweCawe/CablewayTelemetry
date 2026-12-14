using CablewayTelemetry.DataLibrary.Data;
using CablewayTelemetry.DataLibrary.Models;
using Microsoft.Extensions.Options;

namespace CablewayTelemetry.Dashboard.Services;

public sealed class DashboardMonitor(
    DashboardData repository, DashboardState state, IOptions<DashboardOptions> settings,
    TimeProvider clock, ILogger<DashboardMonitor> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!repository.IsConfigured)
        {
            state.Set(new(null, "Set the CablewayTelemetry connection string to load live data."));
            return;
        }

        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(1), clock);
        do
        {
            await RefreshAsync(stoppingToken);
        }
        while (await timer.WaitForNextTickAsync(stoppingToken));
    }

    private async Task RefreshAsync(CancellationToken cancellationToken)
    {
        try
        {
            var options = settings.Value;
            // South African Standard Time is UTC+02:00.
            var nowLocal = clock.GetUtcNow().ToOffset(TimeSpan.FromHours(2)).DateTime;
            var from = nowLocal.Date;
            var to = from.AddDays(1);
            var window = TimeSpan.FromSeconds(options.PairingWindowSeconds);

            // Include neighbouring departures so a pair can cross midnight.
            var rows = await repository.ReadAsync(options.Bay1FeedName.Trim(), options.Bay2FeedName.Trim(),
                options.Bay3FeedName.Trim(), from - window, to + window, cancellationToken);

            var top = ForDirection(rows.Departures, goingDown: true);
            var lower = ForDirection(rows.Departures, goingDown: false);
            var departures = CablewayTrips.Pair(top, lower, window)
                .Where(cycle => cycle.AtLocal >= from && cycle.AtLocal < to)
                .OrderBy(cycle => cycle.AtLocal)
                .ToArray();
            var byHour = departures.ToLookup(cycle => cycle.AtLocal.Hour);
            var hours = Enumerable.Range(0, 24).Select(hour => new HourlyTrips(
                hour, byHour[hour].Count(), byHour[hour].Count(cycle => !cycle.BothCabinsReported)))
                .ToArray();

            state.Set(new(new DashboardSnapshot(from, nowLocal.Hour, rows.Stations, rows.Readings, hours, departures), null));
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            if (state.Current.Message is null)
                logger.LogWarning(ex, "The dashboard database could not be read.");

            state.Set(new(state.Current.Data, "Live data is temporarily unavailable. The dashboard will retry."));
        }
    }

    private static DashboardDepartureRow[] ForDirection(
        IEnumerable<DashboardDepartureRow> departures, bool goingDown) =>
        departures.Where(row => (row.BayNumber == 3) == goingDown)
            .OrderBy(row => row.EndedAtLocal)
            .ThenBy(row => row.TripId)
            .ToArray();
}
