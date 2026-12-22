namespace CablewayTelemetry.DataLibrary.Models;

public sealed record DashboardStationRow(
    int BayNumber, string FeedName, int? FeedId, string LoadStatus,
    int? CarPeople, decimal? CarKg, decimal RatedCapacityKg, int MaxPeople,
    DateTime? LastReadingAtLocal, decimal? LastWeightKg, int? LastPeople, string? LastReadingType,
    DateTime? PreviousDepartureAtLocal, int? PreviousPeople, decimal? PreviousKg);

public sealed record DashboardDepartureRow(
    long TripId, int BayNumber, DateTime EndedAtLocal, decimal? TotalKg, int? TotalPeople);

public sealed record DashboardEventRow(
    long TripId, int BayNumber, DateTime AtLocal, string EventType, decimal? TotalKg, int? TotalPeople);

public sealed record DashboardPassengerHour(int Hour, long UpPeople, long DownPeople);

public sealed record DashboardRows(
    IReadOnlyList<DashboardStationRow> Stations,
    IReadOnlyList<DashboardDepartureRow> Departures,
    IReadOnlyList<DashboardEventRow> Events,
    IReadOnlyList<DashboardPassengerHour>? PassengerHours);

public sealed record DashboardTripReading(
    long TripId, DateTime DeviceAtLocal, string FeedType, int? CrossingNumber,
    decimal WeightKg, int People, decimal CarKg, int CarPeople);
