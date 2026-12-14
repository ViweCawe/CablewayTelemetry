CREATE PROCEDURE dbo.spScaleReading_Backfill
    @FeedName nvarchar(80),
    @FromRawFrameId bigint = 1,
    @ThroughRawFrameId bigint = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @ThroughRawFrameId IS NULL
        SELECT @ThroughRawFrameId = MAX(RawFrameId)
        FROM dbo.ScaleRawFrame WHERE FeedName = @FeedName;

    DECLARE @RawFrameId bigint;
    DECLARE frames CURSOR LOCAL FAST_FORWARD FOR
        SELECT RawFrameId
        FROM dbo.ScaleRawFrame
        WHERE FeedName = @FeedName AND RawFrameId BETWEEN @FromRawFrameId AND @ThroughRawFrameId
        ORDER BY RawFrameId;

    OPEN frames;
    FETCH NEXT FROM frames INTO @RawFrameId;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        EXEC dbo.spScaleReading_ClassifyRawFrame @RawFrameId = @RawFrameId;
        FETCH NEXT FROM frames INTO @RawFrameId;
    END;
    CLOSE frames;
    DEALLOCATE frames;
END;
