namespace CablewayTelemetry.Dashboard.Services;

public sealed class ControlRoomCsvOptions
{
    public string Path { get; init; } = "";
    public string TimestampColumn { get; init; } = "fault_start";
    public decimal TopDockFirstBandMinMetres { get; init; } = 1198.47m;
    public decimal LowerDockMaxMetres { get; init; } = 5m;
}
