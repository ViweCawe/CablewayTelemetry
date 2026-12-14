using System.Data;
using Dapper;
using Microsoft.Data.SqlClient;

namespace CablewayTelemetry.DataLibrary.Data;

public sealed class ScaleRawFrameData(string connectionString)
{
    public async Task<ScaleFeedEndpoint?> GetFeedAsync(string feedName)
    {
        await using var connection = new SqlConnection(connectionString);
        return await connection.QuerySingleOrDefaultAsync<ScaleFeedEndpoint>(
            "dbo.spScaleFeed_GetByName",
            new { FeedName = feedName },
            commandType: CommandType.StoredProcedure);
    }

    public async Task<long> InsertAsync(string feedName, byte[] rawBytes, DateTime receivedAtUtc)
    {
        await using var connection = new SqlConnection(connectionString);
        var parameters = new DynamicParameters();
        parameters.Add("FeedName", feedName, DbType.String, size: 80);
        parameters.Add("RawBytes", rawBytes, DbType.Binary, size: -1);
        parameters.Add("ReceivedAtUtc", receivedAtUtc, DbType.DateTime2);
        return await connection.ExecuteScalarAsync<long>(
            "dbo.spScaleRawFrame_Insert", parameters, commandType: CommandType.StoredProcedure);
    }

    public async Task<string> ClassifyAsync(long rawFrameId, CancellationToken cancellationToken)
    {
        await using var connection = new SqlConnection(connectionString);
        var parameters = new DynamicParameters();
        parameters.Add("RawFrameId", rawFrameId, DbType.Int64);
        parameters.Add("Outcome", dbType: DbType.AnsiString, direction: ParameterDirection.Output, size: 20);

        await connection.ExecuteAsync(new CommandDefinition(
            "dbo.spScaleReading_ClassifyRawFrame",
            parameters,
            commandType: CommandType.StoredProcedure,
            cancellationToken: cancellationToken));

        return parameters.Get<string>("Outcome");
    }
}

public sealed class ScaleFeedEndpoint
{
    public string HostAddress { get; init; } = "";
    public int TcpPort { get; init; }
}
