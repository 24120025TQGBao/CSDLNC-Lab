:r db/constants.sql
SET NOCOUNT ON;
DECLARE @bd DATETIME2(3) = SYSDATETIME();
BEGIN TRY
    EXEC dbo.usp_ThanhToanHoaDon @MaHD = '$(MaHD)', @HinhThucThanhToan = N'Tiền mặt', @TraKetQua = 0;
    PRINT N'LỖI: quầy B vẫn bán được hàng đã hết.';
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    PRINT CONCAT(N'Quầy B chờ ', DATEDIFF(millisecond, @bd, SYSDATETIME()), N' ms rồi báo lỗi ', ERROR_NUMBER(), N' (mong 51008).');
END CATCH;

SELECT h.MaHD, h.TrangThai, t.SoLuongTon
FROM dbo.HOA_DON AS h JOIN dbo.TON_KHO AS t ON t.MaCN = h.MaCN AND t.MaSP = '$(MaSP)'
WHERE h.MaHD = '$(MaHD)';
