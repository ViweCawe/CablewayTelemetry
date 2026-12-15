using CablewayTelemetry.DataLibrary.Models;

namespace CablewayTelemetry.Dashboard.Services;

public readonly record struct LoadTotals(decimal WeightKg, long People)
{
    public decimal? AverageKgPerPerson => People > 0 ? WeightKg / People : null;

    public static LoadTotals FromReports(IEnumerable<DashboardDepartureRow?> reports)
    {
        decimal weight = 0;
        long people = 0;
        foreach (var report in reports)
        {
            if (report is { TotalKg: { } kg, TotalPeople: { } count })
            {
                weight += kg;
                people += count;
            }
        }

        return new LoadTotals(weight, people);
    }
}
