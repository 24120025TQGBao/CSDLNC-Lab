:r db/constants.sql
-- ============================================================================
-- FL-14: Bộ kiểm thử tái lập cho phân hệ Lịch hẹn PT & Quản lý nhân sự
--   (1) Đặt lịch, kiểm tra đầu vào, phạm vi gói & từ chối đặt trùng (KB3.1)
--   (2) Chuyển trạng thái, ca biên hủy 2h00m00s vs 1h59m59s, hủy lặp, NULL (KB3.2)
--   (3) Chuyển giao PT, điều chuyển chi nhánh, hoa hồng tách chi nhánh & đối soát
--       (KB3.3*, KB4.2, KB4.1, KB4.3*)
--
-- Cách chạy (sau khi chạy tests/pt_qlns/fixture_pt_qlns_reset.sql -v Action=RESET):
--   sqlcmd -S . -E -C -b -I -f 65001 -d FitLifeHub -i tests/pt_qlns/test_FL14_pt_hr_fixtures.sql
-- ============================================================================

SET NOCOUNT ON;
SET XACT_ABORT OFF;
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

IF OBJECT_ID('tempdb..#KQ') IS NOT NULL DROP TABLE #KQ;
CREATE TABLE #KQ (
    STT     INT IDENTITY(1, 1) PRIMARY KEY,
    Nhom    NVARCHAR(30)  NOT NULL,
    Ca      NVARCHAR(160) NOT NULL,
    KetQua  NVARCHAR(10)  NOT NULL,
    GhiChu  NVARCHAR(500) NOT NULL
);

DECLARE @Err INT, @Msg NVARCHAR(4000);
DECLARE @MaLH CHAR(10), @MaDot CHAR(8);
DECLARE @Buoi SMALLINT, @TT NVARCHAR(20), @NgayKH DATETIME2(0), @NgayHH DATETIME2(0);
DECLARE @NgayKHSau DATETIME2(0), @NgayHHSau DATETIME2(0);

-- ============================================================================
-- PHẦN A: KB3.1 — ĐẶT LỊCH, RÀNG BUỘC THỜI GIAN/PHẠM VI & CHỐNG ĐẶT TRÙNG
-- ============================================================================

-- A1. Lệch đầu giờ (phút <> 0) -> lỗi 52002 (BR 53)
SET @Err = 0; SET @Msg = N''; SET @MaLH = 'LH89000020';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_DatLich 'HV89000001', 'NV89002', 'CN91', 'GM89000001', '2026-12-18T18:30:00', '2026-12-12T10:00:00', @MaLH OUTPUT;
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (N'KB3.1', N'A1. Ca không đúng đầu giờ (18:30) bị chặn (52002)', CASE WHEN @Err = 52002 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'Err=', @Err, N' | ', @Msg));

-- A2. Giờ tập <= thời điểm đặt -> lỗi 52003 (BR 58)
SET @Err = 0; SET @Msg = N''; SET @MaLH = 'LH89000020';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_DatLich 'HV89000001', 'NV89002', 'CN91', 'GM89000001', '2026-12-12T10:00:00', '2026-12-12T10:00:00', @MaLH OUTPUT;
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (N'KB3.1', N'A2. NgayGioTap <= ThoiDiemDat bị chặn (52003)', CASE WHEN @Err = 52003 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'Err=', @Err, N' | ', @Msg));

-- A3. Ngoài giờ mở cửa (ca 22:00–23:00 khi đóng cửa 22:00) -> lỗi 52012 (BR 58)
SET @Err = 0; SET @Msg = N''; SET @MaLH = 'LH89000020';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_DatLich 'HV89000001', 'NV89002', 'CN91', 'GM89000001', '2026-12-18T22:00:00', '2026-12-12T10:00:00', @MaLH OUTPUT;
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (N'KB3.1', N'A3. Ca 22:00 vượt giờ đóng cửa 22:00 bị chặn (52012)', CASE WHEN @Err = 52012 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'Err=', @Err, N' | ', @Msg));

-- A4. Sai phạm vi chi nhánh MaCNApDung (GM89000001 chỉ áp dụng CN91, đặt tại CN92) -> lỗi 52018 (BR 76)
SET @Err = 0; SET @Msg = N''; SET @MaLH = 'LH89000020';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_DatLich 'HV89000001', 'NV89004', 'CN92', 'GM89000001', '2026-12-18T10:00:00', '2026-12-12T10:00:00', @MaLH OUTPUT;
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (N'KB3.1', N'A4. Đặt sai chi nhánh áp dụng MaCNApDung bị chặn (52018)', CASE WHEN @Err = 52018 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'Err=', @Err, N' | ', @Msg));

