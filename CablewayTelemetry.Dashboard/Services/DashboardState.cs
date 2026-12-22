using CablewayTelemetry.DataLibrary.Data;
using CablewayTelemetry.DataLibrary.Models;

namespace CablewayTelemetry.Dashboard.Services;

public sealed record ControlRoomSummary(ControlRoomImportStatus Status, IReadOnlyList<ObservedTripsHour> Hours,
    ConfirmedCabinDock? LatestDock);

public sealed record DashboardSnapshot(
    DateTime DayLocal,
    IReadOnlyList<DashboardStationRow> Stations,
    IReadOnlyList<DashboardEventRow> Events,
    IReadOnlyList<CablewayDeparture> Departures,
    IReadOnlyList<DashboardDepartureRow> ScaleRefreshes,
    IReadOnlyList<DashboardPassengerHour>? PassengerHours,
    ControlRoomSummary? ControlRoom,
    bool ControlRoomUnavailable);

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
        left.DayLocal == right.DayLocal &&
        left.Stations.SequenceEqual(right.Stations) &&
        left.Events.SequenceEqual(right.Events) &&
        left.Departures.SequenceEqual(right.Departures) &&
        left.ScaleRefreshes.SequenceEqual(right.ScaleRefreshes) &&
        (ReferenceEquals(left.PassengerHours, right.PassengerHours) ||
            (left.PassengerHours is not null && right.PassengerHours is not null &&
                left.PassengerHours.SequenceEqual(right.PassengerHours))) &&
        left.ControlRoomUnavailable == right.ControlRoomUnavailable &&
        SameControlRoom(left.ControlRoom, right.ControlRoom));
    private static bool SameControlRoom(ControlRoomSummary? left, ControlRoomSummary? right) =>
        ReferenceEquals(left, right) ||
        (left is not null && right is not null && left.Status == right.Status &&
            left.LatestDock == right.LatestDock && left.Hours.SequenceEqual(right.Hours));
}
