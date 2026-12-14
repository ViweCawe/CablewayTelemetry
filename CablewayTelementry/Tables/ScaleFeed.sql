CREATE TABLE dbo.ScaleFeed
(
    FeedId int IDENTITY(1,1) NOT NULL CONSTRAINT PK_ScaleFeed PRIMARY KEY,
    FeedName nvarchar(80) NOT NULL,
    HostAddress nvarchar(255) NOT NULL,
    TcpPort int NOT NULL,

    CONSTRAINT UQ_ScaleFeed_FeedName UNIQUE (FeedName),
    CONSTRAINT UQ_ScaleFeed_Endpoint UNIQUE (HostAddress, TcpPort),
    CONSTRAINT CK_ScaleFeed_TcpPort CHECK (TcpPort BETWEEN 1 AND 65535)
);