-- A5. Đặt hợp lệ lần đầu trên gói chưa kích hoạt GM89000002 (HV1, NV89002, CN91, 2026-12-18 18:00)
SET @Err = 0; SET @Msg = N''; SET @MaLH = 'LH89000021';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_DatLich 'HV89000001', 'NV89002', 'CN91', 'GM89000002', '2026-12-18T18:00:00', '2026-12-12T10:00:00', @MaLH OUTPUT;
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
SELECT @Buoi = SoBuoiConLai, @TT = TrangThai, @NgayKH = NgayKichHoat, @NgayHH = NgayHetHan
FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000002';
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB3.1',
    N'A5. Đặt lần đầu kích hoạt GM89000002 (SoBuoi 10->9, NgayKichHoat=@Now, NgayHetHan=+6T)',
    CASE WHEN @Err = 0 AND @Buoi = 9 AND @TT = N'$(PackageActive)'
              AND @NgayKH = '2026-12-12T10:00:00' AND @NgayHH = '2027-06-12T10:00:00'
         THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'Err=', @Err, N', SoBuoi=', @Buoi, N', TT=', @TT, N', KH=', CONVERT(VARCHAR(19), @NgayKH, 120), N', HH=', CONVERT(VARCHAR(19), @NgayHH, 120))
);

-- A6. Trùng HLV (HV2 đặt cùng NV89002 lúc 2026-12-18 18:00) -> 52023, GM89000003 giữ nguyên 10 buổi
SET @Err = 0; SET @Msg = N''; SET @MaLH = 'LH89000022';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_DatLich 'HV89000002', 'NV89002', 'CN91', 'GM89000003', '2026-12-18T18:00:00', '2026-12-12T10:05:00', @MaLH OUTPUT;
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
SELECT @Buoi = SoBuoiConLai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000003';
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB3.1',
    N'A6. Trùng HLV bị từ chối (52023), gói GM89000003 không bị trừ buổi (=10)',
    CASE WHEN @Err = 52023 AND @Buoi = 10 THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'Err=', @Err, N', GM3.SoBuoiConLai=', @Buoi)
);

-- A7. Trùng hội viên qua 2 gói (HV1 dùng GM89000001 đặt NV89001 cùng 2026-12-18 18:00) -> 52024, GM1 giữ 7 buổi
SET @Err = 0; SET @Msg = N''; SET @MaLH = 'LH89000023';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_DatLich 'HV89000001', 'NV89001', 'CN91', 'GM89000001', '2026-12-18T18:00:00', '2026-12-12T10:05:00', @MaLH OUTPUT;
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
SELECT @Buoi = SoBuoiConLai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000001';
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB3.1',
    N'A7. Trùng hội viên (2 gói / 2 HLV cùng giờ) bị từ chối (52024), GM1 giữ nguyên (=7)',
    CASE WHEN @Err = 52024 AND @Buoi = 7 THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'Err=', @Err, N', GM1.SoBuoiConLai=', @Buoi)
);

-- ============================================================================
-- PHẦN B: KB3.2 — CHUYỂN TRẠNG THÁI, CA BIÊN HỦY 2H & CHẶN HỦY LẶP / NULL
-- ============================================================================

-- B1. Trạng thái đích NULL và chuỗi rỗng bị chặn đúng lỗi 52031
DECLARE @ErrNull INT = 0, @ErrEmpty INT = 0;
BEGIN TRY EXEC dbo.usp_LichHenPT_ChuyenTrangThai 'LH89000021', NULL, NULL, '2026-12-18T15:00:00'; END TRY
BEGIN CATCH SET @ErrNull = ERROR_NUMBER(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
BEGIN TRY EXEC dbo.usp_LichHenPT_ChuyenTrangThai 'LH89000021', N'   ', NULL, '2026-12-18T15:00:00'; END TRY
BEGIN CATCH SET @ErrEmpty = ERROR_NUMBER(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB3.2',
    N'B1. @TrangThaiMoi = NULL hoặc rỗng báo đúng lỗi 52031',
    CASE WHEN @ErrNull = 52031 AND @ErrEmpty = 52031 THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'ErrNull=', @ErrNull, N', ErrEmpty=', @ErrEmpty)
);

