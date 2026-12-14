CREATE PROCEDURE [dbo].[spScaleRawFrame_Insert]
    @FeedName NVARCHAR(80),
    @RawBytes VARBINARY(MAX),
    @ReceivedAtUtc DATETIME2(3) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    INSERT INTO [dbo].[ScaleRawFrame] ([FeedName], [RawBytes], [ReceivedAtUtc])
    OUTPUT INSERTED.[RawFrameId]
    VALUES (@FeedName, @RawBytes, COALESCE(@ReceivedAtUtc, SYSUTCDATETIME()));
END;