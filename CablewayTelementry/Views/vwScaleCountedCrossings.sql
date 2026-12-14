CREATE VIEW dbo.vwScaleCountedCrossings
AS
    SELECT r.RawFrameId, r.TripId, r.FeedId, f.FeedName, r.FeedType, r.SequenceNo,
        r.DeviceAtLocal, r.CrossingNumber, r.WeightKg, r.People, r.CarKg, r.CarPeople, t.MaxKg
    FROM dbo.ScaleReading AS r
    JOIN dbo.ScaleFeed AS f ON f.FeedId = r.FeedId
    LEFT JOIN dbo.ScaleTrip AS t ON t.TripId = r.TripId
    WHERE r.FeedType = 'C';
