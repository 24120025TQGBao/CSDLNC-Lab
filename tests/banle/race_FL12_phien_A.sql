:r db/constants.sql
-- Race FL-12, phiên A (chạy TRƯỚC): một giao dịch thanh toán KB7 giữ applock Shared 10 giây.
-- Chạy phiên B (KB9) trong vòng 10 giây: B phải CHỜ đến khi A commit rồi mới chạy.
SET NOCOUNT ON;
DECLARE @hd CHAR(10) = (SELECT TOP (1) MaHD FROM dbo.HOA_DON WHERE TrangThai = N'$(InvoicePending)' AND MaHV IS NOT NULL
                        AND NOT EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON d WHERE d.MaHD = HOA_DON.MaHD AND d.MaSP = 'SP00005')
                        ORDER BY MaHD DESC);
SELECT N'Phiên A thanh toán' AS Buoc, @hd AS MaHD, SYSDATETIME() AS Luc;
BEGIN TRAN;
    EXEC dbo.usp_ThanhToanHoaDon @MaHD = @hd, @HinhThucThanhToan = N'Tiền mặt', @ThoiDiem = '2026-12-12T20:00:00', @TraKetQua = 0;
    WAITFOR DELAY '00:00:10';
COMMIT;
SELECT N'Phiên A commit' AS Buoc, SYSDATETIME() AS Luc;
