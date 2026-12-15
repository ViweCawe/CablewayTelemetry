using CablewayTelemetry.DataLibrary.Models;

namespace CablewayTelemetry.Dashboard.Services;

public readonly record struct CablewayDeparture(
    DateTime AtLocal, DashboardDepartureRow? Up, DashboardDepartureRow? Down)
{
    public bool BothCabinsReported => Up is not null && Down is not null;

    public DashboardDepartureRow? ForBay(int bayNumber) =>
        bayNumber == 3 ? Down : Up?.BayNumber == bayNumber ? Up : null;
}

public readonly record struct HourlyTrips(
    int Hour, int Trips, int AwaitingSecondTotal, int UpTrips, int DownTrips);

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
                yield return new CablewayDeparture(
                    down.EndedAtLocal < up.EndedAtLocal ? down.EndedAtLocal : up.EndedAtLocal, up, down);
                topIndex++;
                lowerIndex++;
            }
            else if (scores[topIndex + 1, lowerIndex].CompareTo(scores[topIndex, lowerIndex + 1]) > 0 ||
                (scores[topIndex + 1, lowerIndex] == scores[topIndex, lowerIndex + 1] &&
                    down.EndedAtLocal <= up.EndedAtLocal))
            {
                yield return new CablewayDeparture(down.EndedAtLocal, null, down);
                topIndex++;
            }
            else
            {
                yield return new CablewayDeparture(up.EndedAtLocal, up, null);
                lowerIndex++;
            }
        }

        for (; topIndex < top.Count; topIndex++)
            yield return new CablewayDeparture(top[topIndex].EndedAtLocal, null, top[topIndex]);

        for (; lowerIndex < lower.Count; lowerIndex++)
            yield return new CablewayDeparture(lower[lowerIndex].EndedAtLocal, lower[lowerIndex], null);
    }

    private static long Offset(DashboardDepartureRow first, DashboardDepartureRow second) =>
        (first.EndedAtLocal - second.EndedAtLocal).Duration().Ticks;

    private static (int Pairs, long NegativeOffset) WithPair(
        (int Pairs, long NegativeOffset) remaining, long difference) =>
        (remaining.Pairs + 1, remaining.NegativeOffset - difference);
}
