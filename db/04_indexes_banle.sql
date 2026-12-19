:r db/constants.sql
-- =====================================================================
-- Chỉ mục phân hệ Bán lẻ (Dung). Chỉ cài ở cấu hình "Tuned" để Mốc 2 đo trước/sau.
-- =====================================================================
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

-- KB8 đọc bút toán Dùng/Tích điểm của một hóa đơn; BL-TV4 xem lại hóa đơn.
-- Không có chỉ mục này, KB8 phải quét LICH_SU_DIEM (~174k dòng ở benchmark).
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_LICH_SU_DIEM_MaHD' AND object_id = OBJECT_ID(N'dbo.LICH_SU_DIEM'))
    CREATE NONCLUSTERED INDEX IX_LICH_SU_DIEM_MaHD
        ON dbo.LICH_SU_DIEM (MaHD) INCLUDE (Loai, SoDiem)
        WHERE MaHD IS NOT NULL;
GO

-- ĐỀ XUẤT, CHỜ BẢO XÁC NHẬN (bảng CHECK_IN thuộc phân hệ Hội viên):
-- KB8 kiểm tra gói đã có check-in chưa (EXISTS theo MaGoiDaMua) trên ~6,42 triệu dòng.
-- Ở FitLifeHubPartitioned, chỉ mục này mặc định được căn theo partition scheme (thêm ThoiGianVao vào khóa),
-- nên EXISTS theo MaGoiDaMua sẽ seek trên từng phân vùng; cân nhắc đặt ON [PRIMARY] (non-aligned) nếu đo thấy chậm.
-- CREATE NONCLUSTERED INDEX IX_CHECK_IN_MaGoiDaMua ON dbo.CHECK_IN (MaGoiDaMua);

-- ĐỀ XUẤT, CHỜ THƯ XÁC NHẬN (bảng LICH_HEN_PT thuộc phân hệ PT):
-- KB8 tìm buổi đã hoàn thành / đang đặt của gói; KB3 cũng đếm buổi theo gói.
-- CREATE NONCLUSTERED INDEX IX_LICH_HEN_PT_MaGoiDaMua ON dbo.LICH_HEN_PT (MaGoiDaMua) INCLUDE (TrangThai);
GO
