namespace CablewayTelemetry.Dashboard.Services;

public sealed class DashboardOptions
{
    public string TopFeedName { get; init; } = "Top";
    public string LowerFeedName { get; init; } = "Lower";
    public string? LowerSecondaryFeedName { get; init; }
    public int PairingWindowSeconds { get; init; } = 30;

    public bool HasValidFeedNames()
    {
        var names = new List<string?> { TopFeedName, LowerFeedName };
        if (!string.IsNullOrWhiteSpace(LowerSecondaryFeedName))
            names.Add(LowerSecondaryFeedName);

        return names.All(name => name?.Trim().Length is >= 1 and <= 80)
            && names.Select(name => name!.Trim()).Distinct(StringComparer.OrdinalIgnoreCase).Count() == names.Count;
    }
}
