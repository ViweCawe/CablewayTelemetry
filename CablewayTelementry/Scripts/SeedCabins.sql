INSERT dbo.Cabin (CabinId, CabinName)
SELECT setup.CabinId, setup.CabinName
FROM (VALUES (1, N'Cabin 1'), (2, N'Cabin 2')) AS setup (CabinId, CabinName)
WHERE NOT EXISTS (SELECT 1 FROM dbo.Cabin AS c WHERE c.CabinId = setup.CabinId);
