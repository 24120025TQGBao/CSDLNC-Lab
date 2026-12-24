SET NOCOUNT ON;
SET XACT_ABORT ON;
SET STATISTICS IO ON;
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @sdt VARCHAR(12) = (SELECT SDT FROM dbo.HOI_VIEN WHERE MaHV = 'HV00040007');
DECLARE @v1 NVARCHAR(100), @v2 NVARCHAR(100), @v3 NVARCHAR(100), @k1 INT, @k2 INT, @m1 DECIMAL(14,2);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN TV1_SDT';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    SELECT @v1 = MaHV, @v2 = HoTen, @v3 = HangHoiVien, @k1 = DiemHienCo FROM dbo.HOI_VIEN WHERE SDT = @sdt;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END TV1_SDT n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hd CHAR(10) = (SELECT TOP (1) MaHD FROM dbo.LICH_SU_DIEM WHERE Loai = N'Dùng điểm' ORDER BY MaGD DESC);
DECLARE @v1 NVARCHAR(100), @v2 NVARCHAR(100), @v3 NVARCHAR(100), @k1 INT, @k2 INT, @m1 DECIMAL(14,2);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB7d_DiemTheoHD';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    SELECT @k1 = COALESCE(-SUM(CASE WHEN Loai = N'Dùng điểm' THEN SoDiem END), 0),
           @k2 = COALESCE(SUM(CASE WHEN Loai = N'Tích điểm' THEN SoDiem END), 0)
    FROM dbo.LICH_SU_DIEM WHERE MaHD = @hd;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB7d_DiemTheoHD n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @D DATE = '2026-12-12';
DECLARE @v1 NVARCHAR(100), @v2 NVARCHAR(100), @v3 NVARCHAR(100), @k1 INT, @k2 INT, @m1 DECIMAL(14,2);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB9_TongChiTieu';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    SELECT @k1 = COUNT(*), @m1 = MAX(x.ChiTieu)
    FROM (SELECT MaHV, SUM(TongChiTieuHopLe) AS ChiTieu
          FROM dbo.TH_CHI_TIEU_NGAY
          WHERE Ngay > DATEADD(month, -12, @D) AND Ngay <= @D
          GROUP BY MaHV) AS x;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB9_TongChiTieu n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT;
DECLARE @v1 NVARCHAR(100), @v2 NVARCHAR(100), @v3 NVARCHAR(100), @k1 INT, @k2 INT, @m1 DECIMAL(14,2);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN KB9_DoiSoat';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 50);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    EXEC dbo.usp_DoiSoatHangTuHoaDon @Ngay = '2026-12-12', @ChiDem = 1;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END KB9_DoiSoat n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hd CHAR(10), @hv CHAR(10);
DECLARE @v1 NVARCHAR(100), @v2 NVARCHAR(100), @v3 NVARCHAR(100), @k1 INT, @k2 INT, @m1 DECIMAL(14,2);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN GHI_LSD_1dong';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    SELECT TOP (1) @hd = MaHD, @hv = MaHV FROM dbo.HOA_DON WHERE TrangThai = N'Đã thanh toán' AND MaHV IS NOT NULL ORDER BY MaHD DESC;
    BEGIN TRAN;
        INSERT dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau)
        VALUES ('BZ00000001', @hv, @hd, N'Tích điểm', 1, '2026-12-12T10:00:00', 'BENCH-1-DONG');
    ROLLBACK;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END GHI_LSD_1dong n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT, @hv CHAR(10) = 'HV00040007';
DECLARE @v1 NVARCHAR(100), @v2 NVARCHAR(100), @v3 NVARCHAR(100), @k1 INT, @k2 INT, @m1 DECIMAL(14,2);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN GHI_HV_CapNhatDiem';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    BEGIN TRAN;
        UPDATE dbo.HOI_VIEN
        SET DiemHienCo = DiemHienCo + 5, ChiTieu12Thang = ChiTieu12Thang + 500000,
            HangHoiVien = CASE WHEN ChiTieu12Thang + 500000 >= 50000000 THEN 'Platinum'
                               WHEN ChiTieu12Thang + 500000 >= 20000000 THEN 'Gold' ELSE HangHoiVien END
        WHERE MaHV = @hv;
    ROLLBACK;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END GHI_HV_CapNhatDiem n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO

DECLARE @t DATETIME2(7), @cpu INT, @lr BIGINT, @e BIGINT;
DECLARE @v1 NVARCHAR(100), @v2 NVARCHAR(100), @v3 NVARCHAR(100), @k1 INT, @k2 INT, @m1 DECIMAL(14,2);
SELECT @cpu = cpu_time, @lr = logical_reads FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT '@@BEGIN GHI_HV_ThemMoi';
DECLARE @i INT = 0, @n INT = COALESCE(CAST(SESSION_CONTEXT(N'bench_lap') AS INT), 200);
SET @t = SYSDATETIME();
WHILE @i < @n AND (@i = 0 OR DATEDIFF(millisecond, @t, SYSDATETIME()) < 2000)
BEGIN
    BEGIN TRAN;
        INSERT dbo.HOI_VIEN (MaHV, HoTen, SDT, NgaySinh, NgayDangKy)
        VALUES ('HVZ0000001', N'Hội viên đo thử', '0999000001', '2000-01-01', '2026-12-12');
    ROLLBACK;
    SET @i += 1;
END;
SET @e = DATEDIFF_BIG(microsecond, @t, SYSDATETIME());
SELECT @cpu = cpu_time - @cpu, @lr = logical_reads - @lr FROM sys.dm_exec_requests WHERE session_id = @@SPID;
PRINT CONCAT('@@END GHI_HV_ThemMoi n=', @i, ' elapsed_us=', @e / @i, ' cpu_ms=', CAST(@cpu AS DECIMAL(12,3)) / @i, ' lr=', @lr / @i);
GO