-- B2. Hoàn thành trước NgayGioTap + 60 phút bị chặn (52038)
SET @Err = 0; SET @Msg = N'';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_ChuyenTrangThai 'LH89000021', N'$(PtCompleted)', NULL, '2026-12-18T18:59:59';
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (N'KB3.2', N'B2. Hoàn thành trước khi kết thúc ca 60 phút bị chặn (52038)', CASE WHEN @Err = 52038 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'Err=', @Err, N' | ', @Msg));

-- B3. Hội viên hủy tại ĐÚNG mốc 2h00m00s (16:00:00 cho ca 18:00:00) -> HOÀN 1 buổi, giữ nguyên mốc kích hoạt/hết hạn
SET @Err = 0; SET @Msg = N'';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_ChuyenTrangThai 'LH89000021', N'$(PtCanceled)', 'HOI_VIEN', '2026-12-18T16:00:00';
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
SELECT @Buoi = SoBuoiConLai, @NgayKHSau = NgayKichHoat, @NgayHHSau = NgayHetHan
FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000002';
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB3.2',
    N'B3. Hội viên hủy đúng mốc 2h00m00s -> hoàn 1 buổi (9->10), giữ nguyên NgayKichHoat/NgayHetHan',
    CASE WHEN @Err = 0 AND @Buoi = 10 AND @NgayKHSau = @NgayKH AND @NgayHHSau = @NgayHH THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'Err=', @Err, N', GM2.SoBuoi=', @Buoi, N', GiuMoc=', CASE WHEN @NgayKHSau = @NgayKH AND @NgayHHSau = @NgayHH THEN N'YES' ELSE N'NO' END)
);

-- B4. Hủy lặp lịch đã hủy LH89000021 -> lỗi 52037, KHÔNG hoàn buổi lần 2
SET @Err = 0; SET @Msg = N'';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_ChuyenTrangThai 'LH89000021', N'$(PtCanceled)', 'HOI_VIEN', '2026-12-18T16:00:00';
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
SELECT @Buoi = SoBuoiConLai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000002';
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB3.2',
    N'B4. Hủy lặp bị chặn (52037), không hoàn buổi lần 2 (GM2 vẫn = 10)',
    CASE WHEN @Err = 52037 AND @Buoi = 10 THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'Err=', @Err, N', GM2.SoBuoi=', @Buoi)
);

-- B5. Đặt lại đúng khung 2026-12-18 18:00 sau khi hủy, rồi hội viên hủy tại 1h59m59s (16:00:01) -> KHÔNG hoàn buổi
SET @Err = 0; SET @Msg = N''; SET @MaLH = 'LH89000024';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_DatLich 'HV89000001', 'NV89002', 'CN91', 'GM89000002', '2026-12-18T18:00:00', '2026-12-18T16:00:00', @MaLH OUTPUT;
    EXEC dbo.usp_LichHenPT_ChuyenTrangThai 'LH89000024', N'$(PtCanceled)', 'HOI_VIEN', '2026-12-18T16:00:01';
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
SELECT @Buoi = SoBuoiConLai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000002';
SELECT @TT = TrangThai FROM dbo.LICH_HEN_PT WHERE MaLichHen = 'LH89000024';
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB3.2',
    N'B5. Đặt lại ca đã hủy & hội viên hủy lúc 1h59m59s -> Hủy nhưng KHÔNG hoàn buổi (GM2 10->9)',
    CASE WHEN @Err = 0 AND @TT = N'$(PtCanceled)' AND @Buoi = 9 THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'Err=', @Err, N', LH24=', @TT, N', GM2.SoBuoi=', @Buoi)
);

-- B6. Hủy do PT trong vòng < 2h (17:30 cho ca 18:00) -> VẪN hoàn 1 buổi (BR 56)
SET @Err = 0; SET @Msg = N''; SET @MaLH = 'LH89000025';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_DatLich 'HV89000001', 'NV89002', 'CN91', 'GM89000002', '2026-12-18T18:00:00', '2026-12-18T16:30:00', @MaLH OUTPUT;
    EXEC dbo.usp_LichHenPT_ChuyenTrangThai 'LH89000025', N'$(PtCanceled)', 'PT', '2026-12-18T17:30:00';
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
SELECT @Buoi = SoBuoiConLai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000002';
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB3.2',
    N'B6. PT hủy sát giờ (< 2h) vẫn hoàn 1 buổi cho hội viên (GM2 9->8->9)',
    CASE WHEN @Err = 0 AND @Buoi = 9 THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'Err=', @Err, N', GM2.SoBuoi=', @Buoi)
);

