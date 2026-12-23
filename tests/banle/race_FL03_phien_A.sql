:r db/constants.sql
SET NOCOUNT ON;
BEGIN TRANSACTION;
EXEC dbo.usp_ThanhToanHoaDon @MaHD = '$(MaHD)', @HinhThucThanhToan = N'VNPay';
PRINT CONCAT(N'Phiên A đã thanh toán, giữ khóa đến ', CONVERT(varchar(19), DATEADD(second, 10, SYSDATETIME()), 120));
WAITFOR DELAY '00:00:10';
COMMIT TRANSACTION;
PRINT N'Phiên A commit xong.';
