namespace CablewayTelemetry.Dashboard.Services;

public static class ScaleStationLabel
{
    public static string Station(int bayNumber) => bayNumber == 3 ? "Top Station" : "Lower Station";

    public static string For(int bayNumber) => $"Bay {bayNumber} · {Station(bayNumber)}";
}
