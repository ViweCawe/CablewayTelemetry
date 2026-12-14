using CablewayTelemetry.DataLibrary.Models;

namespace CablewayTelemetry.Dashboard.Services;

public readonly record struct CablewayDeparture(DateTime AtLocal, bool BothCabinsReported);
public readonly record struct HourlyTrips(int Hour, int Trips, int AwaitingSecondTotal);

public static class CablewayTrips
{
    public static IEnumerable<CablewayDeparture> Pair(
        IReadOnlyList<DashboardDepartureRow> top,
        IReadOnlyList<DashboardDepartureRow> lower,
        TimeSpan window)
    {
        int topIndex = 0, lowerIndex = 0;

        while (topIndex < top.Count && lowerIndex < lower.Count)
        {
            var topTime = top[topIndex].EndedAtLocal;
            var lowerTime = lower[lowerIndex].EndedAtLocal;

            if ((topTime - lowerTime).Duration() <= window)
            {
                yield return new CablewayDeparture(topTime < lowerTime ? topTime : lowerTime, true);
                topIndex++;
                lowerIndex++;
            }
            else if (topTime < lowerTime)
            {
                yield return new CablewayDeparture(topTime, false);
                topIndex++;
            }
            else
            {
                yield return new CablewayDeparture(lowerTime, false);
                lowerIndex++;
            }
        }

        for (; topIndex < top.Count; topIndex++)
            yield return new CablewayDeparture(top[topIndex].EndedAtLocal, false);

        for (; lowerIndex < lower.Count; lowerIndex++)
            yield return new CablewayDeparture(lower[lowerIndex].EndedAtLocal, false);
    }
}
