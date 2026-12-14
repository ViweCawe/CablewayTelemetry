namespace CablewayTelemetry.DataLibrary.Models;

public sealed record DashboardStationRow(
    int BayNumber, string FeedName, int? FeedId, string LoadStatus,
    int? CarPeople, decimal? CarKg, decimal RatedCapacityKg,
    DateTime? LastReadingAtLocal, DateTime? PreviousDepartureAtLocal,
    int? PreviousPeople, decimal? PreviousKg);

public sealed record DashboardReadingRow(
    long RawFrameId, int BayNumber, string FeedName, string FeedType, DateTime DeviceAtLocal,
    decimal WeightKg, int People, decimal CarKg, int CarPeople);

public sealed record DashboardDepartureRow(
    long TripId, int BayNumber, DateTime EndedAtLocal, decimal? TotalKg, int? TotalPeople);

public sealed record DashboardRows(
    IReadOnlyList<DashboardStationRow> Stations,
    IReadOnlyList<DashboardReadingRow> Readings,
    IReadOnlyList<DashboardDepartureRow> Departures);
