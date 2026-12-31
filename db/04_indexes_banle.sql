:r db/constants.sql
-- ============================================================================
-- Script chỉ mục riêng cho phân hệ Bán lẻ, Hóa đơn & Điểm thưởng (I4, I5, I6).
-- Lưu ý: Đây là tập con theo phân hệ, được giữ lại để chạy độc lập các bộ
-- benchmark bán lẻ (bench/banle/). Đối với cấu hình Tuned hợp nhất toàn hệ
-- thống (I1–I6), sử dụng script chính db/04_indexes.sql.
-- ============================================================================
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_LICH_SU_DIEM_MaHD' AND object_id = OBJECT_ID(N'dbo.LICH_SU_DIEM'))
    CREATE NONCLUSTERED INDEX IX_LICH_SU_DIEM_MaHD
        ON dbo.LICH_SU_DIEM (MaHD) INCLUDE (Loai, SoDiem)
        WHERE MaHD IS NOT NULL;
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_LICH_SU_DIEM_MaHV_ThoiDiem' AND object_id = OBJECT_ID(N'dbo.LICH_SU_DIEM'))
    CREATE NONCLUSTERED INDEX IX_LICH_SU_DIEM_MaHV_ThoiDiem
        ON dbo.LICH_SU_DIEM (MaHV, ThoiDiem DESC) INCLUDE (Loai, SoDiem, MaHD);
GO

IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_HOI_VIEN_SDT' AND object_id = OBJECT_ID(N'dbo.HOI_VIEN'))
    CREATE NONCLUSTERED INDEX IX_HOI_VIEN_SDT
        ON dbo.HOI_VIEN (SDT);
GO
