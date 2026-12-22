CREATE PROCEDURE dbo.spScaleDashboard_Get
    @Bay1FeedName nvarchar(80),
    @Bay2FeedName nvarchar(80),
    @Bay3FeedName nvarchar(80),
    @FromLocal datetime2(0),
    @ToLocal datetime2(0),
    @DayLocal date,
    @IsLive bit
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Start datetime2(0) = @DayLocal, @End datetime2(0) = DATEADD(day, 1, @DayLocal);
    DECLARE @Bays table (BayNumber int PRIMARY KEY, FeedName nvarchar(80) NOT NULL, FeedId int NULL);

    INSERT @Bays (BayNumber, FeedName, FeedId)
    SELECT bay.BayNumber, COALESCE(exactFeed.FeedName, spaced.FeedName, bay.FeedName),
        COALESCE(exactFeed.FeedId, spaced.FeedId)
    FROM (VALUES (1, @Bay1FeedName), (2, @Bay2FeedName), (3, @Bay3FeedName)) AS bay (BayNumber, FeedName)
    LEFT JOIN dbo.ScaleFeed AS exactFeed ON exactFeed.FeedName = bay.FeedName
    OUTER APPLY (
        SELECT MAX(f.FeedId) AS FeedId, MAX(f.FeedName) AS FeedName
        FROM dbo.ScaleFeed AS f
        WHERE exactFeed.FeedId IS NULL AND REPLACE(f.FeedName, ' ', '') = REPLACE(bay.FeedName, ' ', '')
        HAVING COUNT(*) = 1
    ) AS spaced;

    -- A configured feed can represent only one physical bay.
    UPDATE bay SET FeedId = NULL
    FROM @Bays AS bay
    WHERE (SELECT COUNT(*) FROM @Bays AS other WHERE other.FeedId = bay.FeedId) > 1;

    SELECT bay.BayNumber, bay.FeedName, bay.FeedId,
        CASE WHEN bay.FeedId IS NULL THEN 'Feed not registered'
             WHEN currentLoad.TripId IS NULL AND reading.RawFrameId IS NULL AND completed.TripId IS NULL THEN 'Awaiting data'
             WHEN latest.IsCurrent = 1 OR (currentLoad.TripId IS NOT NULL AND currentLoad.EndedAtLocal IS NULL)
                 THEN 'Boarding'
             ELSE 'Ready' END AS LoadStatus,
        CASE WHEN latest.IsCurrent = 1 THEN reading.CarPeople
             WHEN currentLoad.TripId IS NOT NULL OR completed.TripId IS NOT NULL THEN 0 END AS CarPeople,
        CASE WHEN latest.IsCurrent = 1 THEN reading.CarKg
             WHEN currentLoad.TripId IS NOT NULL OR completed.TripId IS NOT NULL THEN CONVERT(decimal(12,3), 0) END AS CarKg,
        COALESCE(currentLoad.RatedCapacityKg, CONVERT(decimal(12,3), 5525)) AS RatedCapacityKg,
        COALESCE(currentLoad.MaxPeople, completed.MaxPeople, 65) AS MaxPeople,
        reading.DeviceAtLocal AS LastReadingAtLocal, reading.WeightKg AS LastWeightKg,
        reading.People AS LastPeople, CONVERT(varchar(1), reading.FeedType) AS LastReadingType,
        completed.EndedAtLocal AS PreviousDepartureAtLocal,
        completed.TotalPeople AS PreviousPeople, completed.TotalKg AS PreviousKg
    FROM @Bays AS bay
    OUTER APPLY (
        SELECT TOP (1) t.TripId, t.BootId, t.StartedAtLocal, t.EndSequenceNo,
            CASE WHEN @IsLive = 1 OR t.EndedAtLocal < @End THEN t.EndedAtLocal END AS EndedAtLocal,
            t.RatedCapacityKg, t.MaxPeople
        FROM dbo.ScaleTrip AS t
        WHERE t.FeedId = bay.FeedId AND (@IsLive = 1 OR (t.StartedAtLocal < @End AND
            (t.StartedAtLocal >= @Start OR t.EndedAtLocal >= @Start)))
        ORDER BY t.StartedAtLocal DESC, t.TripId DESC
    ) AS currentLoad
    OUTER APPLY (
        SELECT TOP (1) r.RawFrameId, r.TripId, r.BootId, r.SequenceNo, r.DeviceAtLocal,
            r.CarPeople, r.CarKg, r.WeightKg, r.People, r.FeedType
        FROM dbo.ScaleReading AS r
        WHERE r.FeedId = bay.FeedId AND (@IsLive = 1 OR (r.DeviceAtLocal >= @Start AND r.DeviceAtLocal < @End))
        ORDER BY r.RawFrameId DESC
    ) AS reading
    CROSS APPLY (
        SELECT CASE
            WHEN reading.RawFrameId IS NULL THEN 0
            WHEN currentLoad.TripId IS NULL THEN 1
            WHEN currentLoad.EndedAtLocal IS NULL AND
                (reading.TripId = currentLoad.TripId OR (reading.TripId IS NULL AND reading.BootId = currentLoad.BootId
                    AND reading.DeviceAtLocal >= currentLoad.StartedAtLocal)) THEN 1
            WHEN reading.TripId IS NULL AND
                (reading.DeviceAtLocal > currentLoad.EndedAtLocal OR
                    (reading.DeviceAtLocal = currentLoad.EndedAtLocal AND reading.BootId = currentLoad.BootId
                        AND reading.SequenceNo > currentLoad.EndSequenceNo)) THEN 1
            ELSE 0 END
    ) AS latest (IsCurrent)
    OUTER APPLY (
        SELECT TOP (1) t.TripId, t.EndedAtLocal, t.TotalPeople, t.TotalKg, t.MaxPeople
        FROM dbo.ScaleTrip AS t
        WHERE t.FeedId = bay.FeedId AND t.EndedAtLocal IS NOT NULL
            AND (@IsLive = 1 OR (t.EndedAtLocal >= @Start AND t.EndedAtLocal < @End))
        ORDER BY t.EndedAtLocal DESC, t.TripId DESC
    ) AS completed
    ORDER BY bay.BayNumber;

    SELECT trip.TripId, bay.BayNumber, trip.EndedAtLocal, trip.TotalKg, trip.TotalPeople
    FROM @Bays AS bay
    JOIN dbo.ScaleTrip AS trip ON trip.FeedId = bay.FeedId
    WHERE trip.EndedAtLocal >= @FromLocal AND trip.EndedAtLocal < @ToLocal
    ORDER BY trip.EndedAtLocal, trip.TripId;

    WITH LoadEvents AS (
        SELECT t.TripId, bay.BayNumber, t.StartedAtLocal AS AtLocal,
            CONVERT(varchar(1), CASE WHEN t.BeginObserved = 1 THEN 'B' ELSE 'S' END) AS EventType,
            CONVERT(decimal(12,3), NULL) AS TotalKg, CONVERT(int, NULL) AS TotalPeople
        FROM @Bays AS bay
        JOIN dbo.ScaleTrip AS t ON t.FeedId = bay.FeedId
        WHERE t.StartedAtLocal >= @Start AND t.StartedAtLocal < @End
        UNION ALL
        SELECT t.TripId, bay.BayNumber, t.EndedAtLocal, 'T', t.TotalKg, t.TotalPeople
        FROM @Bays AS bay
        JOIN dbo.ScaleTrip AS t ON t.FeedId = bay.FeedId
        WHERE t.EndedAtLocal >= @Start AND t.EndedAtLocal < @End
    ),
    RankedEvents AS (
        SELECT TripId, BayNumber, AtLocal, EventType, TotalKg, TotalPeople,
            ROW_NUMBER() OVER (PARTITION BY BayNumber
                ORDER BY AtLocal DESC, CASE WHEN EventType = 'T' THEN 1 ELSE 0 END, TripId DESC) AS EventRank
        FROM LoadEvents
    )
    SELECT TripId, BayNumber, AtLocal, EventType, TotalKg, TotalPeople
    FROM RankedEvents
    WHERE EventRank <= 18
    ORDER BY AtLocal DESC, CASE WHEN EventType = 'T' THEN 1 ELSE 0 END, TripId DESC;

    SELECT DATEPART(hour, reading.DeviceAtLocal) AS [Hour],
        SUM(CASE WHEN bay.BayNumber IN (1, 2) THEN CONVERT(bigint, reading.People) ELSE 0 END) AS UpPeople,
        SUM(CASE WHEN bay.BayNumber = 3 THEN CONVERT(bigint, reading.People) ELSE 0 END) AS DownPeople
    FROM @Bays AS bay
    JOIN dbo.ScaleReading AS reading ON reading.FeedId = bay.FeedId
    WHERE reading.FeedType IN ('C', 'M')
      AND reading.DeviceAtLocal >= @Start AND reading.DeviceAtLocal < @End
    GROUP BY DATEPART(hour, reading.DeviceAtLocal)
    ORDER BY [Hour];
END;
