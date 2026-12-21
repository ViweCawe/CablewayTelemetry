CREATE VIEW dbo.vwCabinPosition
AS
SELECT observation.ObservedAtLocal, cabin.CabinId, cabin.CabinName, position.HeightMetres
FROM dbo.CabinPositionObservation AS observation
CROSS APPLY (VALUES (1, observation.CabinOneMetres), (2, observation.CabinTwoMetres))
    AS position (CabinId, HeightMetres)
JOIN dbo.Cabin AS cabin ON cabin.CabinId = position.CabinId;
