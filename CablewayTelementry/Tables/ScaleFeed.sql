CREATE TABLE [dbo].[ScaleFeed]
(
    [FeedId] INT IDENTITY(1,1) NOT NULL
        CONSTRAINT [PK_ScaleFeed] PRIMARY KEY,
    [FeedName] NVARCHAR(80) NOT NULL,
    [StationName] NVARCHAR(50) NOT NULL,
    [HostAddress] NVARCHAR(255) NOT NULL,
    [TcpPort] INT NOT NULL,
    [FeedType] VARCHAR(12) NOT NULL,

    CONSTRAINT [UQ_ScaleFeed_FeedName] UNIQUE ([FeedName]),
    CONSTRAINT [UQ_ScaleFeed_Endpoint] UNIQUE ([HostAddress], [TcpPort]),
    CONSTRAINT [CK_ScaleFeed_TcpPort] CHECK ([TcpPort] BETWEEN 1 AND 65535),
    CONSTRAINT [CK_ScaleFeed_FeedType] CHECK ([FeedType] IN ('Detail', 'Statistics', 'Display'))
);
