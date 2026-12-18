using CablewayTelemetry.DataLibrary.Models;

namespace CablewayTelemetry.Dashboard.Services;

public readonly record struct CablewayDeparture(DashboardDepartureRow Up, DashboardDepartureRow? Down, bool DownLoadAmbiguous = false)
{
    public DateTime AtLocal => Up.EndedAtLocal;
    public bool BothCabinsReported => Down is not null;
}

public readonly record struct HourlyTrips(int Hour, int Bay1Trips, int Bay2Trips)
{
    public int UpTrips => Bay1Trips + Bay2Trips;
    public int DownTrips => UpTrips;
    public int Trips => UpTrips;
}

public static class CablewayTrips
{
    public static IEnumerable<CablewayDeparture> Pair(
        IReadOnlyList<DashboardDepartureRow> top,
        IReadOnlyList<DashboardDepartureRow> lower,
        TimeSpan window)
    {
        // Compare the two time-ordered lists. Prefer more one-to-one pairs, then smaller time differences.
        var scores = new (int Pairs, long NegativeOffset)[top.Count + 1, lower.Count + 1];

        for (int t = top.Count - 1; t >= 0; t--)
        {
            for (int l = lower.Count - 1; l >= 0; l--)
            {
                var skipTop = scores[t + 1, l];
                var skipLower = scores[t, l + 1];
                var best = skipTop.CompareTo(skipLower) >= 0 ? skipTop : skipLower;
                long difference = Offset(top[t], lower[l]);
                if (difference <= window.Ticks)
                {
                    var paired = WithPair(scores[t + 1, l + 1], difference);
                    if (paired.CompareTo(best) > 0)
                        best = paired;
                }
                scores[t, l] = best;
            }
        }

        int topIndex = 0, lowerIndex = 0;
        while (topIndex < top.Count && lowerIndex < lower.Count)
        {
            var down = top[topIndex];
            var up = lower[lowerIndex];
            long difference = Offset(down, up);
            if (difference <= window.Ticks &&
                WithPair(scores[topIndex + 1, lowerIndex + 1], difference) == scores[topIndex, lowerIndex])
            {
                yield return new CablewayDeparture(up, down);
                topIndex++;
                lowerIndex++;
            }
            else if (scores[topIndex + 1, lowerIndex].CompareTo(scores[topIndex, lowerIndex + 1]) > 0 ||
                (scores[topIndex + 1, lowerIndex] == scores[topIndex, lowerIndex + 1] &&
                    down.EndedAtLocal <= up.EndedAtLocal))
            {
                topIndex++;
            }
            else
            {
                yield return new CablewayDeparture(up, null);
                lowerIndex++;
            }
        }

        for (; lowerIndex < lower.Count; lowerIndex++)
            yield return new CablewayDeparture(lower[lowerIndex], null);
    }

    public static IEnumerable<CablewayDeparture> ResolveLoads(
        IReadOnlyList<DashboardDepartureRow> top,
        IReadOnlyList<DashboardDepartureRow> lower,
        TimeSpan window)
    {
        var departures = Pair(top, lower, window).ToArray();
        var matchedTopIds = departures.Where(departure => departure.Down is not null)
            .Select(departure => departure.Down!.TripId)
            .ToHashSet();
        var unmatchedTop = top.Where(report => !matchedTopIds.Contains(report.TripId)).ToArray();

        // A second plausible refresh leaves the Down load uncertain. The movement still counts.
        foreach (var departure in departures)
        {
            if (departure.Down is not null &&
                unmatchedTop.Any(report => Offset(report, departure.Up) <= window.Ticks))
                yield return departure with { Down = null, DownLoadAmbiguous = true };
            else
                yield return departure;
        }
    }

    private static long Offset(DashboardDepartureRow first, DashboardDepartureRow second) =>
        (first.EndedAtLocal - second.EndedAtLocal).Duration().Ticks;

    private static (int Pairs, long NegativeOffset) WithPair(
        (int Pairs, long NegativeOffset) remaining, long difference) =>
        (remaining.Pairs + 1, remaining.NegativeOffset - difference);
}
