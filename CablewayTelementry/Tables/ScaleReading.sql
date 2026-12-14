CREATE TABLE dbo.ScaleReading
(
    RawFrameId bigint NOT NULL CONSTRAINT PK_ScaleReading PRIMARY KEY,
    FeedId int NOT NULL,
    TripId bigint NULL,
    FeedType char(1) NOT NULL,
    BootId bigint NOT NULL,
    SequenceNo bigint NOT NULL,
    DeviceAtLocal datetime2(0) NOT NULL,
    CrossingNumber int NULL,
    WeightKg decimal(12,3) NOT NULL,
    People int NOT NULL,
    CarKg decimal(12,3) NOT NULL,
    CarPeople int NOT NULL,

    CONSTRAINT FK_ScaleReading_RawFrame FOREIGN KEY (RawFrameId) REFERENCES dbo.ScaleRawFrame (RawFrameId),
    CONSTRAINT FK_ScaleReading_Feed FOREIGN KEY (FeedId) REFERENCES dbo.ScaleFeed (FeedId),
    CONSTRAINT FK_ScaleReading_Trip FOREIGN KEY (TripId) REFERENCES dbo.ScaleTrip (TripId),
    CONSTRAINT UQ_ScaleReading_Transmission UNIQUE (FeedId, BootId, SequenceNo),
    CONSTRAINT CK_ScaleReading_FeedType CHECK (FeedType IN ('C', 'M'))
);
