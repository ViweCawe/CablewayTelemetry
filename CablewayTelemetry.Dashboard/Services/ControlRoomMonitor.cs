using System.Security.Cryptography;
using System.Text;
using CablewayTelemetry.DataLibrary.Data;
using Microsoft.Extensions.Options;

namespace CablewayTelemetry.Dashboard.Services;

public sealed record ControlRoomImportStatus(DateTimeOffset? LastCheckedUtc, bool ReadFailed);

public sealed class ControlRoomMonitor(
    ControlRoomCsvData repository, IOptions<ControlRoomCsvOptions> options,
    TimeProvider clock, ILogger<ControlRoomMonitor> logger) : BackgroundService
{
    private ControlRoomImportStatus status = new(null, false);
    private byte[]? previousHash;
    public bool Enabled => !string.IsNullOrWhiteSpace(options.Value.Path);
    public ControlRoomImportStatus Status => Volatile.Read(ref status);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!Enabled)
            return;

        using var timer = new PeriodicTimer(TimeSpan.FromMinutes(3), clock);
        do
        {
            await ImportAsync(stoppingToken);
        }
        while (await timer.WaitForNextTickAsync(stoppingToken));
    }

    private async Task ImportAsync(CancellationToken cancellationToken)
    {
        try
        {
            await using var file = new FileStream(options.Value.Path, FileMode.Open, FileAccess.Read,
                FileShare.ReadWrite | FileShare.Delete, bufferSize: 4096, useAsync: true);
            using var reader = new StreamReader(file);
            string csv = await reader.ReadToEndAsync(cancellationToken);
            byte[] hash = SHA256.HashData(Encoding.UTF8.GetBytes(csv));
            if (previousHash is null || !hash.AsSpan().SequenceEqual(previousHash))
            {
                var positions = ControlRoomCsv.ReadPositions(csv, options.Value);
                await repository.ImportAsync(positions, cancellationToken);
                previousHash = hash;
            }

            Volatile.Write(ref status, new ControlRoomImportStatus(clock.GetUtcNow(), false));
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            if (!Status.ReadFailed)
                logger.LogWarning(ex, "The control-room CSV will be retried at the next poll.");

            Volatile.Write(ref status, Status with { ReadFailed = true });
        }
    }
}