-- ============================================================================
-- PHẦN C: KB3.3*, KB4.2, KB4.1, KB4.3* — CHUYỂN GIAO, ĐIỀU CHUYỂN & HOA HỒNG
-- ============================================================================

-- C1. Điều chuyển NV89001 (CN91 -> CN92 lúc 2026-11-15 12:00) khi còn lịch Đã đặt LH89000003 (16/11) -> CHẶN 52086 (BR 65)
SET @Err = 0; SET @Msg = N''; SET @MaDot = 'CT890011';
BEGIN TRY
    EXEC dbo.usp_NhanVien_DieuChuyenChiNhanh 'NV89001', 'CN92', '2026-11-15T12:00:00', @MaDot OUTPUT;
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (N'KB4.2', N'C1. Chặn điều chuyển NV89001 khi còn lịch Đã đặt LH89000003 từ mốc chuyển (52086)', CASE WHEN @Err = 52086 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'Err=', @Err, N' | ', @Msg));

-- C2. Chuyển giao LH89000003 từ NV89001 sang NV89002 (KB3.3*): giữ MaCN=CN91, không trừ thêm buổi GM1 (=7)
SET @Err = 0; SET @Msg = N'';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_ChuyenGiaoPT 'LH89000003', 'NV89002';
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
DECLARE @PTMoi CHAR(7), @CNLich CHAR(4);
SELECT @PTMoi = MaPT, @CNLich = MaCN FROM dbo.LICH_HEN_PT WHERE MaLichHen = 'LH89000003';
SELECT @Buoi = SoBuoiConLai FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua = 'GM89000001';
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB3.3*',
    N'C2. Chuyển giao LH89000003 sang NV89002 thành công, giữ MaCN=CN91, GM1 giữ nguyên 7 buổi',
    CASE WHEN @Err = 0 AND @PTMoi = 'NV89002' AND @CNLich = 'CN91' AND @Buoi = 7 THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'Err=', @Err, N', MaPT=', @PTMoi, N', MaCN=', @CNLich, N', GM1.SoBuoi=', @Buoi)
);

-- C3. Điều chuyển NV89001 (CN91 -> CN92 lúc 2026-11-15 12:00:00) sau khi chuyển giao -> THÀNH CÔNG
SET @Err = 0; SET @Msg = N''; SET @MaDot = 'CT890011';
BEGIN TRY
    EXEC dbo.usp_NhanVien_DieuChuyenChiNhanh 'NV89001', 'CN92', '2026-11-15T12:00:00', @MaDot OUTPUT;
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
DECLARE @CNHienTai CHAR(4), @DenLucCu DATETIME2(0), @TuLucMoi DATETIME2(0), @DenLucMoi DATETIME2(0);
SELECT @CNHienTai = ChiNhanhHienTai FROM dbo.NHAN_VIEN WHERE MaNV = 'NV89001';
SELECT @DenLucCu = DenLuc FROM dbo.LICH_SU_CONG_TAC WHERE MaDot = 'CT890001';
SELECT @TuLucMoi = TuLuc, @DenLucMoi = DenLuc FROM dbo.LICH_SU_CONG_TAC WHERE MaDot = 'CT890011';
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB4.2',
    N'C3. Điều chuyển NV89001 (CN91->CN92 lúc 15/11 12:00): đóng CT890001, mở CT890011, cập nhật ChiNhanhHienTai',
    CASE WHEN @Err = 0 AND @CNHienTai = 'CN92' AND @DenLucCu = '2026-11-15T12:00:00'
              AND @TuLucMoi = '2026-11-15T12:00:00' AND @DenLucMoi IS NULL
         THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'Err=', @Err, N', CN=', @CNHienTai, N', DenLucCu=', CONVERT(VARCHAR(19), @DenLucCu, 120), N', TuLucMoi=', CONVERT(VARCHAR(19), @TuLucMoi, 120))
);

-- C4. Sau khi chuyển sang CN92, đặt NV89001 tại CN91 lúc 20/11 bị chặn (52022 - BR 52)
SET @Err = 0; SET @Msg = N''; SET @MaLH = 'LH89000026';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_DatLich 'HV89000001', 'NV89001', 'CN91', 'GM89000001', '2026-11-20T09:00:00', '2026-11-16T09:00:00', @MaLH OUTPUT;
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (N'KB3.1', N'C4. Sau điều chuyển, đặt NV89001 tại CN cũ (CN91) bị chặn (52022)', CASE WHEN @Err = 52022 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'Err=', @Err, N' | ', @Msg));

