CREATE VIEW dbo.vwScaleCountedCrossings
AS
    SELECT r.RawFrameId, f.FeedName, r.RecordType, r.SequenceNo, r.DeviceAtLocal,
        r.Lane, r.CrossingNumber AS GroupNumber, r.Direction, r.CrossingKg,
        r.PeopleCounted, r.CarKg AS CarKgAfter, r.CarPeople AS CarPeopleAfter,
        r.PercentUsed AS IndicatorPercentUsed
    FROM dbo.ScaleReading AS r
    JOIN dbo.ScaleFeed AS f ON f.FeedId = r.FeedId
    WHERE r.RecordType = 'C';
