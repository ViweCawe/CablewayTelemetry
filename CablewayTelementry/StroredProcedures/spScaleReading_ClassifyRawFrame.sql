CREATE PROCEDURE dbo.spScaleReading_ClassifyRawFrame
    @RawFrameId bigint,
    @ReturnOutcome bit = 1
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @FeedId int, @RawBytes varbinary(max), @Line varchar(max);
    SELECT @FeedId = f.FeedId, @RawBytes = a.RawBytes
    FROM dbo.ScaleRawFrame AS a
    LEFT JOIN dbo.ScaleFeed AS f ON f.FeedName = a.FeedName
    WHERE a.RawFrameId = @RawFrameId;

    IF @RawBytes IS NULL
    BEGIN
        IF @ReturnOutcome = 1 SELECT @RawFrameId AS RawFrameId, 'RawFrameNotFound' AS Outcome;
        RETURN;
    END;

    IF @FeedId IS NULL
    BEGIN
        IF @ReturnOutcome = 1 SELECT @RawFrameId AS RawFrameId, 'FeedNotRegistered' AS Outcome;
        RETURN;
    END;

    -- Trim the delimiter from the parsing copy only. The saved bytes stay exact.
    SET @Line = CONVERT(varchar(max), @RawBytes);
    IF RIGHT(@Line, 2) = CHAR(13) + CHAR(10)
        SET @Line = LEFT(@Line, DATALENGTH(@Line) - 2);

    IF SUBSTRING(@Line, 2, 1) <> ',' OR LEFT(@Line, 1) NOT IN ('C', 'L', 'M', 'S', 'B', 'T')
    BEGIN
        IF @ReturnOutcome = 1 SELECT @RawFrameId AS RawFrameId, 'UnsupportedRecord' AS Outcome;
        RETURN;
    END;

    IF @Line COLLATE Latin1_General_100_BIN2 LIKE '%[^ -~]%'
    BEGIN
        IF @ReturnOutcome = 1 SELECT @RawFrameId AS RawFrameId, 'MalformedRecord' AS Outcome;
        RETURN;
    END;

    DECLARE @RecordType char(1) = UPPER(LEFT(@Line, 1));
    DECLARE @Field table (Position int PRIMARY KEY, FieldValue varchar(max));
    INSERT @Field (Position, FieldValue)
    SELECT CONVERT(int, [key]) + 1, NULLIF(LTRIM(RTRIM(CONVERT(varchar(max), value))), '')
    FROM OPENJSON(N'["' + REPLACE(STRING_ESCAPE(CONVERT(nvarchar(max), @Line), 'json'), ',', '","') + N'"]');

    DECLARE @RequiredFields int = CASE @RecordType WHEN 'C' THEN 13 WHEN 'M' THEN 9 WHEN 'B' THEN 7
        WHEN 'T' THEN 19 ELSE 5 END;

    -- A C line still has a source slot at position 10. Its contents can be blank.
    IF (SELECT COUNT(*) FROM @Field WHERE Position <= @RequiredFields
        AND (FieldValue IS NOT NULL OR (@RecordType = 'C' AND Position = 10))) <> @RequiredFields
    BEGIN
        IF @ReturnOutcome = 1 SELECT @RawFrameId AS RawFrameId, 'MalformedRecord' AS Outcome;
        RETURN;
    END;

    DECLARE @SequenceNo bigint, @BootId bigint, @DeviceAtLocal datetime2(0), @Lane int;
    SELECT
        @SequenceNo = TRY_CONVERT(bigint, MAX(CASE WHEN Position = 2 THEN FieldValue END)),
        @BootId = dbo.fnScaleNormalizeBootId(MAX(CASE WHEN Position = 3 AND LEN(FieldValue) <= 64 THEN FieldValue END)),
        @DeviceAtLocal = TRY_CONVERT(datetime2(0),
            MAX(CASE WHEN Position = 4 AND LEN(FieldValue) = 19 AND SUBSTRING(FieldValue, 11, 1) = 'T' THEN FieldValue END), 126),
        @Lane = TRY_CONVERT(int, MAX(CASE WHEN Position = 5 THEN FieldValue END))
    FROM @Field;

    IF @SequenceNo IS NULL OR @SequenceNo <= 0 OR @BootId IS NULL OR @DeviceAtLocal IS NULL OR @Lane IS NULL
    BEGIN
        IF @ReturnOutcome = 1 SELECT @RawFrameId AS RawFrameId, 'MalformedHeader' AS Outcome;
        RETURN;
    END;

    DECLARE @CrossingNumber int, @Direction char(1), @CrossingKg decimal(12,3), @PeopleCounted int,
        @ManualPeopleDelta int, @ManualKg decimal(12,3),
        @CarKg decimal(12,3), @CarPeople int, @PercentUsed decimal(9,3), @CarStartedAtLocal datetime2(0),
        @MaxKg decimal(12,3), @MaxPeople int, @GroupCount int, @GroupsA int, @GroupsB int, @ManualNetPeople int,
        @UndoCount int, @LostCount int, @DiscardedCount int, @IsPartial bit;

    IF @RecordType = 'C'
        SELECT
            @CrossingNumber = TRY_CONVERT(int, MAX(CASE WHEN Position = 6 THEN FieldValue END)),
            @Direction = MAX(CASE WHEN Position = 7 AND FieldValue IN ('L', 'U') THEN UPPER(FieldValue) END),
            @CrossingKg = TRY_CONVERT(decimal(12,3), MAX(CASE WHEN Position = 8 THEN FieldValue END)),
            @PeopleCounted = TRY_CONVERT(int, MAX(CASE WHEN Position = 9 THEN FieldValue END)),
            @CarKg = TRY_CONVERT(decimal(12,3), MAX(CASE WHEN Position = 11 THEN FieldValue END)),
            @CarPeople = TRY_CONVERT(int, MAX(CASE WHEN Position = 12 THEN FieldValue END)),
            @PercentUsed = TRY_CONVERT(decimal(9,3), MAX(CASE WHEN Position = 13 THEN FieldValue END))
        FROM @Field;

    IF @RecordType = 'M'
        SELECT
            @ManualPeopleDelta = TRY_CONVERT(int, MAX(CASE WHEN Position = 6 THEN FieldValue END)),
            @ManualKg = TRY_CONVERT(decimal(12,3), MAX(CASE WHEN Position = 7 THEN FieldValue END)),
            @CarKg = TRY_CONVERT(decimal(12,3), MAX(CASE WHEN Position = 8 THEN FieldValue END)),
            @CarPeople = TRY_CONVERT(int, MAX(CASE WHEN Position = 9 THEN FieldValue END))
        FROM @Field;

    IF @RecordType = 'B'
        SELECT
            @CarStartedAtLocal = @DeviceAtLocal,
            @MaxKg = TRY_CONVERT(decimal(12,3), MAX(CASE WHEN Position = 6 THEN FieldValue END)),
            @MaxPeople = TRY_CONVERT(int, MAX(CASE WHEN Position = 7 THEN FieldValue END))
        FROM @Field;

    IF @RecordType = 'T'
        SELECT
            @CarStartedAtLocal = TRY_CONVERT(datetime2(0),
                MAX(CASE WHEN Position = 6 AND LEN(FieldValue) = 19 AND SUBSTRING(FieldValue, 11, 1) = 'T'
                    THEN FieldValue END), 126),
            @GroupCount = TRY_CONVERT(int, MAX(CASE WHEN Position = 7 THEN FieldValue END)),
            @GroupsA = TRY_CONVERT(int, MAX(CASE WHEN Position = 8 THEN FieldValue END)),
            @GroupsB = TRY_CONVERT(int, MAX(CASE WHEN Position = 9 THEN FieldValue END)),
            @CarPeople = TRY_CONVERT(int, MAX(CASE WHEN Position = 10 THEN FieldValue END)),
            @CarKg = TRY_CONVERT(decimal(12,3), MAX(CASE WHEN Position = 11 THEN FieldValue END)),
            @PercentUsed = TRY_CONVERT(decimal(9,3), MAX(CASE WHEN Position = 12 THEN FieldValue END)),
            @ManualNetPeople = TRY_CONVERT(int, MAX(CASE WHEN Position = 13 THEN FieldValue END)),
            @UndoCount = TRY_CONVERT(int, MAX(CASE WHEN Position = 14 THEN FieldValue END)),
            @LostCount = TRY_CONVERT(int, MAX(CASE WHEN Position = 15 THEN FieldValue END)),
            @DiscardedCount = TRY_CONVERT(int, MAX(CASE WHEN Position = 16 THEN FieldValue END)),
            @MaxKg = TRY_CONVERT(decimal(12,3), MAX(CASE WHEN Position = 17 THEN FieldValue END)),
            @MaxPeople = TRY_CONVERT(int, MAX(CASE WHEN Position = 18 THEN FieldValue END)),
            @IsPartial = TRY_CONVERT(bit, MAX(CASE WHEN Position = 19 AND FieldValue IN ('0', '1') THEN FieldValue END))
        FROM @Field;

    IF (@RecordType IN ('C', 'M', 'T') AND (@CarKg IS NULL OR @CarPeople IS NULL))
        OR (@RecordType = 'C' AND (@CrossingNumber IS NULL OR @Direction IS NULL OR @CrossingKg IS NULL
            OR @PeopleCounted IS NULL OR @PercentUsed IS NULL))
        OR (@RecordType = 'M' AND (@ManualPeopleDelta IS NULL OR @ManualPeopleDelta NOT IN (-1, 1) OR @ManualKg IS NULL))
        OR (@RecordType IN ('B', 'T') AND (@CarStartedAtLocal IS NULL OR @CarStartedAtLocal > @DeviceAtLocal
            OR @MaxKg IS NULL OR @MaxKg <= 0 OR @MaxPeople IS NULL OR @MaxPeople <= 0))
        OR (@RecordType = 'T' AND (@GroupCount IS NULL OR @GroupsA IS NULL OR @GroupsB IS NULL OR @PercentUsed IS NULL
            OR @ManualNetPeople IS NULL OR @UndoCount IS NULL OR @LostCount IS NULL OR @DiscardedCount IS NULL OR @IsPartial IS NULL))
    BEGIN
        IF @ReturnOutcome = 1 SELECT @RawFrameId AS RawFrameId, 'MalformedRecord' AS Outcome;
        RETURN;
    END;

    DECLARE @Outcome varchar(24) = 'Classified';
    BEGIN TRY
        BEGIN TRANSACTION;

        DECLARE @ExistingRawFrameId bigint;
        SELECT @ExistingRawFrameId = RawFrameId FROM dbo.ScaleReading WITH (UPDLOCK, HOLDLOCK)
        WHERE FeedId = @FeedId AND BootId = @BootId AND SequenceNo = @SequenceNo;

        IF @ExistingRawFrameId IS NULL
            INSERT dbo.ScaleReading (
                RawFrameId, FeedId, RecordType, BootId, SequenceNo, DeviceAtLocal, Lane,
                CrossingNumber, Direction, CrossingKg, PeopleCounted, ManualPeopleDelta, ManualKg,
                CarKg, CarPeople, PercentUsed, CarStartedAtLocal, MaxKg, MaxPeople, GroupCount, GroupsA, GroupsB,
                ManualNetPeople, UndoCount, LostCount, DiscardedCount, IsPartial
            )
            VALUES (
                @RawFrameId, @FeedId, @RecordType, @BootId, @SequenceNo, @DeviceAtLocal, @Lane,
                @CrossingNumber, @Direction, @CrossingKg, @PeopleCounted, @ManualPeopleDelta, @ManualKg,
                @CarKg, @CarPeople, @PercentUsed, @CarStartedAtLocal, @MaxKg, @MaxPeople, @GroupCount, @GroupsA, @GroupsB,
                @ManualNetPeople, @UndoCount, @LostCount, @DiscardedCount, @IsPartial
            );
        ELSE
            SET @Outcome = CASE WHEN @ExistingRawFrameId = @RawFrameId THEN 'AlreadyClassified' ELSE 'DuplicateSequence' END;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH;

    IF @ReturnOutcome = 1 SELECT @RawFrameId AS RawFrameId, @Outcome AS Outcome;
END;
