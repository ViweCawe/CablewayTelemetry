-- Keep the boot ID exact when the indicator uses scientific notation.
CREATE FUNCTION dbo.fnScaleNormalizeBootId (@Token varchar(64))
RETURNS bigint
AS
BEGIN
    IF @Token IS NULL OR LEN(@Token) = 0 RETURN NULL;

    DECLARE @E int = CHARINDEX('e', LOWER(@Token));
    DECLARE @Mantissa varchar(64) = @Token, @Exponent int = 0;
    IF @E > 0
    BEGIN
        SET @Mantissa = LEFT(@Token, @E - 1);
        SET @Exponent = TRY_CONVERT(int, NULLIF(SUBSTRING(@Token, @E + 1, 64), ''));
        IF @Exponent IS NULL OR @Exponent NOT BETWEEN -18 AND 18 RETURN NULL;
    END;

    DECLARE @Dot int = CHARINDEX('.', @Mantissa);
    DECLARE @Digits varchar(64) = REPLACE(@Mantissa, '.', '');
    IF LEN(@Digits) = 0 OR @Digits COLLATE Latin1_General_100_BIN2 LIKE '%[^0-9]%'
        OR (@Dot > 0 AND CHARINDEX('.', @Mantissa, @Dot + 1) > 0) RETURN NULL;

    DECLARE @Shift int = @Exponent - CASE WHEN @Dot = 0 THEN 0 ELSE LEN(@Mantissa) - @Dot END;
    IF @Shift < 0
    BEGIN
        IF -@Shift >= LEN(@Digits) OR RIGHT(@Digits, -@Shift) LIKE '%[^0]%' RETURN NULL;
        SET @Digits = LEFT(@Digits, LEN(@Digits) + @Shift);
    END
    ELSE
    BEGIN
        IF LEN(@Digits) + @Shift > 19 RETURN NULL;
        SET @Digits = @Digits + REPLICATE('0', @Shift);
    END;

    DECLARE @BootId bigint = TRY_CONVERT(bigint, @Digits);
    RETURN CASE WHEN @BootId > 0 THEN @BootId END;
END;
