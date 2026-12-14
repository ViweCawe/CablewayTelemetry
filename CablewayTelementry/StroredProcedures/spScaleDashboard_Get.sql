CREATE PROCEDURE dbo.spScaleDashboard_Get
    @Bay1FeedName nvarchar(80),
    @Bay2FeedName nvarchar(80),
    @Bay3FeedName nvarchar(80),
    @FromLocal datetime2(0),
    @ToLocal datetime2(0)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Bays table
    (
        BayNumber int NOT NULL PRIMARY KEY,
        FeedName nvarchar(80) NOT NULL,
        FeedId int NULL
    );

    INSERT @Bays (BayNumber, FeedName, FeedId)
    SELECT bay.BayNumber, bay.FeedName, feed.FeedId
    FROM (VALUES (1, @Bay1FeedName), (2, @Bay2FeedName), (3, @Bay3FeedName)) AS bay (BayNumber, FeedName)
    LEFT JOIN dbo.ScaleFeed AS feed ON feed.FeedName = bay.FeedName;

    SELECT bay.BayNumber, bay.FeedName, bay.FeedId,
        CASE WHEN bay.FeedId IS NULL THEN 'Feed not registered'
             WHEN currentLoad.TripId IS NULL AND reading.RawFrameId IS NULL THEN 'Awaiting data'
             WHEN latest.IsCurrent = 1 OR (currentLoad.TripId IS NOT NULL AND currentLoad.EndedAtLocal IS NULL)
                 THEN 'Boarding'
             ELSE 'Ready' END AS LoadStatus,
        CASE WHEN latest.IsCurrent = 1 THEN reading.CarPeople
             WHEN currentLoad.TripId IS NOT NULL THEN 0 END AS CarPeople,
        CASE WHEN latest.IsCurrent = 1 THEN reading.CarKg
             WHEN currentLoad.TripId IS NOT NULL THEN CONVERT(decimal(12,3), 0) END AS CarKg,
        COALESCE(currentLoad.RatedCapacityKg, CONVERT(decimal(12,3), 5525)) AS RatedCapacityKg,
        reading.DeviceAtLocal AS LastReadingAtLocal,
        completed.EndedAtLocal AS PreviousDepartureAtLocal,
        completed.TotalPeople AS PreviousPeople, completed.TotalKg AS PreviousKg
    FROM @Bays AS bay
    OUTER APPLY (
        SELECT TOP (1) t.TripId, t.BootId, t.StartedAtLocal, t.EndedAtLocal, t.EndSequenceNo, t.RatedCapacityKg
        FROM dbo.ScaleTrip AS t
        WHERE t.FeedId = bay.FeedId
        ORDER BY t.StartedAtLocal DESC, t.TripId DESC
    ) AS currentLoad
    OUTER APPLY (
        SELECT TOP (1) r.RawFrameId, r.TripId, r.BootId, r.SequenceNo, r.DeviceAtLocal, r.CarPeople, r.CarKg
        FROM dbo.ScaleReading AS r
        WHERE r.FeedId = bay.FeedId
        ORDER BY r.RawFrameId DESC
    ) AS reading
    CROSS APPLY (
        SELECT CASE
            WHEN reading.RawFrameId IS NULL THEN 0
            WHEN currentLoad.TripId IS NULL THEN 1
            WHEN currentLoad.EndedAtLocal IS NULL AND
                (reading.TripId = currentLoad.TripId OR
                    (reading.TripId IS NULL AND reading.BootId = currentLoad.BootId
                        AND reading.DeviceAtLocal >= currentLoad.StartedAtLocal)) THEN 1
            WHEN reading.TripId IS NULL AND
                (reading.DeviceAtLocal > currentLoad.EndedAtLocal OR
                    (reading.DeviceAtLocal = currentLoad.EndedAtLocal AND reading.BootId = currentLoad.BootId
                        AND reading.SequenceNo > currentLoad.EndSequenceNo)) THEN 1
            ELSE 0 END
    ) AS latest (IsCurrent)
    OUTER APPLY (
        SELECT TOP (1) t.EndedAtLocal, t.TotalPeople, t.TotalKg
        FROM dbo.ScaleTrip AS t
        WHERE t.FeedId = bay.FeedId AND t.EndedAtLocal IS NOT NULL
        ORDER BY t.EndedAtLocal DESC, t.TripId DESC
    ) AS completed
    ORDER BY bay.BayNumber;

    SELECT reading.RawFrameId, bay.BayNumber, bay.FeedName, CONVERT(varchar(1), reading.FeedType) AS FeedType,
        reading.DeviceAtLocal, reading.WeightKg, reading.People, reading.CarKg, reading.CarPeople
    FROM @Bays AS bay
    CROSS APPLY (
        SELECT TOP (8) r.RawFrameId, r.FeedType, r.DeviceAtLocal, r.WeightKg, r.People, r.CarKg, r.CarPeople
        FROM dbo.ScaleReading AS r
        WHERE r.FeedId = bay.FeedId
        ORDER BY r.RawFrameId DESC
    ) AS reading
    ORDER BY reading.RawFrameId DESC;

    SELECT trip.TripId, bay.BayNumber, trip.EndedAtLocal, trip.TotalKg, trip.TotalPeople
    FROM @Bays AS bay
    JOIN dbo.ScaleTrip AS trip ON trip.FeedId = bay.FeedId
    WHERE trip.EndedAtLocal >= @FromLocal AND trip.EndedAtLocal < @ToLocal
    ORDER BY trip.EndedAtLocal, trip.TripId;
END;
