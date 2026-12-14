using Dapper;
using Microsoft.Data.SqlClient;
using System;
using System.Collections.Generic;
using System.Data;
using System.Text;
using System.Net.Sockets;

namespace CablewayTelemetry.DataLibrary.Data
{
    public sealed class ScaleRawFrameData(string connectionString)
    {
        public async Task<long> InsertAsync(string feedName, byte[] rawBytes,DateTime receivedAtUtc)
        {
            await using var connection = new SqlConnection(connectionString);

            var parameters = new DynamicParameters();

            parameters.Add("FeedName", feedName, DbType.String,size:80);
            parameters.Add("RawBytes", rawBytes, DbType.Binary);
            parameters.Add("ReceivedAtUtc", receivedAtUtc, DbType.DateTimeOffset);

            return await connection.ExecuteScalarAsync<long>(
                "dbo.spScaleRawFrame_Insert",
                parameters,
                commandType: CommandType.StoredProcedure);

        }
    }
}
