CREATE VIEW dbo.vwScaleCarLoads
AS
    SELECT r.RawFrameId, r.FeedId, f.FeedName, f.StationName,
        r.BootId, r.SequenceNo, r.CarStartedAtLocal, r.DeviceAtLocal AS CarEndedAtLocal, a.ReceivedAtUtc,
        DATEADD(hour, DATEDIFF(hour, CONVERT(datetime2(0), '2000-01-01'), r.DeviceAtLocal),
            CONVERT(datetime2(0), '2000-01-01')) AS HourStartLocal,
        r.CarKg, r.CarPeople, r.PercentUsed, r.MaxKg, r.MaxPeople, r.GroupCount,
        r.GroupsA, r.GroupsB, r.ManualNetPeople, r.UndoCount, r.LostCount, r.DiscardedCount, r.IsPartial,
        cap.ReportingCapacityKg,
        CONVERT(decimal(12,2), 100.0 * r.CarKg / cap.ReportingCapacityKg) AS ReportingCapacityUsedPct,
        cap.ReportingCapacityKg - r.CarKg AS ReportingHeadroomKg,
        CASE WHEN r.CarKg > cap.ReportingCapacityKg THEN 'Above'
             WHEN r.CarKg = cap.ReportingCapacityKg THEN 'At'
             ELSE 'Below' END AS ReportingCapacityStatus,
        CONVERT(bit, CASE WHEN r.CarKg >= r.MaxKg THEN 1 ELSE 0 END) AS IndicatorMaxReached
    FROM dbo.ScaleReading AS r
    JOIN dbo.ScaleFeed AS f ON f.FeedId = r.FeedId
    JOIN dbo.ScaleRawFrame AS a ON a.RawFrameId = r.RawFrameId
    CROSS JOIN (VALUES (CONVERT(decimal(12,3), 5500))) AS cap (ReportingCapacityKg)
    WHERE r.RecordType = 'T';
