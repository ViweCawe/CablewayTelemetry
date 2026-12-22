using System.Data;
using System.Text.Json;
using Dapper;
using Microsoft.Data.SqlClient;

namespace CablewayTelemetry.DataLibrary.Data;

public sealed record CabinPositionObservation(DateTime ObservedAtLocal, decimal CabinOneMetres, decimal CabinTwoMetres);
public sealed record ObservedTripsHour(int Hour, int Trips);
public sealed record PassengerArrival
{
    public DateTime ArrivedAtLocal { get; init; }
    public long? UpPeople { get; init; }
    public long? DownPeople { get; init; }
    public bool LowerBaysConflict { get; init; }
    public long? UpCrossings { get; init; }
    public long? DownCrossings { get; init; }
    public string? UpCabinName { get; init; }
    public string? DownCabinName { get; init; }
}
public sealed record ConfirmedCabinDock(
    DateTime ObservedAtLocal, string TopCabinName, string LowerCabinName, DateTime LatestObservationAtLocal);
public sealed record ControlRoomObservations(IReadOnlyList<ObservedTripsHour> Hours, ConfirmedCabinDock? LatestDock);

public sealed class ControlRoomCsvData(string? connectionString)
{
    public async Task ImportAsync(IEnumerable<CabinPositionObservation> positions, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        await connection.ExecuteAsync(new CommandDefinition(
            "dbo.spControlRoom_ImportPositions",
            new { Observations = JsonSerializer.Serialize(positions) },
            commandType: CommandType.StoredProcedure, cancellationToken: cancellationToken));
    }

    public async Task<ControlRoomObservations> ReadAsync(
        DateTime fromLocal, DateTime toLocal, decimal topFirstBandMin, decimal lowerMax,
        DateTime collectionStartLocal, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        using var result = await connection.QueryMultipleAsync(new CommandDefinition(
            "dbo.spControlRoom_GetObservedTrips",
            new
            {
                FromLocal = fromLocal,
                ToLocal = toLocal,
                TopFirstBandMin = topFirstBandMin,
                LowerMax = lowerMax,
                CollectionStartLocal = collectionStartLocal
            },
            commandType: CommandType.StoredProcedure, cancellationToken: cancellationToken));
        var hours = (await result.ReadAsync<ObservedTripsHour>()).AsList();
        var latestDock = await result.ReadSingleOrDefaultAsync<ConfirmedCabinDock>();
        return new ControlRoomObservations(hours, latestDock);
    }

    public async Task<IReadOnlyList<PassengerArrival>> ReadPassengerArrivalsAsync(
        DateTime fromLocal, DateTime toLocal, decimal topFirstBandMin, decimal lowerMax,
        DateTime collectionStartLocal, int? bay1FeedId, int? bay2FeedId, int? bay3FeedId,
        CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        var arrivals = await connection.QueryAsync<PassengerArrival>(new CommandDefinition(
            "dbo.spControlRoom_GetPassengerFlow",
            new
            {
                FromLocal = fromLocal,
                ToLocal = toLocal,
                TopFirstBandMin = topFirstBandMin,
                LowerMax = lowerMax,
                CollectionStartLocal = collectionStartLocal,
                Bay1FeedId = bay1FeedId,
                Bay2FeedId = bay2FeedId,
                Bay3FeedId = bay3FeedId
            },
            commandType: CommandType.StoredProcedure, commandTimeout: 5, cancellationToken: cancellationToken));
        return arrivals.AsList();
    }
}
