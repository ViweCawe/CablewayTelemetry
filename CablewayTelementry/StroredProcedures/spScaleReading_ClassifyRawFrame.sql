CREATE PROCEDURE dbo.spScaleReading_ClassifyRawFrame
    @RawFrameId bigint,
    @Outcome varchar(20) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @FeedName nvarchar(80), @Line varchar(max);
    SELECT @FeedName = FeedName, @Line = CONVERT(varchar(max), RawBytes)
    FROM dbo.ScaleRawFrame WHERE RawFrameId = @RawFrameId;

    SET @Outcome = 'RawFrameNotFound';
    IF @Line IS NULL
        RETURN;

    IF RIGHT(@Line, 2) = CHAR(13) + CHAR(10)
        SET @Line = LEFT(@Line, DATALENGTH(@Line) - 2);

    DECLARE @FeedType char(1) = LEFT(@Line, 1);
    SET @Outcome = 'RawOnly';
    IF SUBSTRING(@Line, 2, 1) <> ',' OR @FeedType NOT IN ('C', 'M', 'B', 'T')
        RETURN;

    DECLARE @Field table (Position int PRIMARY KEY, FieldValue varchar(max));
    INSERT @Field (Position, FieldValue)
    SELECT CONVERT(int, [key]) + 1, NULLIF(LTRIM(RTRIM(CONVERT(varchar(max), value))), '')
    FROM OPENJSON(N'["' + REPLACE(STRING_ESCAPE(CONVERT(nvarchar(max), @Line), 'json'), ',', '","') + N'"]');

    SET @Outcome = 'InvalidFrame';
    DECLARE @RequiredFields int = CASE @FeedType WHEN 'C' THEN 13 WHEN 'M' THEN 9 WHEN 'B' THEN 7 ELSE 19 END;
    IF (SELECT COUNT(*) FROM @Field WHERE Position <= @RequiredFields
        AND (FieldValue IS NOT NULL OR (@FeedType = 'C' AND Position = 10))) <> @RequiredFields
        RETURN;

    DECLARE @BootId bigint, @SequenceNo bigint, @At datetime2(0);
    DECLARE @StartedAt datetime2(0), @MaxKg decimal(12,3), @MaxPeople int, @IsPartial bit;
    DECLARE @CrossingNumber int, @WeightKg decimal(12,3), @People int, @CarKg decimal(12,3), @CarPeople int;

    SELECT
        @SequenceNo = TRY_CONVERT(bigint, MAX(CASE WHEN Position = 2 THEN FieldValue END)),
        @BootId = dbo.fnScaleNormalizeBootId(MAX(CASE WHEN Position = 3 AND LEN(FieldValue) <= 64 THEN FieldValue END)),
        @At = TRY_CONVERT(datetime2(0), MAX(CASE WHEN Position = 4 THEN FieldValue END), 126),
        @StartedAt = TRY_CONVERT(datetime2(0), MAX(CASE WHEN Position = 6 AND @FeedType = 'T' THEN FieldValue END), 126),
        @CrossingNumber = TRY_CONVERT(int, MAX(CASE WHEN Position = 6 AND @FeedType = 'C' THEN FieldValue END)),
        @WeightKg = TRY_CONVERT(decimal(12,3), MAX(CASE WHEN Position = CASE @FeedType WHEN 'C' THEN 8 WHEN 'M' THEN 7 END THEN FieldValue END)),
        @People = TRY_CONVERT(int, MAX(CASE WHEN Position = CASE @FeedType WHEN 'C' THEN 9 WHEN 'M' THEN 6 END THEN FieldValue END)),
        @CarKg = TRY_CONVERT(decimal(12,3), MAX(CASE WHEN Position = CASE @FeedType WHEN 'C' THEN 11 WHEN 'M' THEN 8 WHEN 'T' THEN 11 END THEN FieldValue END)),
        @CarPeople = TRY_CONVERT(int, MAX(CASE WHEN Position = CASE @FeedType WHEN 'C' THEN 12 WHEN 'M' THEN 9 WHEN 'T' THEN 10 END THEN FieldValue END)),
        @MaxKg = TRY_CONVERT(decimal(12,3), MAX(CASE WHEN Position = CASE @FeedType WHEN 'B' THEN 6 WHEN 'T' THEN 17 END THEN FieldValue END)),
        @MaxPeople = TRY_CONVERT(int, MAX(CASE WHEN Position = CASE @FeedType WHEN 'B' THEN 7 WHEN 'T' THEN 18 END THEN FieldValue END)),
        @IsPartial = TRY_CONVERT(bit, MAX(CASE WHEN Position = 19 AND FieldValue IN ('0', '1') THEN FieldValue END))
    FROM @Field;

    IF @SequenceNo IS NULL OR @SequenceNo <= 0 OR @BootId IS NULL OR @At IS NULL
        RETURN;

    IF @FeedType = 'B'
        SET @StartedAt = @At;

    IF (@FeedType IN ('C', 'M') AND (@WeightKg IS NULL OR @People IS NULL OR @CarKg IS NULL OR @CarPeople IS NULL))
        OR (@FeedType = 'C' AND @CrossingNumber IS NULL)
        OR (@FeedType = 'M' AND @People NOT IN (-1, 1))
        OR (@FeedType IN ('B', 'T') AND (@StartedAt IS NULL OR @StartedAt > @At OR @MaxKg IS NULL OR @MaxKg <= 0))
        OR (@FeedType = 'T' AND (@CarKg IS NULL OR @CarPeople IS NULL OR @IsPartial IS NULL))
        RETURN;

    IF @MaxPeople <= 0 SET @MaxPeople = NULL;

    BEGIN TRANSACTION;

    DECLARE @FeedId int, @TripId bigint;
    -- Serialize changes for the same feed while keeping other feeds independent.
    SELECT @FeedId = FeedId FROM dbo.ScaleFeed WITH (UPDLOCK, HOLDLOCK) WHERE FeedName = @FeedName;

    IF @FeedId IS NULL
    BEGIN
        SET @Outcome = 'FeedNotRegistered';
        COMMIT TRANSACTION;
        RETURN;
    END;

    SET @Outcome = 'AlreadyProcessed';
    IF @FeedType IN ('B', 'T')
    BEGIN
        SELECT @TripId = TripId
        FROM dbo.ScaleTrip
        WHERE FeedId = @FeedId AND BootId = @BootId AND StartedAtLocal = @StartedAt;

        IF @TripId IS NULL
        BEGIN
            INSERT dbo.ScaleTrip (FeedId, BootId, StartedAtLocal, MaxKg, MaxPeople, BeginObserved)
            VALUES (@FeedId, @BootId, @StartedAt, @MaxKg, @MaxPeople, CASE WHEN @FeedType = 'B' THEN 1 END);
            SET @TripId = CONVERT(bigint, SCOPE_IDENTITY());
            SET @Outcome = 'LoadOpened';
        END;

        IF @FeedType = 'B'
            UPDATE dbo.ScaleTrip SET BeginObserved = 1, MaxPeople = COALESCE(MaxPeople, @MaxPeople)
            WHERE TripId = @TripId AND (BeginObserved IS NULL OR MaxPeople IS NULL);

        IF @FeedType = 'T'
        BEGIN
            UPDATE dbo.ScaleTrip
            SET EndedAtLocal = @At, EndSequenceNo = @SequenceNo,
                TotalKg = @CarKg, TotalPeople = @CarPeople, MaxKg = @MaxKg,
                MaxPeople = COALESCE(@MaxPeople, MaxPeople), IsPartial = @IsPartial
            WHERE TripId = @TripId AND EndSequenceNo IS NULL;

            IF @@ROWCOUNT = 1
            BEGIN
                SET @Outcome = 'TripCompleted';
                -- A total includes its start time, so it can link rows collected before a B was seen.
                DECLARE @PreviousEndSequenceNo bigint;
                SELECT @PreviousEndSequenceNo = MAX(EndSequenceNo) FROM dbo.ScaleTrip
                WHERE FeedId = @FeedId AND BootId = @BootId AND EndSequenceNo < @SequenceNo;

                UPDATE r SET TripId = @TripId
                FROM dbo.ScaleReading AS r
                LEFT JOIN dbo.ScaleTrip AS previous ON previous.TripId = r.TripId
                WHERE r.FeedId = @FeedId AND r.BootId = @BootId
                    AND r.DeviceAtLocal BETWEEN @StartedAt AND @At
                    AND r.SequenceNo < @SequenceNo
                    AND (@PreviousEndSequenceNo IS NULL OR r.SequenceNo > @PreviousEndSequenceNo)
                    AND previous.EndSequenceNo IS NULL;
            END
            ELSE IF @MaxPeople > 0
                UPDATE dbo.ScaleTrip SET MaxPeople = @MaxPeople
                WHERE TripId = @TripId AND EndSequenceNo = @SequenceNo AND MaxPeople IS NULL;
        END;
    END
    ELSE IF NOT EXISTS (
        SELECT 1 FROM dbo.ScaleReading WHERE FeedId = @FeedId AND BootId = @BootId AND SequenceNo = @SequenceNo
    )
    BEGIN
        -- Consider the most recent trip first. A much older open trip may be missing its T record.
        SELECT TOP (1) @TripId = CASE
            WHEN EndedAtLocal IS NULL OR (EndedAtLocal >= @At AND EndSequenceNo > @SequenceNo) THEN TripId
        END
        FROM dbo.ScaleTrip
        WHERE FeedId = @FeedId AND BootId = @BootId AND StartedAtLocal <= @At
        ORDER BY StartedAtLocal DESC;

        INSERT dbo.ScaleReading (RawFrameId, FeedId, TripId, FeedType, BootId, SequenceNo, DeviceAtLocal, CrossingNumber, WeightKg, People, CarKg, CarPeople)
        VALUES (@RawFrameId, @FeedId, @TripId, @FeedType, @BootId, @SequenceNo, @At, @CrossingNumber, @WeightKg, @People, @CarKg, @CarPeople);
        SET @Outcome = 'ReadingSaved';
    END;

    COMMIT TRANSACTION;
END;
