:r db/constants.sql
-- ============================================================================
-- Resettable Demo & Test Fixtures cho Phân hệ Lịch hẹn PT & Quản lý nhân sự
-- Dùng chung cho: FL-09 (Overbooking), FL-10 (KB3.2 vs KB8), FL-14 (PT & HR)
--
-- Cách chạy (từ thư mục gốc repository; truyền bắt buộc -v Action="RESET" hoặc "CLEANUP"):
--   Reset dữ liệu fixture:
--     sqlcmd -S . -E -C -b -I -f 65001 -d FitLifeHub -v Action="RESET" -i tests/pt_qlns/fixture_pt_qlns_reset.sql
--   Dọn sạch hoàn toàn dữ liệu fixture khỏi DB (giữ nguyên dữ liệu seed/benchmark):
--     sqlcmd -S . -E -C -b -I -f 65001 -d FitLifeHub -v Action="CLEANUP" -i tests/pt_qlns/fixture_pt_qlns_reset.sql
--
-- Nguyên tắc cô lập dữ liệu (FL-08 / FL-14):
--   * Toàn bộ mã fixture dùng dải dành riêng không trùng seed/benchmark lẫn SEQUENCE:
--       CHI_NHANH        : CN91, CN92
--       NHAN_VIEN        : NV89001..NV89005
--       HOI_VIEN         : HV89000001, HV89000002
--       GOI_DICH_VU      : PT_FX (10 buổi, 6 tháng, 10,000,000 VND -> 30% hoa hồng = 300,000/buổi)
--       HOA_DON          : HD89000001..HD89000006
--       GOI_DA_MUA       : GM89000001..GM89000006
--       LICH_HEN_PT      : LH89000001..LH89000029 (+ mọi lịch sinh từ HV89%/NV89%/GM89%)
--       LICH_SU_CONG_TAC : CT890001..CT890029 (+ mọi đợt sinh cho NV89%)
--       LICH_SU_DIEM     : GD89000001..GD89000006 (+ mọi biến động của HV89%/HD89%)
--   * Không sửa/xóa bất kỳ dòng nào của bộ seed smoke/benchmark.
-- ============================================================================

SET NOCOUNT ON;
SET XACT_ABORT ON;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

DECLARE @Action VARCHAR(16) = UPPER(LTRIM(RTRIM('$(Action)')));
IF @Action NOT IN ('RESET', 'CLEANUP')
    THROW 52900, N'Tham số -v Action không hợp lệ (bắt buộc truyền RESET hoặc CLEANUP).', 1;

BEGIN TRANSACTION;

-- ============================================================================
-- PHẦN 1: DỌN SẠCH TOÀN BỘ DỮ LIỆU FIXTURE THEO THỨ TỰ NGƯỢC KHÓA NGOẠI
-- ============================================================================
DELETE FROM dbo.LICH_HEN_PT
WHERE MaLichHen LIKE 'LH89%'
   OR MaHV IN ('HV89000001', 'HV89000002')
   OR MaPT LIKE 'NV89%'
   OR MaCN IN ('CN91', 'CN92')
   OR MaGoiDaMua LIKE 'GM89%';

DELETE FROM dbo.CHECK_IN
WHERE MaHV IN ('HV89000001', 'HV89000002')
   OR MaCN IN ('CN91', 'CN92')
   OR MaGoiDaMua LIKE 'GM89%';

DELETE FROM dbo.GOI_DA_MUA
WHERE MaGoiDaMua LIKE 'GM89%'
   OR MaHD LIKE 'HD89%';

DELETE FROM dbo.LICH_SU_DIEM
WHERE MaGD LIKE 'GD89%'
   OR MaHV IN ('HV89000001', 'HV89000002')
   OR MaHD LIKE 'HD89%';

DELETE FROM dbo.CHI_TIET_HOA_DON
WHERE MaHD LIKE 'HD89%';

DELETE FROM dbo.HOA_DON
WHERE MaHD LIKE 'HD89%';

DELETE FROM dbo.TH_CHI_TIEU_NGAY
WHERE MaHV IN ('HV89000001', 'HV89000002');

