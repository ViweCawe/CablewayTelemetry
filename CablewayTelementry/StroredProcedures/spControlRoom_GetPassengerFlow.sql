CREATE PROCEDURE dbo.spControlRoom_GetPassengerFlow
    @FromLocal datetime2(0),
    @ToLocal datetime2(0),
    @TopFirstBandMin decimal(10,4),
    @LowerMax decimal(10,4),
    @CollectionStartLocal datetime2(0),
    @Bay1FeedId int = NULL,
    @Bay2FeedId int = NULL,
    @Bay3FeedId int = NULL
AS
BEGIN
    SET NOCOUNT ON;

    WITH DockHistory AS (
        SELECT ObservedAtLocal, TopCabin,
            LAG(TopCabin) OVER (ORDER BY ObservedAtLocal) AS PreviousTopCabin
        FROM dbo.fnControlRoom_ConfirmedDocks(@ToLocal, @TopFirstBandMin, @LowerMax)
        WHERE ObservedAtLocal >= @CollectionStartLocal
    ),
    BoardingWindows AS (
        SELECT ObservedAtLocal AS ArrivedAtLocal, TopCabin,
            LAG(ObservedAtLocal) OVER (ORDER BY ObservedAtLocal) AS PreviousArrivalAtLocal,
            PreviousTopCabin
        FROM DockHistory
        WHERE PreviousTopCabin IS NULL OR TopCabin <> PreviousTopCabin
    ),
    BayEstimates AS (
        SELECT movement.ArrivedAtLocal, movement.TopCabin, bay.Number,
            CASE
                WHEN scale.People >= 0 THEN scale.People
                WHEN scale.People IS NULL AND emptyLoad.Reported = 1 THEN CONVERT(bigint, 0)
            END AS People,
            CASE WHEN scale.People IS NOT NULL OR emptyLoad.Reported = 1 THEN scale.Crossings END AS Crossings
        FROM BoardingWindows AS movement
        CROSS JOIN (VALUES (1, @Bay1FeedId), (2, @Bay2FeedId), (3, @Bay3FeedId)) AS bay (Number, FeedId)
        OUTER APPLY (
            SELECT SUM(CONVERT(bigint, r.People)) AS People,
                COUNT_BIG(CASE WHEN r.FeedType = 'C' THEN 1 END) AS Crossings
            FROM dbo.ScaleReading AS r
            WHERE r.FeedId = bay.FeedId
              AND r.DeviceAtLocal > movement.PreviousArrivalAtLocal
              AND r.DeviceAtLocal <= movement.ArrivedAtLocal
        ) AS scale
        OUTER APPLY (
            SELECT TOP (1) 1 AS Reported
            FROM dbo.ScaleTrip AS t
            WHERE scale.People IS NULL AND t.FeedId = bay.FeedId
              AND t.EndedAtLocal > movement.PreviousArrivalAtLocal
              AND t.EndedAtLocal <= movement.ArrivedAtLocal
              AND t.TotalPeople = 0 AND t.TotalKg = 0
        ) AS emptyLoad
        WHERE movement.PreviousTopCabin IS NOT NULL AND movement.ArrivedAtLocal >= @FromLocal
    ),
    MovementEstimates AS (
        SELECT ArrivedAtLocal, TopCabin,
            MAX(CASE WHEN Number = 1 THEN People END) AS Bay1People,
            MAX(CASE WHEN Number = 2 THEN People END) AS Bay2People,
            MAX(CASE WHEN Number = 3 THEN People END) AS DownPeople,
            SUM(CASE WHEN Number IN (1, 2) THEN Crossings END) AS UpCrossings,
            MAX(CASE WHEN Number = 3 THEN Crossings END) AS DownCrossings
        FROM BayEstimates
        GROUP BY ArrivedAtLocal, TopCabin
    )
    SELECT ArrivedAtLocal,
        CASE
            WHEN Bay1People > 0 AND Bay2People > 0 THEN NULL
            WHEN Bay1People > 0 THEN Bay1People
            WHEN Bay2People > 0 THEN Bay2People
            ELSE COALESCE(Bay1People, Bay2People)
        END AS UpPeople, DownPeople,
        CONVERT(bit, CASE WHEN Bay1People > 0 AND Bay2People > 0 THEN 1 ELSE 0 END) AS LowerBaysConflict,
        UpCrossings, DownCrossings, upCabin.CabinName AS UpCabinName, downCabin.CabinName AS DownCabinName
    FROM MovementEstimates
    LEFT JOIN dbo.Cabin AS upCabin ON upCabin.CabinId = MovementEstimates.TopCabin
    LEFT JOIN dbo.Cabin AS downCabin ON downCabin.CabinId = 3 - MovementEstimates.TopCabin
    ORDER BY ArrivedAtLocal;
END;
