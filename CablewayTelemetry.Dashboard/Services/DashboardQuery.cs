using CablewayTelemetry.DataLibrary.Data;
using CablewayTelemetry.DataLibrary.Models;
using Microsoft.Extensions.Options;

namespace CablewayTelemetry.Dashboard.Services;

public sealed class DashboardQuery(DashboardData repository, IOptions<DashboardOptions> settings, TimeProvider clock)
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
        var departures = CablewayTrips.Pair(top, lower, window)
            .Where(cycle => cycle.AtLocal >= from && cycle.AtLocal < to)
            .OrderBy(cycle => cycle.AtLocal)
            .ToArray();
        var byHour = departures.ToLookup(cycle => cycle.AtLocal.Hour);
        var directionalByHour = rows.Departures
            .Where(report => report.EndedAtLocal >= from && report.EndedAtLocal < to)
            .ToLookup(report => report.EndedAtLocal.Hour);
        var hours = Enumerable.Range(0, 24).Select(hour => new HourlyTrips(
            hour, byHour[hour].Count(), byHour[hour].Count(cycle => !cycle.BothCabinsReported),
            directionalByHour[hour].Count(report => report.BayNumber is 1 or 2),
            directionalByHour[hour].Count(report => report.BayNumber == 3)))
            .ToArray();

        return new DashboardSnapshot(from, isLive ? NowLocal.Hour : 23, rows.Stations, rows.Events, hours, departures);
    }

    private static DashboardDepartureRow[] ForDirection(
        IEnumerable<DashboardDepartureRow> departures, bool goingDown) =>
        departures.Where(row => (row.BayNumber == 3) == goingDown)
            .OrderBy(row => row.EndedAtLocal)
            .ThenBy(row => row.TripId)
            .ToArray();
}
