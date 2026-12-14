CREATE TABLE dbo.ScaleReading
(
    RawFrameId bigint NOT NULL,
    FeedId int NOT NULL,
    RecordType char(1) NOT NULL,
    BootId bigint NOT NULL,
    SequenceNo bigint NOT NULL,
    DeviceAtLocal datetime2(0) NOT NULL,
    Lane int NOT NULL,

    CrossingNumber int NULL,
    Direction char(1) NULL,
    CrossingKg decimal(12,3) NULL,
    PeopleCounted int NULL,
    ManualPeopleDelta int NULL,
    ManualKg decimal(12,3) NULL,

    CarKg decimal(12,3) NULL,
    CarPeople int NULL,
    PercentUsed decimal(9,3) NULL,
    CarStartedAtLocal datetime2(0) NULL,
    MaxKg decimal(12,3) NULL,
    MaxPeople int NULL,

    GroupCount int NULL,
    GroupsA int NULL,
    GroupsB int NULL,
    ManualNetPeople int NULL,
    UndoCount int NULL,
    LostCount int NULL,
    DiscardedCount int NULL,
    IsPartial bit NULL,

    CONSTRAINT PK_ScaleReading PRIMARY KEY (RawFrameId),
    CONSTRAINT FK_ScaleReading_RawFrame FOREIGN KEY (RawFrameId)
        REFERENCES dbo.ScaleRawFrame (RawFrameId),
    CONSTRAINT FK_ScaleReading_Feed FOREIGN KEY (FeedId)
        REFERENCES dbo.ScaleFeed (FeedId),
    CONSTRAINT UQ_ScaleReading_Transmission UNIQUE (FeedId, BootId, SequenceNo),
    CONSTRAINT CK_ScaleReading_RecordType CHECK (RecordType IN ('C', 'L', 'M', 'S', 'B', 'T')),
    CONSTRAINT CK_ScaleReading_Sequence CHECK (SequenceNo > 0)
);
