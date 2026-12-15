namespace CablewayTelemetry.Dashboard.Services;

public sealed class DashboardMonitor(
    DashboardQuery query, DashboardState state,
    TimeProvider clock, ILogger<DashboardMonitor> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!query.IsConfigured)
        {
            state.Set(new(null, "Set the CablewayTelemetry connection string to load live data."));
            return;
        }

        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(1), clock);
        do
        {
            await RefreshAsync(stoppingToken);
        }
        while (await timer.WaitForNextTickAsync(stoppingToken));
    }

    private async Task RefreshAsync(CancellationToken cancellationToken)
    {
        try
        {
            state.Set(new(await query.LoadAsync(query.Today, isLive: true, cancellationToken), null));
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw;
        }
        catch (Exception ex)
        {
            if (state.Current.Message is null)
                logger.LogWarning(ex, "The dashboard database could not be read.");

            state.Set(new(state.Current.Data, "Live data is temporarily unavailable. The dashboard will retry."));
        }
    }
}
