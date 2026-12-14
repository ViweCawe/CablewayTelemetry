CREATE VIEW dbo.vwScaleHourlyTrips
AS
    SELECT FeedId, FeedName, StationName, HourStartLocal, COUNT_BIG(*) AS Trips,
        SUM(CarKg) AS TotalKg, SUM(CONVERT(bigint, CarPeople)) AS TotalPeople,
        AVG(CarKg) AS AverageKgPerTrip, AVG(CONVERT(decimal(19,3), CarPeople)) AS AveragePeoplePerTrip,
        MAX(CarKg) AS HeaviestCarKg,
        COUNT_BIG(CASE WHEN ReportingCapacityStatus IN ('At', 'Above') THEN 1 END) AS TripsAtOrAbove5500Kg,
        COUNT_BIG(CASE WHEN ReportingCapacityStatus = 'Above' THEN 1 END) AS TripsAbove5500Kg,
        COUNT_BIG(CASE WHEN IndicatorMaxReached = 1 THEN 1 END) AS TripsAtOrAboveIndicatorMax,
        COUNT_BIG(CASE WHEN IsPartial = 1 THEN 1 END) AS PartialTrips
    FROM dbo.vwScaleCarLoads
    GROUP BY FeedId, FeedName, StationName, HourStartLocal;
