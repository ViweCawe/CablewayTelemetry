CREATE INDEX IX_ScaleTrip_Completed
    ON dbo.ScaleTrip (EndedAtLocal, FeedId)
    INCLUDE (TotalKg, TotalPeople, MaxKg, IsPartial)
    WHERE EndedAtLocal IS NOT NULL;
