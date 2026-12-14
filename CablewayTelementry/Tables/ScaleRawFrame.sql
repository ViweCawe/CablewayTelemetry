CREATE TABLE [dbo].[ScaleRawFrame]
(
    [RawFrameId] BIGINT IDENTITY(1,1) NOT NULL
        CONSTRAINT [PK_ScaleRawFrame] PRIMARY KEY,

    [FeedName] NVARCHAR(80) NOT NULL,

    [ReceivedAtUtc] DATETIME2(3) NOT NULL
        CONSTRAINT [DF_ScaleRawFrame_ReceivedAtUtc]
        DEFAULT SYSUTCDATETIME(),

    [RawBytes] VARBINARY(MAX) NOT NULL
);
