CREATE VIEW dbo.vwScaleLiveReadings
AS
    SELECT r.RawFrameId, r.FeedId, f.FeedName, r.TripId,
        CASE WHEN r.TripId IS NULL THEN r.SequenceNo
             ELSE ROW_NUMBER() OVER (
                PARTITION BY r.FeedId, r.TripId ORDER BY r.SequenceNo, r.RawFrameId
             )
        END AS ReadingNumber,
        r.FeedType, r.DeviceAtLocal, r.WeightKg, r.People, r.CarKg, r.CarPeople
    FROM dbo.ScaleReading AS r
    JOIN dbo.ScaleFeed AS f ON f.FeedId = r.FeedId;
