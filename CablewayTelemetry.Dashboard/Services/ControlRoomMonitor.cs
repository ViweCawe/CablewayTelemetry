using System.Globalization;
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
    private const string FilePrefix = "errprot_";
    private readonly Dictionary<string, byte[]> importedHashes = new(StringComparer.Ordinal);
    private ControlRoomImportStatus status = new(null, false);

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
            var settings = options.Value;
            string directory = GetDirectory(settings.Path);
            var files = Directory.EnumerateFiles(directory)
                .Where(path => TryGetFileDate(path, out var day) && day >= settings.StartDate)
                .OrderBy(path => Path.GetFileNameWithoutExtension(path), StringComparer.OrdinalIgnoreCase)
                .ThenBy(path => path, StringComparer.Ordinal)
                .ToArray();

            bool readFailed = false;
            foreach (var path in files)
            {
                cancellationToken.ThrowIfCancellationRequested();
                try
                {
                    await ImportFileAsync(path, settings, cancellationToken);
                }
                catch (Exception ex) when (!cancellationToken.IsCancellationRequested)
                {
                    logger.LogWarning(ex, "The control-room export {FileName} will be retried.", Path.GetFileName(path));
                    readFailed = true;
                }
            }

            Volatile.Write(ref status, new ControlRoomImportStatus(clock.GetUtcNow(), readFailed));
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            if (!Status.ReadFailed)
                logger.LogWarning(ex, "The control-room export folder will be checked again at the next poll.");

            Volatile.Write(ref status, Status with { ReadFailed = true });
        }
    }

    private async Task ImportFileAsync(string path, ControlRoomCsvOptions settings, CancellationToken cancellationToken)
    {
        await using var file = new FileStream(path, FileMode.Open, FileAccess.Read,
            FileShare.ReadWrite | FileShare.Delete, bufferSize: 4096, useAsync: true);
        using var reader = new StreamReader(file);
        string csv = await reader.ReadToEndAsync(cancellationToken);
        byte[] hash = SHA256.HashData(Encoding.UTF8.GetBytes(csv));
        if (importedHashes.TryGetValue(path, out var previousHash) && hash.AsSpan().SequenceEqual(previousHash))
            return;

        var start = settings.StartDate.ToDateTime(TimeOnly.MinValue);
        var positions = ControlRoomCsv.ReadPositions(csv, settings)
            .Where(position => position.ObservedAtLocal >= start);
        await repository.ImportAsync(positions, cancellationToken);
        importedHashes[path] = hash;
    }

    private static bool TryGetFileDate(string path, out DateOnly date)
    {
        date = default;
        string name = Path.GetFileName(path);
        if (name.EndsWith(".csv", StringComparison.OrdinalIgnoreCase))
            name = name[..^4];

        return name.StartsWith(FilePrefix, StringComparison.OrdinalIgnoreCase) &&
            name.Length == FilePrefix.Length + 10 &&
            DateOnly.TryParseExact(name[FilePrefix.Length..], "yyyy-MM-dd",
                CultureInfo.InvariantCulture, DateTimeStyles.None, out date);
    }

    private static string GetDirectory(string configuredPath)
    {
        string path = Path.GetFullPath(configuredPath);
        if (Directory.Exists(path))
            return path;

        // Existing installations may have saved the previous fixed CSV filename.
        return File.Exists(path) || path.EndsWith(".csv", StringComparison.OrdinalIgnoreCase) ||
            TryGetFileDate(path, out _) ? Path.GetDirectoryName(path)! : path;
    }
}
