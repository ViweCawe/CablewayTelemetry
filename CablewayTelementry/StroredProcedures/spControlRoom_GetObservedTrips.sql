CREATE PROCEDURE dbo.spControlRoom_GetObservedTrips
    @FromLocal datetime2(0),
    @ToLocal datetime2(0),
    @TopFirstBandMin decimal(10,4),
    @LowerMax decimal(10,4)
AS
BEGIN
    SET NOCOUNT ON;

    WITH Classified AS (
        SELECT ObservedAtLocal,
            CASE WHEN CabinTwoMetres BETWEEN 0 AND @LowerMax AND
                ((CabinOneMetres >= @TopFirstBandMin AND CabinOneMetres < 1200) OR
                    (CabinOneMetres >= 1201 AND CabinOneMetres < 1202)) THEN 1
                 WHEN CabinOneMetres BETWEEN 0 AND @LowerMax AND
                ((CabinTwoMetres >= @TopFirstBandMin AND CabinTwoMetres < 1200) OR
                    (CabinTwoMetres >= 1201 AND CabinTwoMetres < 1202)) THEN 2
            END AS TopCabin
        FROM dbo.CabinPositionObservation
        WHERE ObservedAtLocal < @ToLocal
    ),
    PriorDock AS (
        SELECT TOP (1) ObservedAtLocal, MIN(TopCabin) AS TopCabin
        FROM Classified
        WHERE ObservedAtLocal < @FromLocal AND TopCabin IS NOT NULL
        GROUP BY ObservedAtLocal
        HAVING MIN(TopCabin) = MAX(TopCabin)
        ORDER BY ObservedAtLocal DESC
    ),
    Docks AS (
        SELECT ObservedAtLocal, TopCabin FROM PriorDock
        UNION ALL
        SELECT ObservedAtLocal, MIN(TopCabin)
        FROM Classified
        WHERE ObservedAtLocal >= @FromLocal AND TopCabin IS NOT NULL
        GROUP BY ObservedAtLocal
        HAVING MIN(TopCabin) = MAX(TopCabin)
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
END;
