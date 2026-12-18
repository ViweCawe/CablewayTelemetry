CREATE PROCEDURE dbo.spControlRoom_ImportPositions
    @Observations nvarchar(max)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    INSERT dbo.CabinPositionObservation (ObservedAtLocal, CabinOneMetres, CabinTwoMetres)
    SELECT source.ObservedAtLocal, source.CabinOneMetres, source.CabinTwoMetres
    FROM (
        SELECT DISTINCT ObservedAtLocal, CabinOneMetres, CabinTwoMetres
        FROM OPENJSON(@Observations)
        WITH (ObservedAtLocal datetime2(0), CabinOneMetres decimal(10,4), CabinTwoMetres decimal(10,4))
    ) AS source
    WHERE NOT EXISTS (
        SELECT 1 FROM dbo.CabinPositionObservation AS target WITH (UPDLOCK, HOLDLOCK)
        WHERE target.ObservedAtLocal = source.ObservedAtLocal AND target.CabinOneMetres = source.CabinOneMetres
            AND target.CabinTwoMetres = source.CabinTwoMetres
    );
END;