-- C5. Chặn điều chuyển chồng khoảng với đợt đã đóng (mốc 2026-11-10 < DenLuc 2026-11-15 -> 52087, BR 63)
SET @Err = 0; SET @Msg = N''; SET @MaDot = 'CT890012';
BEGIN TRY
    EXEC dbo.usp_NhanVien_DieuChuyenChiNhanh 'NV89001', 'CN91', '2026-11-10T00:00:00', @MaDot OUTPUT;
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (N'KB4.2', N'C5. Chặn điều chuyển lùi thời điểm chồng đợt đã đóng (52087 - BR 63)', CASE WHEN @Err = 52087 THEN N'PASS' ELSE N'FAIL' END, CONCAT(N'Err=', @Err, N' | ', @Msg));

-- C6. Đặt & hoàn thành 1 buổi cho NV89001 tại CN mới (CN92, 2026-11-20 09:00, gói GM89000006)
SET @Err = 0; SET @Msg = N''; SET @MaLH = 'LH89000027';
BEGIN TRY
    EXEC dbo.usp_LichHenPT_DatLich 'HV89000002', 'NV89001', 'CN92', 'GM89000006', '2026-11-20T09:00:00', '2026-11-16T09:00:00', @MaLH OUTPUT;
    EXEC dbo.usp_LichHenPT_ChuyenTrangThai 'LH89000027', N'$(PtCompleted)', NULL, '2026-11-20T10:00:00';
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
SELECT @TT = TrangThai FROM dbo.LICH_HEN_PT WHERE MaLichHen = 'LH89000027';
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB3.1+3.2',
    N'C6. NV89001 dạy & hoàn thành buổi tập tại CN92 sau điều chuyển (LH89000027)',
    CASE WHEN @Err = 0 AND @TT = N'$(PtCompleted)' THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'Err=', @Err, N', LH27=', @TT)
);

-- C7. Đối soát lịch sử công tác tháng 11/2026 (KB4.3*) cho NV89001 -> kỳ vọng 0 dòng sai lệch
CREATE TABLE #DoiSoat (
    MaLichHen CHAR(10), MaPT CHAR(7), HoTen NVARCHAR(100), NgayGioTap DATETIME2(0),
    MaCN_LichHen CHAR(4), MaCN_CongTac CHAR(4), TuLuc DATETIME2(0), DenLuc DATETIME2(0)
);
INSERT INTO #DoiSoat
EXEC dbo.usp_PT_DoiSoatLichSuCongTac @Nam = 2026, @Thang = 11, @MaPT = 'NV89001';
DECLARE @SoLech INT = (SELECT COUNT(*) FROM #DoiSoat);
DROP TABLE #DoiSoat;
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB4.3*',
    N'C7. Đối soát lịch sử công tác tháng 11 cho NV89001 (chuyển giữa tháng) -> 0 dòng sai lệch',
    CASE WHEN @SoLech = 0 THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'SoDongSaiLech=', @SoLech)
);

-- C8. Kiểm chứng dữ liệu nguồn hoa hồng tháng 11/2026 & chạy không lỗi usp_PT_TinhHoaHongThang (KB4.1)
--     (Lưu ý: vì KB4.1 trả 2 tập kết quả khác số cột nên T-SQL không dùng INSERT...EXEC được;
--      run_FL14_repeatability.ps1 sẽ gọi trực tiếp usp_PT_TinhHoaHongThang qua sqlcmd
--      và assert từng cột TongBuoiThang, TongHoaHong, TongThuNhapThang cho cả 2 tập kết quả.)
DECLARE @HH_NV1_CN91 DECIMAL(19, 2), @HH_NV1_CN92 DECIMAL(19, 2), @HH_NV5_CN91 DECIMAL(19, 2);
SELECT
    @HH_NV1_CN91 = SUM(CASE WHEN lh.MaPT = 'NV89001' AND lh.MaCN = 'CN91' THEN CAST(0.30 * (CAST(ct.SoLuong AS BIGINT) * ct.DonGiaChot - ct.GiamGiaDong) / gdv.SoBuoi AS DECIMAL(19, 2)) ELSE 0 END),
    @HH_NV1_CN92 = SUM(CASE WHEN lh.MaPT = 'NV89001' AND lh.MaCN = 'CN92' THEN CAST(0.30 * (CAST(ct.SoLuong AS BIGINT) * ct.DonGiaChot - ct.GiamGiaDong) / gdv.SoBuoi AS DECIMAL(19, 2)) ELSE 0 END),
    @HH_NV5_CN91 = SUM(CASE WHEN lh.MaPT = 'NV89005' AND lh.MaCN = 'CN91' THEN CAST(0.30 * (CAST(ct.SoLuong AS BIGINT) * ct.DonGiaChot - ct.GiamGiaDong) / gdv.SoBuoi AS DECIMAL(19, 2)) ELSE 0 END)
