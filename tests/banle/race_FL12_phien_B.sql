:r db/constants.sql
SET NOCOUNT ON;
DECLARE @t0 DATETIME2(3) = SYSDATETIME();
EXEC dbo.usp_XetHangHangDem @Ngay = '2026-12-12', @ChoKhoaMs = 30000;
SELECT N'Phiên B xong' AS Buoc, DATEDIFF(millisecond, @t0, SYSDATETIME()) AS TongMsTinhCaCho;
