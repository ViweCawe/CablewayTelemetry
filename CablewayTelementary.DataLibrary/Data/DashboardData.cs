using System.Data;
using CablewayTelemetry.DataLibrary.Models;
using Dapper;
using Microsoft.Data.SqlClient;

namespace CablewayTelemetry.DataLibrary.Data;

public sealed class DashboardData(string? connectionString)
{
    public bool IsConfigured => !string.IsNullOrWhiteSpace(connectionString);

    public async Task<DashboardRows> ReadAsync(
        string topFeedName, string lowerFeedName, string? lowerSecondaryFeedName,
        DateTime fromLocal, DateTime toLocal,
        CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        using var result = await connection.QueryMultipleAsync(new CommandDefinition(
            "dbo.spScaleDashboard_Get",
            new
            {
                TopFeedName = topFeedName,
                LowerFeedName = lowerFeedName,
                LowerSecondaryFeedName = lowerSecondaryFeedName,
                FromLocal = fromLocal,
                ToLocal = toLocal
            },
            commandType: CommandType.StoredProcedure,
            commandTimeout: 5,
            cancellationToken: cancellationToken));

        var stations = (await result.ReadAsync<DashboardStationRow>()).AsList();
        var readings = (await result.ReadAsync<DashboardReadingRow>()).AsList();
        var departures = (await result.ReadAsync<DashboardDepartureRow>()).AsList();
        return new DashboardRows(stations, readings, departures);
    }
}