DELETE FROM dbo.TH_DOANH_THU_NGAY
WHERE MaCN IN ('CN91', 'CN92');

DELETE FROM dbo.LICH_SU_CONG_TAC
WHERE MaDot LIKE 'CT89%'
   OR MaNV LIKE 'NV89%'
   OR MaCN IN ('CN91', 'CN92');

UPDATE dbo.CHI_NHANH
SET MaNVQuanLy = NULL
WHERE MaCN IN ('CN91', 'CN92')
   OR MaNVQuanLy LIKE 'NV89%';

DELETE FROM dbo.NHAN_VIEN
WHERE MaNV LIKE 'NV89%';

DELETE FROM dbo.CONG_QUET
WHERE MaCN IN ('CN91', 'CN92');

DELETE FROM dbo.TON_KHO
WHERE MaCN IN ('CN91', 'CN92');

DELETE FROM dbo.CHI_NHANH_DICH_VU
WHERE MaCN IN ('CN91', 'CN92');

DELETE FROM dbo.CHI_NHANH
WHERE MaCN IN ('CN91', 'CN92');

DELETE FROM dbo.GOI_DICH_VU
WHERE MaGoi = 'PT_FX';

DELETE FROM dbo.HOI_VIEN
WHERE MaHV IN ('HV89000001', 'HV89000002');

