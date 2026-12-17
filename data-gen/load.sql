-- Run with sqlcmd -b -v SeedDir="/server/path/to/csvs" against an empty FitLife database.
-- SeedDir is resolved by SQL Server. Use an absolute path without a trailing slash.
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;

DECLARE @files TABLE (Position int IDENTITY PRIMARY KEY, TableName sysname NOT NULL);
INSERT @files (TableName) VALUES
    (N'HOI_VIEN'), (N'DICH_VU'), (N'SAN_PHAM'), (N'CHI_NHANH'), (N'NHAN_VIEN'),
    (N'GOI_DICH_VU'), (N'CHI_NHANH_DICH_VU'), (N'TON_KHO'), (N'TH_DOANH_THU_NGAY'),
    (N'TH_CHI_TIEU_NGAY'), (N'LICH_SU_CONG_TAC'), (N'CONG_QUET'), (N'HOA_DON'),
    (N'CHI_TIET_HOA_DON'), (N'LICH_SU_DIEM'), (N'GOI_DA_MUA'), (N'CHECK_IN'), (N'LICH_HEN_PT'),
    (N'CHI_NHANH_QUAN_LY');

CREATE TABLE #CHI_NHANH_QUAN_LY (
    MaCN varchar(20) COLLATE DATABASE_DEFAULT NOT NULL PRIMARY KEY,
    MaNVQuanLy char(7) COLLATE DATABASE_DEFAULT NOT NULL
);

BEGIN TRY
    BEGIN TRANSACTION;
    DECLARE @table sysname, @target nvarchar(261), @path nvarchar(4000), @sql nvarchar(max);
    DECLARE files CURSOR LOCAL FAST_FORWARD FOR SELECT TableName FROM @files ORDER BY Position;
    OPEN files;
    FETCH NEXT FROM files INTO @table;
    WHILE @@FETCH_STATUS = 0
    BEGIN
        SET @target = CASE WHEN @table = N'CHI_NHANH_QUAN_LY' THEN N'#CHI_NHANH_QUAN_LY'
                           ELSE N'dbo.' + QUOTENAME(@table) END;
        SET @path = N'$(SeedDir)/' + @table + N'.csv';
        SET @sql = N'IF EXISTS (SELECT 1 FROM ' + @target + N' WITH (TABLOCKX, HOLDLOCK))
            THROW 50001, ''Seed load requires empty FitLife tables.'', 1;
            BULK INSERT ' + @target + N' FROM N''' + REPLACE(@path, N'''', N'''''') + N'''
            WITH (FORMAT = ''CSV'', DATAFILETYPE = ''widechar'', FIRSTROW = 2,
                  ROWTERMINATOR = ''0x0a00'', KEEPNULLS, CHECK_CONSTRAINTS, MAXERRORS = 0, TABLOCK);';
        EXEC sys.sp_executesql @sql;
        FETCH NEXT FROM files INTO @table;
    END;
    CLOSE files;
    DEALLOCATE files;

    IF EXISTS (SELECT 1 FROM #CHI_NHANH_QUAN_LY AS s
               WHERE NOT EXISTS (SELECT 1 FROM dbo.CHI_NHANH AS c WHERE c.MaCN = s.MaCN))
        THROW 50002, 'Manager assignments contain an unknown branch.', 1;

    UPDATE c SET MaNVQuanLy = s.MaNVQuanLy
    FROM dbo.CHI_NHANH AS c
    JOIN #CHI_NHANH_QUAN_LY AS s ON s.MaCN = c.MaCN;

    COMMIT TRANSACTION;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
