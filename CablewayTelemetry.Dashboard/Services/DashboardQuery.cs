using CablewayTelemetry.DataLibrary.Data;
using CablewayTelemetry.DataLibrary.Models;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Caching.Memory;
using Microsoft.Extensions.Options;

namespace CablewayTelemetry.Dashboard.Services;

public sealed class DashboardQuery(DashboardData repository, IOptions<DashboardOptions> settings, TimeProvider clock,
    ControlRoomCsvData controlRoomData, ControlRoomMonitor controlRoomMonitor, IOptions<ControlRoomCsvOptions> csvOptions,
    ILogger<DashboardQuery> logger, IMemoryCache cache)
{
    public DateTime NowLocal => clock.GetUtcNow().ToOffset(TimeSpan.FromHours(2)).DateTime;
    public DateOnly Today => DateOnly.FromDateTime(NowLocal);
    public bool IsConfigured => repository.IsConfigured;

    public async Task<DashboardSnapshot> LoadAsync(DateOnly day, bool isLive, CancellationToken cancellationToken)
    {
        var options = settings.Value;
        var from = day.ToDateTime(TimeOnly.MinValue);
        var to = from.AddDays(1);
        var window = TimeSpan.FromSeconds(options.PairingWindowSeconds);

        // Include neighbouring departures so a pair can cross midnight.
        var rows = await repository.ReadAsync(options.Bay1FeedName.Trim(), options.Bay2FeedName.Trim(),
            options.Bay3FeedName.Trim(), from - window, to + window, from, isLive, cancellationToken);

        var top = ForDirection(rows.Departures, goingDown: true);
        var lower = ForDirection(rows.Departures, goingDown: false);
        var departures = CablewayTrips.ResolveLoads(top, lower, window)
            .Where(cycle => cycle.AtLocal >= from && cycle.AtLocal < to)
            .OrderBy(cycle => cycle.AtLocal)
            .ToArray();
        var scaleRefreshes = rows.Departures.Where(row => row.EndedAtLocal >= from && row.EndedAtLocal < to).ToArray();
        ControlRoomSummary? controlRoom = null;
        if (controlRoomMonitor.Enabled)
        {
            var dockOptions = csvOptions.Value;
            try
            {
                var observed = await controlRoomData.ReadAsync(from, to,
                    dockOptions.TopDockFirstBandMinMetres, dockOptions.LowerDockMaxMetres,
                    dockOptions.StartDate.ToDateTime(TimeOnly.MinValue), cancellationToken);
                var arrivals = await ReadPassengerArrivalsAsync(day, rows.Stations, dockOptions, cancellationToken);
                controlRoom = new ControlRoomSummary(controlRoomMonitor.Status, observed.Hours, observed.LatestDock, arrivals);
            }
            catch (SqlException ex) when (!cancellationToken.IsCancellationRequested)
            {
                logger.LogDebug(ex, "The control-room trip query failed for {Day}.", day);
            }
        }

        return new DashboardSnapshot(from, rows.Stations, rows.Events, departures, scaleRefreshes, controlRoom,
            ControlRoomUnavailable: controlRoomMonitor.Enabled && controlRoom is null);
    }

    private async Task<IReadOnlyList<PassengerArrival>?> ReadPassengerArrivalsAsync(DateOnly day,
        IReadOnlyList<DashboardStationRow> stations, ControlRoomCsvOptions options, CancellationToken cancellationToken)
    {
        int? FeedId(int number) => stations.FirstOrDefault(station => station.BayNumber == number)?.FeedId;
        var key = (Day: day, Bay1: FeedId(1), Bay2: FeedId(2), Bay3: FeedId(3));
        return await cache.GetOrCreateAsync<IReadOnlyList<PassengerArrival>?>(key, async entry =>
        {
            entry.AbsoluteExpirationRelativeToNow = TimeSpan.FromSeconds(30);
            var from = day.ToDateTime(TimeOnly.MinValue);
            try
            {
                return await controlRoomData.ReadPassengerArrivalsAsync(from, from.AddDays(1),
                    options.TopDockFirstBandMinMetres, options.LowerDockMaxMetres,
                    options.StartDate.ToDateTime(TimeOnly.MinValue), key.Bay1, key.Bay2, key.Bay3, cancellationToken);
            }
            catch (SqlException ex) when (!cancellationToken.IsCancellationRequested)
            {
                logger.LogDebug(ex, "The passenger flow query failed for {Day}.", day);
                return null;
            }
        });
    }

    private static DashboardDepartureRow[] ForDirection(
        IEnumerable<DashboardDepartureRow> departures, bool goingDown) =>
        departures.Where(row => (row.BayNumber == 3) == goingDown)
            .OrderBy(row => row.EndedAtLocal)
            .ThenBy(row => row.TripId)
            .ToArray();
}
