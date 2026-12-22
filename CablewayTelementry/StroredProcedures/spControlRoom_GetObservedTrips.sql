CREATE PROCEDURE dbo.spControlRoom_GetObservedTrips
    @FromLocal datetime2(0),
    @ToLocal datetime2(0),
    @TopFirstBandMin decimal(10,4),
    @LowerMax decimal(10,4),
    @CollectionStartLocal datetime2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    WITH Docks AS (
        SELECT ObservedAtLocal, TopCabin FROM (
            SELECT TOP (1) ObservedAtLocal, TopCabin
            FROM dbo.fnControlRoom_ConfirmedDocks(@FromLocal, @TopFirstBandMin, @LowerMax)
            WHERE @CollectionStartLocal IS NULL OR ObservedAtLocal >= @CollectionStartLocal
            ORDER BY ObservedAtLocal DESC
        ) AS prior
        UNION ALL
        SELECT ObservedAtLocal, TopCabin
        FROM dbo.fnControlRoom_ConfirmedDocks(@ToLocal, @TopFirstBandMin, @LowerMax)
        WHERE ObservedAtLocal >= @FromLocal
            AND (@CollectionStartLocal IS NULL OR ObservedAtLocal >= @CollectionStartLocal)
    ),
    Swaps AS (
        SELECT ObservedAtLocal, TopCabin,
            LAG(TopCabin) OVER (ORDER BY ObservedAtLocal) AS PreviousTopCabin
        FROM Docks
    )
    SELECT DATEPART(hour, ObservedAtLocal) AS [Hour], COUNT(*) AS Trips
    FROM Swaps
    WHERE ObservedAtLocal >= @FromLocal AND TopCabin <> PreviousTopCabin
    GROUP BY DATEPART(hour, ObservedAtLocal)
    ORDER BY [Hour];

    SELECT TOP (1) dock.ObservedAtLocal, topCabin.CabinName AS TopCabinName,
        lowerCabin.CabinName AS LowerCabinName,
        (SELECT MAX(observation.ObservedAtLocal) FROM dbo.CabinPositionObservation AS observation
         WHERE observation.ObservedAtLocal < @ToLocal
           AND (@CollectionStartLocal IS NULL OR observation.ObservedAtLocal >= @CollectionStartLocal)) AS LatestObservationAtLocal,
        topCabin.CabinId AS TopCabinId, lowerCabin.CabinId AS LowerCabinId
    FROM dbo.fnControlRoom_ConfirmedDocks(@ToLocal, @TopFirstBandMin, @LowerMax) AS dock
    JOIN dbo.Cabin AS topCabin ON topCabin.CabinId = dock.TopCabin
    JOIN dbo.Cabin AS lowerCabin ON lowerCabin.CabinId = 3 - dock.TopCabin
    WHERE @CollectionStartLocal IS NULL OR dock.ObservedAtLocal >= @CollectionStartLocal
    ORDER BY dock.ObservedAtLocal DESC;
END;
