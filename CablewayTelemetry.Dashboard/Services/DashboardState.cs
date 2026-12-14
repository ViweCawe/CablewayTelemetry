using CablewayTelemetry.DataLibrary.Models;

namespace CablewayTelemetry.Dashboard.Services;

public sealed record DashboardSnapshot(
    DateTime DayLocal,
    int CurrentHour,
    IReadOnlyList<DashboardStationRow> Stations,
    IReadOnlyList<DashboardReadingRow> Readings,
    IReadOnlyList<HourlyTrips> Hours,
    IReadOnlyList<CablewayDeparture> Departures);

public sealed record DashboardUpdate(DashboardSnapshot? Data, string? Message);

public sealed class DashboardState
{
    private DashboardUpdate current = new(null, null);

    public DashboardUpdate Current => Volatile.Read(ref current);
    public event Action? Changed;

    internal void Set(DashboardUpdate next)
    {
        var old = Current;
        if (old.Message == next.Message && SameData(old.Data, next.Data))
            return;

        Volatile.Write(ref current, next);
        Changed?.Invoke();
    }

    private static bool SameData(DashboardSnapshot? left, DashboardSnapshot? right) =>
        ReferenceEquals(left, right) ||
        (left is not null && right is not null &&
        left.DayLocal == right.DayLocal && left.CurrentHour == right.CurrentHour &&
        left.Stations.SequenceEqual(right.Stations) &&
        left.Readings.SequenceEqual(right.Readings) &&
        left.Hours.SequenceEqual(right.Hours) &&
        left.Departures.SequenceEqual(right.Departures));
}
