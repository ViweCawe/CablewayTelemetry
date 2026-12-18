CREATE FUNCTION dbo.fnControlRoom_ConfirmedDocks
(
    @ToLocal datetime2(0),
    @TopFirstBandMin decimal(10,4),
    @LowerMax decimal(10,4)
)
RETURNS TABLE
AS
RETURN
(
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
    )
    SELECT ObservedAtLocal, CONVERT(tinyint, MIN(TopCabin)) AS TopCabin
    FROM Classified
    WHERE TopCabin IS NOT NULL
    GROUP BY ObservedAtLocal
    HAVING MIN(TopCabin) = MAX(TopCabin)
);
