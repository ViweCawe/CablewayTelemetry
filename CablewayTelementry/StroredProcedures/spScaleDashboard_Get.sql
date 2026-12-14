CREATE PROCEDURE dbo.spScaleDashboard_Get
    @TopFeedName nvarchar(80),
    @LowerFeedName nvarchar(80),
    @FromLocal datetime2(0),
    @ToLocal datetime2(0),
    @LowerSecondaryFeedName nvarchar(80) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Stations table
    (
        Position tinyint NOT NULL PRIMARY KEY,
        Station varchar(5) NOT NULL,
        FeedName nvarchar(80) NOT NULL,
        FeedId int NULL,
        IsCabinSource bit NOT NULL
    );

    INSERT @Stations (Position, Station, FeedName, FeedId, IsCabinSource)
    SELECT station.Position, station.Station, station.FeedName, feed.FeedId, station.IsCabinSource
    FROM (VALUES
        (1, 'Top', @TopFeedName, 1),
        (2, 'Lower', @LowerFeedName, 1),
        (3, 'Lower', NULLIF(@LowerSecondaryFeedName, ''), 0)
    ) AS station (Position, Station, FeedName, IsCabinSource)
    LEFT JOIN dbo.ScaleFeed AS feed ON feed.FeedName = station.FeedName
    WHERE station.FeedName IS NOT NULL
        AND (station.IsCabinSource = 1 OR station.FeedName NOT IN (@TopFeedName, @LowerFeedName));

    SELECT station.Station, station.FeedName, station.FeedId,
        CASE WHEN station.FeedId IS NULL THEN 'Feed not registered'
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
    FROM @Stations AS station
    OUTER APPLY (
        SELECT TOP (1) t.TripId, t.BootId, t.StartedAtLocal, t.EndedAtLocal, t.EndSequenceNo, t.RatedCapacityKg
        FROM dbo.ScaleTrip AS t
        WHERE t.FeedId = station.FeedId
        ORDER BY t.StartedAtLocal DESC, t.TripId DESC
    ) AS currentLoad
    OUTER APPLY (
        SELECT TOP (1) r.RawFrameId, r.TripId, r.BootId, r.SequenceNo, r.DeviceAtLocal, r.CarPeople, r.CarKg
        FROM dbo.ScaleReading AS r
        WHERE r.FeedId = station.FeedId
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
        WHERE t.FeedId = station.FeedId AND t.EndedAtLocal IS NOT NULL
        ORDER BY t.EndedAtLocal DESC, t.TripId DESC
    ) AS completed
    WHERE station.IsCabinSource = 1
    ORDER BY station.Position;

    SELECT reading.RawFrameId, station.Station, station.FeedName, CONVERT(varchar(1), reading.FeedType) AS FeedType,
        reading.DeviceAtLocal, reading.WeightKg, reading.People, reading.CarKg, reading.CarPeople
    FROM @Stations AS station
    CROSS APPLY (
        SELECT TOP (8) r.RawFrameId, r.FeedType, r.DeviceAtLocal, r.WeightKg, r.People, r.CarKg, r.CarPeople
        FROM dbo.ScaleReading AS r
        WHERE r.FeedId = station.FeedId
        ORDER BY r.RawFrameId DESC
    ) AS reading
    ORDER BY reading.RawFrameId DESC;

    SELECT trip.TripId, station.Station, trip.EndedAtLocal
    FROM @Stations AS station
    JOIN dbo.ScaleTrip AS trip ON trip.FeedId = station.FeedId
    WHERE station.IsCabinSource = 1
        AND trip.EndedAtLocal >= @FromLocal AND trip.EndedAtLocal < @ToLocal
    ORDER BY trip.EndedAtLocal, trip.TripId;
END;
