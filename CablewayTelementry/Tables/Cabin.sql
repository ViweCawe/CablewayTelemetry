CREATE TABLE dbo.Cabin
(
    CabinId tinyint NOT NULL CONSTRAINT PK_Cabin PRIMARY KEY,
    CabinName nvarchar(80) NOT NULL,
    CONSTRAINT CK_Cabin_SourceChannel CHECK (CabinId IN (1, 2))
);
