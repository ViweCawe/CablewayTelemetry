namespace CablewayTelemetry.Dashboard.Services;

public static class ScaleStationLabel
{
    public static string For(int scaleNumber) =>
        scaleNumber == 3 ? "Top Station" : $"Lower Station · Scale {scaleNumber}";
}
