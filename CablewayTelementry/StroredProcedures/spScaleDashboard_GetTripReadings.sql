CREATE PROCEDURE dbo.spScaleDashboard_GetTripReadings
    @UpTripId bigint,
    @DownTripId bigint = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SELECT TripId, DeviceAtLocal, CONVERT(varchar(1), FeedType) AS FeedType, CrossingNumber,
        WeightKg, People, CarKg, CarPeople
    FROM dbo.ScaleReading
    WHERE TripId IN (@UpTripId, @DownTripId)
    ORDER BY TripId, SequenceNo, RawFrameId;
END;
