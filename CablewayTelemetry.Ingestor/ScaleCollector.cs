using System.Net.Sockets;
using System.Text;
using CablewayTelemetry.DataLibrary.Data;
using Microsoft.Data.SqlClient;

namespace CablewayTelemetry.Ingestor;

internal sealed class ScaleCollector(ScaleRawFrameData data)
{
    public async Task RunAsync(string feedName, CancellationToken cancellationToken)
    {
        while (!cancellationToken.IsCancellationRequested)
        {
            try
            {
                var endpoint = await data.GetFeedAsync(feedName, cancellationToken);
                if (endpoint is null)
                {
                    Log(feedName, "Feed is missing from dbo.ScaleFeed.");
                }
                else
                {
                    using var client = new TcpClient();
                    using (var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken))
                    {
                        timeout.CancelAfter(TimeSpan.FromSeconds(10));
                        Log(feedName, $"Connecting to {endpoint.HostAddress}:{endpoint.TcpPort}...");
                        await client.ConnectAsync(endpoint.HostAddress, endpoint.TcpPort, timeout.Token);
                    }

                    client.Client.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.KeepAlive, true);
                    Log(feedName, "Connected. Listening for scale records.");
                    using var stream = client.GetStream();
                    await ReadAndSaveAsync(stream, feedName, cancellationToken);
                }
            }
            catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
            {
                Log(feedName, "Connection attempt timed out.");
            }
            catch (Exception ex) when (ex is SocketException or IOException)
            {
                Log(feedName, $"Scale connection ended: {ex.Message}");
            }
            catch (SqlException ex)
            {
                Log(feedName, $"Database lookup or save failed: {ex.Message}");
            }

            Log(feedName, "Retrying in 3 seconds...");
            await Task.Delay(TimeSpan.FromSeconds(3), cancellationToken);
        }
    }

    private async Task ReadAndSaveAsync(Stream stream, string feedName, CancellationToken cancellationToken)
    {
        var buffer = new byte[1024];
        var line = new List<byte>();
        const int maxLineBytes = 65_536;

        while (true)
        {
            int bytesRead = await stream.ReadAsync(buffer.AsMemory(), cancellationToken);
            if (bytesRead == 0)
                throw new EndOfStreamException("The scale closed the connection.");

            var receivedAtUtc = DateTime.UtcNow;
            for (int i = 0; i < bytesRead; i++)
            {
                line.Add(buffer[i]);
                if (line.Count > maxLineBytes)
                    throw new IOException("The incoming line exceeded 64 KiB.");

                if (line.Count < 2 || line[^2] != 0x0D || line[^1] != 0x0A)
                    continue;

                byte[] rawBytes = line.ToArray();
                line.Clear();

                string text = Encoding.ASCII.GetString(rawBytes, 0, rawBytes.Length - 2);
                Log(feedName, $"[{receivedAtUtc:O}] {text}");

                long id = await data.InsertAsync(feedName, rawBytes, receivedAtUtc, cancellationToken);
                Log(feedName, $"Saved RawFrameId {id}");
                try
                {
                    string outcome = await data.ClassifyAsync(id, cancellationToken);
                    if (outcome != "RawOnly")
                        Log(feedName, $"RawFrameId {id} | {outcome}");
                }
                catch (SqlException ex)
                {
                    Log(feedName, $"Raw frame {id} was saved. Classification failed: {ex.Message}");
                }
            }
        }
    }

    private static void Log(string feedName, string message) =>
        Console.WriteLine($"{feedName} | {message}");
}
