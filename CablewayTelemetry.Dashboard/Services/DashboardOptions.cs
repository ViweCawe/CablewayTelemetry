namespace CablewayTelemetry.Dashboard.Services;

public sealed class DashboardOptions
{
    public string TopFeedName { get; init; } = "Top";
    public string LowerFeedName { get; init; } = "Lower";
    public int PairingWindowSeconds { get; init; } = 30;

    public static bool IsFeedName(string? value) =>
        value?.Trim().Length is >= 1 and <= 80;
}
