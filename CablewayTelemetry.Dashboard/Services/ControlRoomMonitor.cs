using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using CablewayTelemetry.DataLibrary.Data;
using Microsoft.Extensions.Options;

namespace CablewayTelemetry.Dashboard.Services;

public sealed record ControlRoomImportStatus(
    DateTimeOffset? LastCheckedUtc, bool ReadFailed, DateTime? LatestImportedAtLocal = null,
    ControlRoomExportFile? NewestExport = null);

public sealed record ControlRoomExportFile(string Name, DateTimeOffset LastWriteUtc);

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
        {
            logger.LogInformation("Control-room export import is disabled. Set ControlRoomCsv:Path to enable it.");
            return;
        }

        var settings = options.Value;
        logger.LogInformation("Control-room export scan started from {StartDate:yyyy-MM-dd}, polling every {Seconds} seconds.",
            settings.StartDate, settings.PollIntervalSeconds);

        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(settings.PollIntervalSeconds), clock);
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
                .OrderByDescending(path => Path.GetFileNameWithoutExtension(path), StringComparer.OrdinalIgnoreCase)
                .ThenBy(path => path, StringComparer.Ordinal)
                .ToArray();

            bool readFailed = files.Length == 0;
            var latestImportedAt = Status.LatestImportedAtLocal;
            ControlRoomExportFile? newestExport = null;
            if (readFailed && !Status.ReadFailed)
                logger.LogWarning("No dated control-room exports matched in {Folder} from {StartDate:yyyy-MM-dd}.",
                    directory, settings.StartDate);
            foreach (var path in files)
            {
                cancellationToken.ThrowIfCancellationRequested();
                try
                {
                    if (newestExport is null)
                    {
                        var file = new FileInfo(path);
                        if (file.Exists)
                            newestExport = new ControlRoomExportFile(file.Name, file.LastWriteTimeUtc);
                    }
                    var importedAt = await ImportFileAsync(path, settings, cancellationToken);
                    if (importedAt is not null && (latestImportedAt is null || importedAt > latestImportedAt))
                        latestImportedAt = importedAt;
                }
                catch (Exception ex) when (!cancellationToken.IsCancellationRequested)
                {
                    logger.LogWarning(ex, "The control-room export {FileName} will be retried.", Path.GetFileName(path));
                    readFailed = true;
                }
            }

            Volatile.Write(ref status, new ControlRoomImportStatus(clock.GetUtcNow(), readFailed, latestImportedAt, newestExport));
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            if (!Status.ReadFailed)
                logger.LogWarning(ex, "The control-room export folder will be checked again at the next poll.");

            Volatile.Write(ref status, Status with { LastCheckedUtc = clock.GetUtcNow(), ReadFailed = true, NewestExport = null });
        }
    }

    private async Task<DateTime?> ImportFileAsync(string path, ControlRoomCsvOptions settings, CancellationToken cancellationToken)
    {
        await using var file = new FileStream(path, FileMode.Open, FileAccess.Read,
            FileShare.ReadWrite | FileShare.Delete, bufferSize: 4096, useAsync: true);
        using var reader = new StreamReader(file);
        string csv = await reader.ReadToEndAsync(cancellationToken);
        byte[] hash = SHA256.HashData(Encoding.UTF8.GetBytes(csv));
        if (importedHashes.TryGetValue(path, out var previousHash) && hash.AsSpan().SequenceEqual(previousHash))
            return null;

        var start = settings.StartDate.ToDateTime(TimeOnly.MinValue);
        var parsed = ControlRoomCsv.ReadPositions(csv, settings);
        string name = Path.GetFileName(path);
        if (parsed.SkippedRows > 0)
            logger.LogWarning(
                "Control-room export {FileName} skipped {SkippedRows} rows with invalid positions or timestamps. First skipped line: {Line}.",
                name, parsed.SkippedRows, parsed.FirstSkippedLine);

        var positions = parsed.Positions.Where(position => position.ObservedAtLocal >= start).ToArray();
        DateTime? latestImportedAt = null;
        if (positions.Length == 0)
            logger.LogWarning("Control-room export {FileName} contains no usable position readings from {StartDate:yyyy-MM-dd}.",
                name, settings.StartDate);
        else
        {
            await repository.ImportAsync(positions, cancellationToken);
            latestImportedAt = positions.Max(position => position.ObservedAtLocal);
            logger.LogInformation("Control-room export {FileName} submitted {Count} position readings to SQL through {LatestReading:yyyy-MM-dd HH:mm:ss} SAST.",
                name, positions.Length, latestImportedAt);
        }
        importedHashes[path] = hash;
        return latestImportedAt;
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