-- ============================================================================
-- PHẦN 2: NẠP LẠI TRẠNG THÁI KHỞI ĐẦU CHUẨN (KHI Action = RESET)
-- ============================================================================
IF @Action = 'RESET'
BEGIN
    -- 2.1 Danh mục dịch vụ & gói PT fixture (10 buổi, 6 tháng, 10,000,000 VND)
    IF NOT EXISTS (SELECT 1 FROM dbo.DICH_VU WHERE MaDV = '$(ServicePt)')
        INSERT INTO dbo.DICH_VU (MaDV, TenDV) VALUES ('$(ServicePt)', N'PT 1-1');

    INSERT INTO dbo.GOI_DICH_VU (MaGoi, MaDV, TenGoi, ThoiHanThang, SoBuoi, GiaTien, TrangThai)
    VALUES ('PT_FX', '$(ServicePt)', N'Gói PT Fixture 10 buổi', 6, 10, 10000000, N'$(OnSale)');

    -- 2.2 Chi nhánh fixture & dịch vụ PT
    INSERT INTO dbo.CHI_NHANH (MaCN, TenCN, DiaChi, SDT, GioMoCua, GioDongCua, TrangThai, SucChua, MaNVQuanLy)
    VALUES
        ('CN91', N'FitLife Fixture Quận 1', N'91 Nguyễn Huệ, Q.1, TP.HCM', '02839000091', '06:00:00', '22:00:00', N'$(Active)', 500, NULL),
        ('CN92', N'FitLife Fixture Quận 3', N'92 Võ Văn Tần, Q.3, TP.HCM', '02839000092', '06:00:00', '22:00:00', N'$(Active)', 500, NULL);

    INSERT INTO dbo.CHI_NHANH_DICH_VU (MaCN, MaDV)
    VALUES
        ('CN91', '$(ServicePt)'),
        ('CN92', '$(ServicePt)');

    -- 2.3 Nhân sự fixture (5 nhân viên) & lịch sử công tác ban đầu
    INSERT INTO dbo.NHAN_VIEN (MaNV, HoTen, SDT, ChucVu, LuongCoBan, ChiNhanhHienTai, TrangThaiLamViec)
    VALUES
        ('NV89001', N'HLV Fixture A (Điều chuyển)',  '0908900001', N'$(RoleTrainer)',   10000000, 'CN91', N'$(EmployeeWorking)'),
        ('NV89002', N'HLV Fixture B (Nhận chuyển)',  '0908900002', N'$(RoleTrainer)',   10000000, 'CN91', N'$(EmployeeWorking)'),
        ('NV89003', N'Quản lý Fixture CN91',         '0908900003', N'$(RoleManager)',   15000000, 'CN91', N'$(EmployeeWorking)'),
        ('NV89004', N'HLV Fixture C (0 buổi dạy)',   '0908900004', N'$(RoleTrainer)',    9000000, 'CN92', N'$(EmployeeWorking)'),
        ('NV89005', N'NV Fixture D (Đổi chức vụ)',   '0908900005', N'$(RoleReception)',  8000000, 'CN91', N'$(EmployeeWorking)');

    UPDATE dbo.CHI_NHANH
    SET MaNVQuanLy = 'NV89003'
    WHERE MaCN = 'CN91';

    INSERT INTO dbo.LICH_SU_CONG_TAC (MaDot, MaNV, MaCN, TuLuc, DenLuc)
    VALUES
        ('CT890001', 'NV89001', 'CN91', '2026-10-01T00:00:00', NULL),
        ('CT890002', 'NV89002', 'CN91', '2026-10-01T00:00:00', NULL),
        ('CT890003', 'NV89003', 'CN91', '2026-10-01T00:00:00', NULL),
        ('CT890004', 'NV89004', 'CN92', '2026-10-01T00:00:00', NULL),
        ('CT890005', 'NV89005', 'CN91', '2026-10-01T00:00:00', NULL);

    -- 2.4 Hội viên fixture (2 hội viên Gold, mỗi người đã thanh toán 3 hóa đơn = 30,000,000 VND, 300 điểm)
    INSERT INTO dbo.HOI_VIEN (
        MaHV, HoTen, SDT, Email, CCCD, GioiTinh, NgaySinh, NgayDangKy,
        TrangThai, DiemHienCo, HangHoiVien, ChiTieu12Thang
    )
    VALUES
        ('HV89000001', N'Hội viên Fixture 01', '0918900001', 'hv89000001@fitlife.test', '079089000001', N'Nữ',  '1998-05-15', '2026-10-15', N'$(Active)', 300, '$(TierGold)', 30000000.00),
        ('HV89000002', N'Hội viên Fixture 02', '0918900002', 'hv89000002@fitlife.test', '079089000002', N'Nam', '1996-08-20', '2026-10-15', N'$(Active)', 300, '$(TierGold)', 30000000.00);

    -- 2.5 Hóa đơn, dòng gói, gói đã mua, điểm thưởng và bảng tổng hợp (nhất quán 100% cho KB8 & verify)
    --   HD89000001 / GM89000001: HV1, CN91, TT 2026-11-01 (đã kích hoạt, SoBuoiConLai=7) -> FL-09 Case A/B + FL-14
    --   HD89000002 / GM89000002: HV1, CN91, TT 2026-12-09 (chưa kích hoạt, SoBuoiConLai=10) -> FL-09 Case B (gói 2 của HV1) + FL-14
    --   HD89000003 / GM89000003: HV2, CN91, TT 2026-12-09 (chưa kích hoạt, SoBuoiConLai=10) -> FL-09 Case A (HV2 tranh PT với HV1)
    --   HD89000004 / GM89000004: HV1, CN91, TT 2026-12-10 (trong 7 ngày, SoBuoiConLai=9, có LH89000004) -> FL-10 Order 1 (KB3.2 trước)
    --   HD89000005 / GM89000005: HV2, CN91, TT 2026-12-10 (trong 7 ngày, SoBuoiConLai=9, có LH89000005) -> FL-10 Order 2 (KB8 trước)
    --   HD89000006 / GM89000006: HV2, CN92, TT 2026-11-10 (chưa kích hoạt, SoBuoiConLai=10) -> FL-14 (NV89001 dạy tại CN92 sau chuyển)
    INSERT INTO dbo.HOA_DON (
        MaHD, MaCN, MaNVLap, MaHV, NgayLap, NgayHuy, TrangThai,
        HinhThucThanhToan, NgayThanhToan, TongTien, GiamGia
    )
    VALUES
        ('HD89000001', 'CN91', 'NV89003', 'HV89000001', '2026-11-01T08:55:00', NULL, N'$(InvoicePaid)', N'VNPay', '2026-11-01T09:00:00', 10000000.00, 0.00),
        ('HD89000002', 'CN91', 'NV89003', 'HV89000001', '2026-12-09T08:55:00', NULL, N'$(InvoicePaid)', N'VNPay', '2026-12-09T09:00:00', 10000000.00, 0.00),
        ('HD89000003', 'CN91', 'NV89003', 'HV89000002', '2026-12-09T08:55:00', NULL, N'$(InvoicePaid)', N'VNPay', '2026-12-09T09:00:00', 10000000.00, 0.00),
        ('HD89000004', 'CN91', 'NV89003', 'HV89000001', '2026-12-10T08:55:00', NULL, N'$(InvoicePaid)', N'Thẻ',   '2026-12-10T09:00:00', 10000000.00, 0.00),
        ('HD89000005', 'CN91', 'NV89003', 'HV89000002', '2026-12-10T08:55:00', NULL, N'$(InvoicePaid)', N'Thẻ',   '2026-12-10T09:00:00', 10000000.00, 0.00),
        ('HD89000006', 'CN92', 'NV89004', 'HV89000002', '2026-11-10T08:55:00', NULL, N'$(InvoicePaid)', N'VNPay', '2026-11-10T09:00:00', 10000000.00, 0.00);

    INSERT INTO dbo.CHI_TIET_HOA_DON (MaHD, MaDong, LoaiDong, MaSP, MaGoi, DonGiaChot, SoLuong, GiamGiaDong)
    VALUES
        ('HD89000001', 1, '$(LinePackage)', NULL, 'PT_FX', 10000000, 1, 0),
        ('HD89000002', 1, '$(LinePackage)', NULL, 'PT_FX', 10000000, 1, 0),
        ('HD89000003', 1, '$(LinePackage)', NULL, 'PT_FX', 10000000, 1, 0),
        ('HD89000004', 1, '$(LinePackage)', NULL, 'PT_FX', 10000000, 1, 0),
        ('HD89000005', 1, '$(LinePackage)', NULL, 'PT_FX', 10000000, 1, 0),
        ('HD89000006', 1, '$(LinePackage)', NULL, 'PT_FX', 10000000, 1, 0);

    INSERT INTO dbo.GOI_DA_MUA (
        MaGoiDaMua, MaGoi, MaHD, MaDong, MaCNApDung,
        NgayKichHoat, NgayHetHan, SoBuoiConLai, TrangThai
    )
    VALUES
        ('GM89000001', 'PT_FX', 'HD89000001', 1, 'CN91', '2026-11-01T10:00:00', '2027-05-01T10:00:00',  7, N'$(PackageActive)'),
        ('GM89000002', 'PT_FX', 'HD89000002', 1, 'CN91', NULL,                  NULL,                  10, N'$(PackageInactive)'),
        ('GM89000003', 'PT_FX', 'HD89000003', 1, 'CN91', NULL,                  NULL,                  10, N'$(PackageInactive)'),
        ('GM89000004', 'PT_FX', 'HD89000004', 1, 'CN91', '2026-12-10T10:00:00', '2027-06-10T10:00:00',  9, N'$(PackageActive)'),
        ('GM89000005', 'PT_FX', 'HD89000005', 1, 'CN91', '2026-12-10T10:00:00', '2027-06-10T10:00:00',  9, N'$(PackageActive)'),
        ('GM89000006', 'PT_FX', 'HD89000006', 1, 'CN92', NULL,                  NULL,                  10, N'$(PackageInactive)');

    INSERT INTO dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau)
    VALUES
        ('GD89000001', 'HV89000001', 'HD89000001', N'$(PointEarn)', 100, '2026-11-01T09:00:00', 'TT-HD89000001-TICH'),
        ('GD89000002', 'HV89000001', 'HD89000002', N'$(PointEarn)', 100, '2026-12-09T09:00:00', 'TT-HD89000002-TICH'),
        ('GD89000003', 'HV89000002', 'HD89000003', N'$(PointEarn)', 100, '2026-12-09T09:00:00', 'TT-HD89000003-TICH'),
        ('GD89000004', 'HV89000001', 'HD89000004', N'$(PointEarn)', 100, '2026-12-10T09:00:00', 'TT-HD89000004-TICH'),
        ('GD89000005', 'HV89000002', 'HD89000005', N'$(PointEarn)', 100, '2026-12-10T09:00:00', 'TT-HD89000005-TICH'),
        ('GD89000006', 'HV89000002', 'HD89000006', N'$(PointEarn)', 100, '2026-11-10T09:00:00', 'TT-HD89000006-TICH');

    INSERT INTO dbo.TH_CHI_TIEU_NGAY (MaHV, Ngay, TongChiTieuHopLe)
    VALUES
        ('HV89000001', '2026-11-01', 10000000.00),
        ('HV89000001', '2026-12-09', 10000000.00),
        ('HV89000001', '2026-12-10', 10000000.00),
        ('HV89000002', '2026-11-10', 10000000.00),
        ('HV89000002', '2026-12-09', 10000000.00),
        ('HV89000002', '2026-12-10', 10000000.00);

    INSERT INTO dbo.TH_DOANH_THU_NGAY (Ngay, MaCN, DoanhThuSP, DoanhThuGoi, SoHoaDon)
    VALUES
        ('2026-11-01', 'CN91', 0.00, 10000000.00, 1),
        ('2026-11-10', 'CN92', 0.00, 10000000.00, 1),
        ('2026-12-09', 'CN91', 0.00, 20000000.00, 2),
        ('2026-12-10', 'CN91', 0.00, 20000000.00, 2);

    -- 2.6 Lịch hẹn PT khởi đầu (5 lịch)
    --   LH89000001: Đã hoàn thành, NV89001 tại CN91 (2026-11-10 09:00) -> hoa hồng CN91 trước điều chuyển
    --   LH89000002: Đã hoàn thành, NV89005 tại CN91 (2026-11-12 09:00) -> NV đã đổi chức vụ vẫn giữ hoa hồng (BR 66)
    --   LH89000003: Đã đặt, NV89001 tại CN91 (2026-11-16 10:00) -> chặn điều chuyển NV89001 lúc 2026-11-15 12:00 (BR 65)
    --   LH89000004: Đã đặt, NV89002 tại CN91 (2026-12-12 08:00, GM89000004) -> FL-10 Order 1 (KB3.2 hoàn thành vs KB8)
    --   LH89000005: Đã đặt, NV89002 tại CN91 (2026-12-15 10:00, GM89000005) -> FL-10 Order 2 (KB8 hủy HD vs KB3.2)
    INSERT INTO dbo.LICH_HEN_PT (
        MaLichHen, MaHV, MaPT, MaCN, MaGoiDaMua, NgayGioTap, TrangThai, DanhGia, ThoiDiemHuy
    )
    VALUES
        ('LH89000001', 'HV89000001', 'NV89001', 'CN91', 'GM89000001', '2026-11-10T09:00:00', N'$(PtCompleted)', 5,    NULL),
        ('LH89000002', 'HV89000001', 'NV89005', 'CN91', 'GM89000001', '2026-11-12T09:00:00', N'$(PtCompleted)', NULL, NULL),
        ('LH89000003', 'HV89000001', 'NV89001', 'CN91', 'GM89000001', '2026-11-16T10:00:00', N'$(PtBooked)',    NULL, NULL),
        ('LH89000004', 'HV89000001', 'NV89002', 'CN91', 'GM89000004', '2026-12-12T08:00:00', N'$(PtBooked)',    NULL, NULL),
        ('LH89000005', 'HV89000002', 'NV89002', 'CN91', 'GM89000005', '2026-12-15T10:00:00', N'$(PtBooked)',    NULL, NULL);
END;

COMMIT TRANSACTION;

IF @Action = 'RESET'
    PRINT N'[OK] Đã reset bộ fixture PT & QLNS (CN91/CN92, NV89001..005, HV89000001..02, HD/GM89000001..06, LH89000001..05).';
ELSE
    PRINT N'[OK] Đã dọn sạch toàn bộ dữ liệu fixture PT & QLNS khỏi DB.';
GO
