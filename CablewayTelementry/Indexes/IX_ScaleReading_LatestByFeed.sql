CREATE INDEX IX_ScaleReading_LatestByFeed
    ON dbo.ScaleReading (FeedId, RawFrameId DESC)
    INCLUDE (TripId, FeedType, BootId, SequenceNo, DeviceAtLocal, WeightKg, People, CarKg, CarPeople);
