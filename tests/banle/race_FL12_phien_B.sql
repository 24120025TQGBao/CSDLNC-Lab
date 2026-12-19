:r db/constants.sql
-- Race FL-12, phiên B (chạy SAU phiên A, trong vòng 10 giây): KB9 xin applock Exclusive.
-- Mong đợi: ThoiGianMs của KB9 gần 10.000 (chờ phiên A), và cache của hội viên phiên A đã gồm hóa đơn vừa trả.
SET NOCOUNT ON;
DECLARE @t0 DATETIME2(3) = SYSDATETIME();
EXEC dbo.usp_XetHangHangDem @Ngay = '2026-12-12', @ChoKhoaMs = 30000;
SELECT N'Phiên B xong' AS Buoc, DATEDIFF(millisecond, @t0, SYSDATETIME()) AS TongMsTinhCaCho;