FROM dbo.LICH_HEN_PT AS lh
JOIN dbo.GOI_DA_MUA AS gdm      ON gdm.MaGoiDaMua = lh.MaGoiDaMua
JOIN dbo.GOI_DICH_VU AS gdv     ON gdv.MaGoi = gdm.MaGoi
JOIN dbo.CHI_TIET_HOA_DON AS ct ON ct.MaHD = gdm.MaHD AND ct.MaDong = gdm.MaDong
WHERE lh.TrangThai = N'$(PtCompleted)'
  AND lh.NgayGioTap >= '2026-11-01T00:00:00'
  AND lh.NgayGioTap <  '2026-12-01T00:00:00'
  AND lh.MaPT IN ('NV89001', 'NV89004', 'NV89005');

INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB4.1',
    N'C8. Dữ liệu nguồn hoa hồng tháng 11 khớp CN91=300k & CN92=300k (NV89001) và 300k (NV89005)',
    CASE WHEN @HH_NV1_CN91 = 300000.00 AND @HH_NV1_CN92 = 300000.00 AND @HH_NV5_CN91 = 300000.00
         THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'NV1@CN91=', @HH_NV1_CN91, N', NV1@CN92=', @HH_NV1_CN92, N', NV5@CN91=', @HH_NV5_CN91)
);

-- C9. Điều chuyển Quản lý chi nhánh NV89003 (CN91 -> CN92) -> gỡ MaNVQuanLy của CN91 về NULL (BR 62)
SET @Err = 0; SET @Msg = N''; SET @MaDot = 'CT890013';
BEGIN TRY
    EXEC dbo.usp_NhanVien_DieuChuyenChiNhanh 'NV89003', 'CN92', '2026-12-12T11:00:00', @MaDot OUTPUT;
END TRY
BEGIN CATCH SELECT @Err = ERROR_NUMBER(), @Msg = ERROR_MESSAGE(); IF XACT_STATE() <> 0 ROLLBACK; END CATCH;
DECLARE @QLCN91 CHAR(7);
SELECT @QLCN91 = MaNVQuanLy FROM dbo.CHI_NHANH WHERE MaCN = 'CN91';
INSERT INTO #KQ (Nhom, Ca, KetQua, GhiChu)
VALUES (
    N'KB4.2',
    N'C9. Điều chuyển Quản lý NV89003 khỏi CN91 tự động gỡ CHI_NHANH.MaNVQuanLy = NULL (BR 62)',
    CASE WHEN @Err = 0 AND @QLCN91 IS NULL THEN N'PASS' ELSE N'FAIL' END,
    CONCAT(N'Err=', @Err, N', CN91.MaNVQuanLy=', COALESCE(@QLCN91, 'NULL'))
);

-- ============================================================================
-- XUẤT KẾT QUẢ TỔNG HỢP FL-14 & BÁO CÁO KB4.1 MINH HỌA CHO NV89001
-- ============================================================================
SELECT STT, Nhom, Ca, KetQua, GhiChu FROM #KQ ORDER BY STT;

PRINT N'--- Minh họa đầu ra 2 tầng của KB4.1 (usp_PT_TinhHoaHongThang) cho NV89001 tháng 11/2026 ---';
EXEC dbo.usp_PT_TinhHoaHongThang @Nam = 2026, @Thang = 11, @MaPT = 'NV89001';

PRINT N'--- Minh họa đầu ra 2 tầng của KB4.1 cho HLV 0 buổi (NV89004) và NV đổi chức vụ (NV89005) ---';
EXEC dbo.usp_PT_TinhHoaHongThang @Nam = 2026, @Thang = 11, @MaPT = 'NV89004';
EXEC dbo.usp_PT_TinhHoaHongThang @Nam = 2026, @Thang = 11, @MaPT = 'NV89005';

IF EXISTS (SELECT 1 FROM #KQ WHERE KetQua <> N'PASS')
    THROW 52914, N'FL-14 có ít nhất 1 ca kiểm thử FAIL.', 1;
GO
