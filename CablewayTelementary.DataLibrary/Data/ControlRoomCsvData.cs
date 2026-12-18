using System.Data;
using System.Text.Json;
using Dapper;
using Microsoft.Data.SqlClient;

namespace CablewayTelemetry.DataLibrary.Data;

public sealed record CabinPositionObservation(DateTime ObservedAtLocal, decimal CabinOneMetres, decimal CabinTwoMetres);
public sealed record ObservedTripsHour(int Hour, int Trips);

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

    public async Task<IReadOnlyList<ObservedTripsHour>> ReadHoursAsync(
        DateTime fromLocal, DateTime toLocal, decimal topFirstBandMin, decimal lowerMax,
        CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        var rows = await connection.QueryAsync<ObservedTripsHour>(new CommandDefinition(
            "dbo.spControlRoom_GetObservedTrips",
            new { FromLocal = fromLocal, ToLocal = toLocal, TopFirstBandMin = topFirstBandMin, LowerMax = lowerMax },
            commandType: CommandType.StoredProcedure, cancellationToken: cancellationToken));
        return rows.AsList();
    }
}
