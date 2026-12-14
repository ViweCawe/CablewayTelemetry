CREATE INDEX IX_ScaleReading_CompletedCar
    ON dbo.ScaleReading (DeviceAtLocal, FeedId)
    INCLUDE (CarKg, CarPeople)
    WHERE RecordType = 'T';
