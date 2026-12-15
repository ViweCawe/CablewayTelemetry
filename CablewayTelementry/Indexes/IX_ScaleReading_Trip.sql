CREATE INDEX IX_ScaleReading_Trip
    ON dbo.ScaleReading (TripId, SequenceNo, RawFrameId)
    INCLUDE (DeviceAtLocal, FeedType, CrossingNumber, WeightKg, People, CarKg, CarPeople)
    WHERE TripId IS NOT NULL;
