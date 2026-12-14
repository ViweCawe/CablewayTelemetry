CREATE VIEW dbo.vwScaleCarLoads
AS
    SELECT t.TripId, t.FeedId, f.FeedName, t.StartedAtLocal, t.EndedAtLocal,
        DATEADD(hour, DATEDIFF(hour, CONVERT(datetime2(0), '2000-01-01'), t.EndedAtLocal),
            CONVERT(datetime2(0), '2000-01-01')) AS HourStartLocal,
        t.TotalKg, t.TotalPeople, t.MaxKg, t.RatedCapacityKg, t.CapacityUsedPct, t.IsPartial,
        CONVERT(decimal(12,2), t.TotalKg / NULLIF(t.TotalPeople, 0)) AS AverageKgPerPerson,
        CONVERT(bit, CASE WHEN t.TotalKg >= t.RatedCapacityKg THEN 1 ELSE 0 END) AS AtOrAbove5525Kg
    FROM dbo.ScaleTrip AS t
    JOIN dbo.ScaleFeed AS f ON f.FeedId = t.FeedId
    WHERE t.EndedAtLocal IS NOT NULL;
