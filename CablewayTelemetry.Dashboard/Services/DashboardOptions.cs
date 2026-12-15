namespace CablewayTelemetry.Dashboard.Services;

public sealed class DashboardOptions
{
    public string Bay1FeedName { get; init; } = "Bay 1";
    public string Bay2FeedName { get; init; } = "Bay 2";
    public string Bay3FeedName { get; init; } = "Bay 3: TS";
    public int PairingWindowSeconds { get; init; } = 30;

    public bool HasValidFeedNames()
    {
        string[] names = [Bay1FeedName, Bay2FeedName, Bay3FeedName];
        return names.All(name => name?.Trim().Length is >= 1 and <= 80)
            && names.Select(name => name.Trim()).Distinct(StringComparer.OrdinalIgnoreCase).Count() == names.Length;
    }
}
