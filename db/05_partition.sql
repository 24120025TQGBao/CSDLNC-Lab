-- Apply to the partitioned comparison database after db/01_schema.sql.
SET XACT_ABORT ON;
BEGIN TRANSACTION;

CREATE PARTITION FUNCTION pf_CheckIn_Thang (datetime2(0))
AS RANGE RIGHT FOR VALUES (
    '2025-12-01', '2026-01-01', '2026-02-01', '2026-03-01', '2026-04-01',
    '2026-05-01', '2026-06-01', '2026-07-01', '2026-08-01', '2026-09-01',
    '2026-10-01', '2026-11-01', '2026-12-01', '2027-01-01'
);

CREATE PARTITION SCHEME ps_CheckIn_Thang
AS PARTITION pf_CheckIn_Thang ALL TO ([PRIMARY]);

CREATE UNIQUE CLUSTERED INDEX CX_CHECK_IN_ThoiGianVao
    ON dbo.CHECK_IN (ThoiGianVao, MaCheckIn)
    WITH (DROP_EXISTING = ON)
    ON ps_CheckIn_Thang (ThoiGianVao);

COMMIT TRANSACTION;
