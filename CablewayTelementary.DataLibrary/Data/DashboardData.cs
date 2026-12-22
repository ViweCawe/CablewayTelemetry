using System.Data;
using CablewayTelemetry.DataLibrary.Models;
using Dapper;
using Microsoft.Data.SqlClient;

namespace CablewayTelemetry.DataLibrary.Data;

public sealed class DashboardData(string? connectionString)
{
    public bool IsConfigured => !string.IsNullOrWhiteSpace(connectionString);

    public async Task<DashboardRows> ReadAsync(
        string bay1FeedName, string bay2FeedName, string bay3FeedName,
        DateTime fromLocal, DateTime toLocal, DateTime dayLocal, bool isLive,
        CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        using var result = await connection.QueryMultipleAsync(new CommandDefinition(
            "dbo.spScaleDashboard_Get",
            new
            {
                Bay1FeedName = bay1FeedName,
                Bay2FeedName = bay2FeedName,
                Bay3FeedName = bay3FeedName,
                FromLocal = fromLocal,
                ToLocal = toLocal,
                DayLocal = dayLocal,
                IsLive = isLive
            },
            commandType: CommandType.StoredProcedure,
            commandTimeout: 5,
            cancellationToken: cancellationToken));

        var stations = (await result.ReadAsync<DashboardStationRow>()).AsList();
        var departures = (await result.ReadAsync<DashboardDepartureRow>()).AsList();
        var events = (await result.ReadAsync<DashboardEventRow>()).AsList();
        var passengerHours = result.IsConsumed ? null : (await result.ReadAsync<DashboardPassengerHour>()).AsList();
        return new DashboardRows(stations, departures, events, passengerHours);
    }

    public async Task<IReadOnlyList<DashboardTripReading>> ReadTripAsync(
        long upTripId, long? downTripId, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        var rows = await connection.QueryAsync<DashboardTripReading>(new CommandDefinition(
            "dbo.spScaleDashboard_GetTripReadings",
            new { UpTripId = upTripId, DownTripId = downTripId },
            commandType: CommandType.StoredProcedure,
            commandTimeout: 5,
            cancellationToken: cancellationToken));

        return rows.AsList();
    }
}
