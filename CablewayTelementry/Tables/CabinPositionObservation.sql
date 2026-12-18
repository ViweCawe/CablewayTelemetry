CREATE TABLE dbo.CabinPositionObservation
(
    ObservedAtLocal datetime2(0) NOT NULL,
    CabinOneMetres decimal(10,4) NOT NULL,
    CabinTwoMetres decimal(10,4) NOT NULL,
    CONSTRAINT PK_CabinPositionObservation PRIMARY KEY (ObservedAtLocal, CabinOneMetres, CabinTwoMetres)
);
