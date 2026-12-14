using CablewayTelemetry.DataLibrary.Data;
using Microsoft.Data.SqlClient;
using System.Net.Sockets;
using System.Text;
using System.Globalization;

Console.Write("Enter the SQL Server name you use in SSMS: ");
var server = Console.ReadLine()?.Trim();

if (string.IsNullOrWhiteSpace(server))
{
    Console.WriteLine("A SQL Server name is required.");
    return;
}

var connectionString = new SqlConnectionStringBuilder
{
    DataSource = server,
    InitialCatalog = "CablewayTelemetaryDev",
    IntegratedSecurity = true
}.ConnectionString;

var data = new ScaleRawFrameData(connectionString);

Console.Write("Feed name, for example Lower Station Detail: ");
var feedName = Console.ReadLine()?.Trim();

if (string.IsNullOrWhiteSpace(feedName) || feedName.Length > 80)
{
    Console.WriteLine("Enter a feed name of 1–80 characters.");
    return;
}

ScaleFeedEndpoint? endpoint = await data.GetFeedAsync(feedName);
if (endpoint is null)
{
    Console.WriteLine($"Feed '{feedName}' is missing from dbo.ScaleFeed.");
    return;
}

string indicatorHost = endpoint.HostAddress;
int port = endpoint.TcpPort;

using var stop = new CancellationTokenSource();

ConsoleCancelEventHandler stopHandler = (_, args) =>
{
    args.Cancel = true;
    stop.Cancel();
};

Console.CancelKeyPress += stopHandler;
Console.WriteLine("Collector running. Press Ctrl+C to stop.");

try
{
    while (!stop.IsCancellationRequested)
    {
        try
        {
            using var client = new TcpClient();

            using (var connectTimeout =
                   CancellationTokenSource.CreateLinkedTokenSource(stop.Token))
            {
                connectTimeout.CancelAfter(TimeSpan.FromSeconds(10));

                Console.WriteLine($"Connecting to {indicatorHost}:{port}...");
                await client.ConnectAsync(indicatorHost, port, connectTimeout.Token);
            }

            client.Client.SetSocketOption(
                SocketOptionLevel.Socket, SocketOptionName.KeepAlive, true);

            Console.WriteLine("Connected. Listening for scale records.");

            using NetworkStream stream = client.GetStream();
            await ReadAndSaveAsync(stream, stop.Token);
        }
        catch (OperationCanceledException) when (!stop.IsCancellationRequested)
        {
            Console.WriteLine("Connection attempt timed out.");
        }
        catch (Exception ex) when (ex is SocketException or IOException)
        {
            Console.WriteLine($"Scale connection ended: {ex.Message}");
        }

        Console.WriteLine("Reconnecting in 3 seconds...");
        await Task.Delay(TimeSpan.FromSeconds(3), stop.Token);
    }
}
catch (OperationCanceledException) when (stop.IsCancellationRequested)
{
    Console.WriteLine("Collector stopped.");
}
catch (SqlException ex)
{
    Console.WriteLine($"SQL save could not be confirmed. Collector stopped: {ex.Message}");
}
finally
{
    Console.CancelKeyPress -= stopHandler;
}

async Task ReadAndSaveAsync(NetworkStream stream, CancellationToken cancellationToken)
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
            Console.WriteLine($"[{receivedAtUtc:O}] {feedName} | {text}");

            long id = await data.InsertAsync(feedName, rawBytes, receivedAtUtc);
            Console.WriteLine($"Saved RawFrameId {id}");
            try
            {
                await data.ClassifyAsync(id, cancellationToken);
            }
            catch (SqlException ex)
            {
                Console.WriteLine($"Raw frame {id} was saved. Classification failed: {ex.Message}");
            }


            string[] fields = text.Split(',');
            var culture = CultureInfo.InvariantCulture;

            if (fields.Length >= 13 && fields[0] == "C"
                && decimal.TryParse(fields[7], NumberStyles.Number, culture, out var crossingKg)
                && int.TryParse(fields[8], NumberStyles.Integer, culture, out var peopleCounted)
                && decimal.TryParse(fields[10], NumberStyles.Number, culture, out var carKg)
                && int.TryParse(fields[11], NumberStyles.Integer, culture, out var carPeople))
            {
                Console.WriteLine(
                    $"Crossing: {crossingKg:F1} kg, counts as {peopleCounted}. " +
                    $"Car total: {carKg:F1} kg, {carPeople} people.");
            }
        }
    }
}