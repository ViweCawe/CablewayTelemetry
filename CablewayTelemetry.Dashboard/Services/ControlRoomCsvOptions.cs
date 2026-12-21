namespace CablewayTelemetry.Dashboard.Services;

public sealed class ControlRoomCsvOptions
{
    public string Path { get; init; } = "";
    public int PollIntervalSeconds { get; init; } = 30;
    public DateOnly StartDate { get; init; } = new(2026, 12, 15);
    public string TimestampColumn { get; init; } = "fault_start";
    public decimal TopDockFirstBandMinMetres { get; init; } = 1198.13m;
    public decimal LowerDockMaxMetres { get; init; } = 5m;
}
