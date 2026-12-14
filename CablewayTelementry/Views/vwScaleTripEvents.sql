CREATE VIEW dbo.vwScaleTripEvents
AS
    SELECT r.RawFrameId, f.FeedId, r.FeedName, r.ReceivedAtUtc,
        CONVERT(char(1), SUBSTRING(r.RawBytes, 1, 1)) AS FeedType,
        CONVERT(varchar(max), r.RawBytes) AS IncomingLine
    FROM dbo.ScaleRawFrame AS r
    LEFT JOIN dbo.ScaleFeed AS f ON f.FeedName = r.FeedName
    WHERE SUBSTRING(r.RawBytes, 1, 2) IN (0x422C, 0x542C);
