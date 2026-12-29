:r db/constants.sql
SET NOCOUNT ON;
DECLARE @MaCN CHAR(4) = (SELECT MaCN FROM dbo.HOA_DON WHERE MaHD = '$(MaHD)');
UPDATE dbo.TON_KHO SET SoLuongTon = 1 WHERE MaCN = @MaCN AND MaSP = '$(MaSP)';
BEGIN TRANSACTION;
EXEC dbo.usp_ThanhToanHoaDon @MaHD = '$(MaHD)', @HinhThucThanhToan = N'Tiền mặt', @TraKetQua = 0;
WAITFOR DELAY '00:00:06';
COMMIT TRANSACTION;
PRINT N'Quầy A đã bán món cuối cùng.';
