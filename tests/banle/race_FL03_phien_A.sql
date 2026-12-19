:r db/constants.sql
-- Race FL-03, phiên A: thanh toán một hóa đơn rồi giữ giao dịch 10 giây trước khi commit.
-- Chạy phiên A trước, trong vòng 10 giây chạy phiên B (race_FL03_phien_B.sql) với cùng MaHD.
-- Mong đợi: B phải chờ khóa hóa đơn, sau khi A commit thì B nhận DaThanhToanTruocDo = 1,
-- chỉ có một bộ bút toán (một dòng doanh thu +1, một lần trừ tồn, một lần tích điểm).
-- Truyền MaHD bằng: -v MaHD=HD00002190
SET NOCOUNT ON;
BEGIN TRANSACTION;
EXEC dbo.usp_ThanhToanHoaDon @MaHD = '$(MaHD)', @HinhThucThanhToan = N'VNPay';
PRINT CONCAT(N'Phiên A đã thanh toán, giữ khóa đến ', CONVERT(varchar(19), DATEADD(second, 10, SYSDATETIME()), 120));
WAITFOR DELAY '00:00:10';
COMMIT TRANSACTION;
PRINT N'Phiên A commit xong.';
