CREATE INDEX IX_ScaleReading_FeedDeviceTime
    ON dbo.ScaleReading (FeedId, DeviceAtLocal)
    INCLUDE (People, FeedType);
