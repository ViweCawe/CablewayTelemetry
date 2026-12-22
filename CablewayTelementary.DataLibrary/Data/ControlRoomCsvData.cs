using System.Data;
using System.Text.Json;
using Dapper;
using Microsoft.Data.SqlClient;

namespace CablewayTelemetry.DataLibrary.Data;

public sealed record CabinPositionObservation(DateTime ObservedAtLocal, decimal CabinOneMetres, decimal CabinTwoMetres);
public sealed record ObservedTripsHour(int Hour, int Trips);
public sealed record ConfirmedCabinDock
{
    public DateTime ObservedAtLocal { get; init; }
    public string TopCabinName { get; init; } = "";
    public string LowerCabinName { get; init; } = "";
    public DateTime LatestObservationAtLocal { get; init; }
    public byte? TopCabinId { get; init; }
    public byte? LowerCabinId { get; init; }
}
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
}
