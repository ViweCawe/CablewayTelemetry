using CablewayTelemetry.DataLibrary.Data;
using CablewayTelemetry.DataLibrary.Models;
using Microsoft.Extensions.Options;

namespace CablewayTelemetry.Dashboard.Services;

public sealed class DashboardQuery(DashboardData repository, IOptions<DashboardOptions> settings, TimeProvider clock,
    ControlRoomCsvData controlRoomData, ControlRoomMonitor controlRoomMonitor, IOptions<ControlRoomCsvOptions> csvOptions)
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
        var byHour = departures.ToLookup(cycle => cycle.AtLocal.Hour);
        var hours = Enumerable.Range(0, 24).Select(hour => new HourlyTrips(
            hour, byHour[hour].Count(cycle => cycle.Up.BayNumber == 1),
            byHour[hour].Count(cycle => cycle.Up.BayNumber == 2)))
            .ToArray();

        ControlRoomSummary? controlRoom = null;
        if (controlRoomMonitor.Enabled)
        {
            var dockOptions = csvOptions.Value;
            var observed = await controlRoomData.ReadAsync(from, to,
                dockOptions.TopDockFirstBandMinMetres, dockOptions.LowerDockMaxMetres,
                dockOptions.StartDate.ToDateTime(TimeOnly.MinValue), cancellationToken);
            controlRoom = new ControlRoomSummary(controlRoomMonitor.Status, observed.Hours, observed.LatestDock);
        }

        return new DashboardSnapshot(from, isLive ? NowLocal.Hour : 23, rows.Stations, rows.Events, hours, departures, controlRoom);
    }

    private static DashboardDepartureRow[] ForDirection(
        IEnumerable<DashboardDepartureRow> departures, bool goingDown) =>
        departures.Where(row => (row.BayNumber == 3) == goingDown)
            .OrderBy(row => row.EndedAtLocal)
            .ThenBy(row => row.TripId)
            .ToArray();
}
