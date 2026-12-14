CREATE VIEW dbo.vwScaleHourlyTrips
AS
    SELECT FeedId, FeedName, HourStartLocal, COUNT_BIG(*) AS Trips,
        SUM(TotalKg) AS TotalKg,
        SUM(CONVERT(bigint, TotalPeople)) AS TotalPeople,
        AVG(TotalKg) AS AverageKgPerTrip,
        AVG(CONVERT(decimal(19,3), TotalPeople)) AS AveragePeoplePerTrip,
        COUNT_BIG(CASE WHEN AtOrAbove5525Kg = 1 THEN 1 END) AS TripsAtOrAbove5525Kg
    FROM dbo.vwScaleCarLoads
    GROUP BY FeedId, FeedName, HourStartLocal;
