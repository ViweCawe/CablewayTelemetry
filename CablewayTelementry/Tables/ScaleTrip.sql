CREATE TABLE dbo.ScaleTrip
(
    TripId bigint IDENTITY(1,1) NOT NULL CONSTRAINT PK_ScaleTrip PRIMARY KEY,
    FeedId int NOT NULL,
    BootId bigint NOT NULL,
    StartedAtLocal datetime2(0) NOT NULL,
    EndedAtLocal datetime2(0) NULL,
    EndSequenceNo bigint NULL,
    TotalKg decimal(12,3) NULL,
    TotalPeople int NULL,
    MaxKg decimal(12,3) NOT NULL,
    MaxPeople int NULL,
    BeginObserved bit NULL,
    RatedCapacityKg AS CONVERT(decimal(12,3), 5525),
    CapacityUsedPct AS CONVERT(decimal(12,2), (TotalKg * 100.0) / 5525.0),
    IsPartial bit NULL,

    CONSTRAINT FK_ScaleTrip_Feed FOREIGN KEY (FeedId) REFERENCES dbo.ScaleFeed (FeedId),
    CONSTRAINT UQ_ScaleTrip_Start UNIQUE (FeedId, BootId, StartedAtLocal)
);
