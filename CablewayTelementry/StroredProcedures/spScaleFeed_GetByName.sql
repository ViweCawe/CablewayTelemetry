CREATE PROCEDURE dbo.spScaleFeed_GetByName
    @FeedName nvarchar(80)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT HostAddress, TcpPort
    FROM dbo.ScaleFeed
    WHERE FeedName = @FeedName;
END;
