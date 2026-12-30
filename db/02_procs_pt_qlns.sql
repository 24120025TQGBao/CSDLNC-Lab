:r db/constants.sql
-- ============================================================================
-- Phân hệ Lịch hẹn PT & Quản lý nhân sự (PT-TVP) - Người phụ trách: Thư
-- Phạm vi Mốc 1 (FL-02 + KB4):
--   * KB3.1  : dbo.usp_LichHenPT_DatLich          (Đặt lịch PT & chống đặt trùng)
--   * KB3.2  : dbo.usp_LichHenPT_ChuyenTrangThai  (Hoàn thành / Hủy & hoàn buổi)
--   * KB3.3* : dbo.usp_LichHenPT_ChuyenGiaoPT     (Chuyển giao lịch Đã đặt cho HLV khác)
--   * KB4.1  : dbo.usp_PT_TinhHoaHongThang        (Hoa hồng theo chi nhánh & thu nhập tháng)
--   * KB4.2  : dbo.usp_NhanVien_DieuChuyenChiNhanh (Điều chuyển nhân sự giữa chi nhánh)
--   * KB4.3* : dbo.usp_PT_DoiSoatLichSuCongTac    (Đối soát chi nhánh lịch PT & lịch sử công tác)
--
-- Cách chạy bằng sqlcmd từ thư mục gốc repository (sau db/01_schema.sql):
--   sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHub -i db/02_procs_pt_qlns.sql
--
-- Quy ước dùng chung (docs/demo-contract.md):
--   * RCSI bật sẵn; mọi thao tác đọc để quyết định ghi lấy khóa tường minh
--     (UPDLOCK, HOLDLOCK) và xác thực lại sau khi lấy khóa.
--   * Thứ tự khóa cập nhật dùng chung:
--       NHAN_VIEN -> HOA_DON -> HOI_VIEN -> TON_KHO -> GOI_DA_MUA
--       -> CHECK_IN -> LICH_HEN_PT -> LICH_SU_DIEM -> TH_CHI_TIEU_NGAY -> TH_DOANH_THU_NGAY
--   * Các mệnh đề WHERE lọc theo filtered index dùng hằng literal (từ db/constants.sql)
--     và bật đủ 7 tùy chọn SET bắt buộc để tránh lỗi 1934.
--   * Dải mã lỗi phân hệ PT & Nhân sự: 52001–52099.
--     - 52001–52029: KB3.1 (Đặt lịch hẹn PT)
--     - 52030–52049: KB3.2 (Chuyển trạng thái lịch hẹn PT)
--     - 52050–52069: KB3.3* (Chuyển giao lịch hẹn PT)
--     - 52070–52074: KB4.1 (Hoa hồng & thu nhập tháng PT)
--     - 52075–52079: KB4.3* (Đối soát lịch sử công tác & chi nhánh buổi tập PT)
--     - 52080–52099: KB4.2 (Điều chuyển nhân sự)
--   * Các tham số thời điểm tùy chọn (@ThoiDiemDat, @ThoiDiemThucHien, @ThoiDiemChuyen)
--     chỉ dùng khi kiểm thử/fixture trên mốc snapshot cố định (FL-09, FL-10, FL-14);
--     khi vận hành thực tế để NULL để thủ tục tự chốt SYSDATETIME() theo quy ước @Now*.
-- ============================================================================

SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

-- ============================================================================
-- SEQUENCE sinh mã tự động không đụng mã dữ liệu lịch sử (data-gen)
--   * LICH_HEN_PT.MaLichHen   CHAR(10): LH90000000..LH99999999 (seed: LH00000001..~LH00160061)
--   * LICH_SU_CONG_TAC.MaDot  CHAR(8) : CT900000..CT999999     (seed: CT000001..~CT000144)
-- ============================================================================
IF OBJECT_ID(N'dbo.SEQ_LICH_HEN_PT', N'SO') IS NULL
BEGIN
    CREATE SEQUENCE dbo.SEQ_LICH_HEN_PT
        AS INT
        START WITH 90000000
        INCREMENT BY 1
        MINVALUE 90000000
        MAXVALUE 99999999
        NO CYCLE
        CACHE 100;
END;
GO

IF OBJECT_ID(N'dbo.SEQ_LICH_SU_CONG_TAC', N'SO') IS NULL
BEGIN
    CREATE SEQUENCE dbo.SEQ_LICH_SU_CONG_TAC
        AS INT
        START WITH 900000
        INCREMENT BY 1
        MINVALUE 900000
        MAXVALUE 999999
        NO CYCLE
        CACHE 50;
END;
GO


/* ============================================================================
   FL-02 / KB3.1: Đặt lịch hẹn PT mới & chống đặt trùng (Overbooking)
   Thứ tự khóa (docs/demo-contract.md): NHAN_VIEN -> HOI_VIEN -> GOI_DA_MUA -> LICH_HEN_PT
   Quy tắc áp dụng: BR 37, 44, 51–55, 57–58, 75–77
   Chống đặt trùng:
     - 2 câu EXISTS tách riêng dùng hằng literal N'$(PtBooked)' để seek trực tiếp
       UX_LICH_HEN_PT_CaHLV và UX_LICH_HEN_PT_CaHoiVien.
     - 2 filtered unique index bảo vệ tuyệt đối ở tầng lưu trữ khi có tranh chấp.
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_LichHenPT_DatLich
    @MaHV         CHAR(10),
    @MaPT         CHAR(7),
    @MaCN         CHAR(4),
    @MaGoiDaMua   CHAR(10),
    @NgayGioTap   DATETIME2(0),
    @ThoiDiemDat  DATETIME2(0) = NULL,
    @MaLichHen    CHAR(10)     = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @MaHVChuan   CHAR(10)     = NULLIF(LTRIM(RTRIM(@MaHV)), '');
    DECLARE @MaPTChuan   CHAR(7)      = NULLIF(LTRIM(RTRIM(@MaPT)), '');
    DECLARE @MaCNChuan   CHAR(4)      = NULLIF(LTRIM(RTRIM(@MaCN)), '');
    DECLARE @MaGoiChuan  CHAR(10)     = NULLIF(LTRIM(RTRIM(@MaGoiDaMua)), '');
    DECLARE @MaLHChuan   CHAR(10)     = NULLIF(LTRIM(RTRIM(@MaLichHen)), '');
    DECLARE @Now         DATETIME2(0) = COALESCE(@ThoiDiemDat, CONVERT(DATETIME2(0), SYSDATETIME()));
    DECLARE @GioTap      TIME(0);

    -- Kiểm tra tham số và quy tắc thời gian ca tập trước khi mở giao dịch (BR 53, BR 58)
    IF @MaHVChuan IS NULL OR @MaPTChuan IS NULL OR @MaCNChuan IS NULL OR @MaGoiChuan IS NULL OR @NgayGioTap IS NULL
        THROW 52001, N'Thiếu thông tin bắt buộc để đặt lịch hẹn PT.', 1;

    IF DATEPART(MINUTE, @NgayGioTap) <> 0 OR DATEPART(SECOND, @NgayGioTap) <> 0
        THROW 52002, N'Ca tập PT phải bắt đầu đúng đầu giờ (phút và giây bằng 0).', 1;

    IF @NgayGioTap <= @Now
        THROW 52003, N'Thời điểm tập phải lớn hơn thời điểm đặt lịch.', 1;

    SET @GioTap = CAST(@NgayGioTap AS TIME(0));

    DECLARE @PtChucVu        NVARCHAR(20);
    DECLARE @PtTrangThai     NVARCHAR(20);
    DECLARE @HvTrangThai     NVARCHAR(20);
    DECLARE @CnTrangThai     NVARCHAR(20);
    DECLARE @GioMoCua        TIME(0);
    DECLARE @GioDongCua      TIME(0);

    DECLARE @GoiTrangThai    NVARCHAR(20);
    DECLARE @GoiMaCNApDung   CHAR(4);
    DECLARE @GoiNgayKichHoat DATETIME2(0);
    DECLARE @GoiNgayHetHan   DATETIME2(0);
    DECLARE @GoiSoBuoiConLai SMALLINT;
    DECLARE @GoiMaDV         VARCHAR(10);
    DECLARE @GoiThoiHanThang TINYINT;
    DECLARE @GoiSoBuoiGoc    SMALLINT;
    DECLARE @HdMaHV          CHAR(10);
    DECLARE @HdTrangThai     NVARCHAR(20);
    DECLARE @HdNgayThanhToan DATETIME2(0);
    DECLARE @NgayHetHanDuKien DATETIME2(0);

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1. Khóa dòng NHAN_VIEN của PT trước (thứ tự khóa chung + tuần tự hóa với KB4.2, KB3.3*, BR 63)
        SELECT @PtChucVu    = ChucVu,
               @PtTrangThai = TrangThaiLamViec
        FROM dbo.NHAN_VIEN WITH (UPDLOCK, HOLDLOCK)
        WHERE MaNV = @MaPTChuan;

        IF @PtChucVu IS NULL
            THROW 52004, N'Huấn luyện viên không tồn tại.', 1;
        IF @PtChucVu <> N'$(RoleTrainer)'
            THROW 52005, N'Nhân viên được chọn không có chức vụ HLV.', 1;
        IF @PtTrangThai <> N'$(EmployeeWorking)'
            THROW 52006, N'Huấn luyện viên không ở trạng thái đang làm việc.', 1;

        -- 2. Khóa dòng HOI_VIEN trước GOI_DA_MUA (thứ tự khóa chung + tuần tự hóa đặt lịch cùng hội viên)
        SELECT @HvTrangThai = TrangThai
        FROM dbo.HOI_VIEN WITH (UPDLOCK, HOLDLOCK)
        WHERE MaHV = @MaHVChuan;

        IF @HvTrangThai IS NULL
            THROW 52007, N'Hội viên không tồn tại.', 1;
        IF @HvTrangThai <> N'$(Active)'
            THROW 52008, N'Hồ sơ hội viên không ở trạng thái đang hoạt động.', 1;

        -- 3. Kiểm tra chi nhánh, dịch vụ PT 1-1 và giờ mở cửa (đọc tham chiếu dưới RCSI)
        SELECT @CnTrangThai = TrangThai,
               @GioMoCua    = GioMoCua,
               @GioDongCua  = GioDongCua
        FROM dbo.CHI_NHANH
        WHERE MaCN = @MaCNChuan;

        IF @CnTrangThai IS NULL
            THROW 52009, N'Chi nhánh không tồn tại.', 1;
        IF @CnTrangThai <> N'$(Active)'
            THROW 52010, N'Chi nhánh không ở trạng thái đang hoạt động.', 1;

        IF NOT EXISTS (
            SELECT 1
            FROM dbo.CHI_NHANH_DICH_VU
            WHERE MaCN = @MaCNChuan
              AND MaDV = '$(ServicePt)'
        )
            THROW 52011, N'Chi nhánh không cung cấp dịch vụ PT 1-1.', 1;

        -- Ca PT dài 60 phút phải nằm trọn trong [GioMoCua, GioDongCua] (BR 53, BR 58)
        IF DATEDIFF(MINUTE, @GioMoCua, @GioDongCua) < 60
           OR @GioTap < @GioMoCua
           OR @GioTap > DATEADD(MINUTE, -60, @GioDongCua)
            THROW 52012, N'Khung giờ tập nằm ngoài giờ hoạt động của chi nhánh (ca tập dài 60 phút).', 1;

        -- 4. Khóa dòng GOI_DA_MUA và xác thực toàn bộ điều kiện gói (BR 51, 57, 58, 76, 77)
        SELECT @GoiTrangThai    = gdm.TrangThai,
               @GoiMaCNApDung   = gdm.MaCNApDung,
               @GoiNgayKichHoat = gdm.NgayKichHoat,
               @GoiNgayHetHan   = gdm.NgayHetHan,
               @GoiSoBuoiConLai = gdm.SoBuoiConLai,
               @GoiMaDV         = gdv.MaDV,
               @GoiThoiHanThang = gdv.ThoiHanThang,
               @GoiSoBuoiGoc    = gdv.SoBuoi,
               @HdMaHV          = hd.MaHV,
               @HdTrangThai     = hd.TrangThai,
               @HdNgayThanhToan = hd.NgayThanhToan
        FROM dbo.GOI_DA_MUA AS gdm WITH (UPDLOCK, HOLDLOCK)
        JOIN dbo.HOA_DON AS hd ON hd.MaHD = gdm.MaHD
        JOIN dbo.GOI_DICH_VU AS gdv ON gdv.MaGoi = gdm.MaGoi
        WHERE gdm.MaGoiDaMua = @MaGoiChuan;

        IF @GoiTrangThai IS NULL
            THROW 52013, N'Gói đã mua không tồn tại.', 1;
        IF @HdMaHV IS NULL OR @HdMaHV <> @MaHVChuan
            THROW 52014, N'Gói đã mua không thuộc hội viên này.', 1;
        IF @HdTrangThai <> N'$(InvoicePaid)'
            THROW 52015, N'Hóa đơn nguồn của gói chưa thanh toán hoặc đã bị hủy.', 1;
        IF @GoiMaDV <> '$(ServicePt)'
            THROW 52016, N'Gói đã mua không thuộc dịch vụ PT 1-1.', 1;
        IF @GoiTrangThai NOT IN (N'$(PackageInactive)', N'$(PackageActive)')
            THROW 52017, N'Gói PT đã hết hạn hoặc đã hủy, không thể đặt lịch.', 1;
        IF @GoiMaCNApDung IS NOT NULL AND @GoiMaCNApDung <> @MaCNChuan
            THROW 52018, N'Gói PT không áp dụng tại chi nhánh này.', 1;
        IF @GoiSoBuoiGoc IS NULL OR @GoiSoBuoiConLai IS NULL OR @GoiSoBuoiConLai <= 0
            THROW 52019, N'Gói PT không còn buổi khả dụng.', 1;

        -- Kiểm tra mốc kích hoạt và hạn sử dụng [NgayKichHoat, NgayHetHan) (BR 58, BR 77)
        IF @GoiTrangThai = N'$(PackageInactive)'
        BEGIN
            IF @HdNgayThanhToan IS NOT NULL AND @Now < @HdNgayThanhToan
                THROW 52020, N'Thời điểm đặt lịch không được sớm hơn thời điểm thanh toán hóa đơn.', 1;

            SET @NgayHetHanDuKien = COALESCE(@GoiNgayHetHan, DATEADD(MONTH, @GoiThoiHanThang, @Now));

            IF @NgayGioTap >= @NgayHetHanDuKien
                THROW 52021, N'Thời điểm tập vượt quá hạn sử dụng dự kiến của gói PT.', 1;
        END
        ELSE
        BEGIN
            IF @GoiNgayKichHoat IS NULL OR @GoiNgayHetHan IS NULL
                THROW 52021, N'Dữ liệu thời hạn của gói PT đang hiệu lực không hợp lệ.', 1;

            IF @Now >= @GoiNgayHetHan
               OR @NgayGioTap < @GoiNgayKichHoat
               OR @NgayGioTap >= @GoiNgayHetHan
                THROW 52021, N'Thời điểm tập nằm ngoài thời hạn hiệu lực của gói PT.', 1;
        END;

        -- 5. Đối chiếu lịch sử công tác của PT tại (MaCN, NgayGioTap) (BR 44, BR 52)
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.LICH_SU_CONG_TAC
            WHERE MaNV = @MaPTChuan
              AND MaCN = @MaCNChuan
              AND TuLuc <= @NgayGioTap
              AND (DenLuc IS NULL OR @NgayGioTap < DenLuc)
        )
            THROW 52022, N'Huấn luyện viên không thuộc biên chế chi nhánh này tại thời điểm tập.', 1;

        -- 6. Kiểm tra trùng lịch bằng 2 câu EXISTS tách riêng (mỗi câu seek đúng 1 filtered unique index - BR 54)
        IF EXISTS (
            SELECT 1
            FROM dbo.LICH_HEN_PT WITH (UPDLOCK, HOLDLOCK)
            WHERE MaPT = @MaPTChuan
              AND NgayGioTap = @NgayGioTap
              AND TrangThai = N'$(PtBooked)'
        )
            THROW 52023, N'Huấn luyện viên đã có lịch hẹn ở khung giờ này.', 1;

        IF EXISTS (
            SELECT 1
            FROM dbo.LICH_HEN_PT WITH (UPDLOCK, HOLDLOCK)
            WHERE MaHV = @MaHVChuan
              AND NgayGioTap = @NgayGioTap
              AND TrangThai = N'$(PtBooked)'
        )
            THROW 52024, N'Hội viên đã có lịch hẹn PT khác ở khung giờ này.', 1;

        -- 7. Sinh mã lịch hẹn (nếu caller không truyền) và chèn LICH_HEN_PT + trừ 1 buổi / kích hoạt gói (BR 55)
        IF @MaLHChuan IS NULL
        BEGIN
            DECLARE @SeqLH INT = NEXT VALUE FOR dbo.SEQ_LICH_HEN_PT;
            SET @MaLHChuan = 'LH' + RIGHT('00000000' + CAST(@SeqLH AS VARCHAR(8)), 8);
        END;

        INSERT INTO dbo.LICH_HEN_PT (
            MaLichHen, MaHV, MaPT, MaCN, MaGoiDaMua, NgayGioTap, TrangThai, DanhGia, ThoiDiemHuy
        )
        VALUES (
            @MaLHChuan, @MaHVChuan, @MaPTChuan, @MaCNChuan, @MaGoiChuan, @NgayGioTap, N'$(PtBooked)', NULL, NULL
        );

        UPDATE gdm
        SET SoBuoiConLai = gdm.SoBuoiConLai - 1,
            TrangThai    = N'$(PackageActive)',
            NgayKichHoat = COALESCE(gdm.NgayKichHoat, @Now),
            NgayHetHan   = COALESCE(gdm.NgayHetHan, DATEADD(MONTH, gdv.ThoiHanThang, @Now))
        FROM dbo.GOI_DA_MUA AS gdm
        JOIN dbo.GOI_DICH_VU AS gdv ON gdv.MaGoi = gdm.MaGoi
        WHERE gdm.MaGoiDaMua = @MaGoiChuan
          AND gdm.TrangThai IN (N'$(PackageInactive)', N'$(PackageActive)')
          AND gdm.SoBuoiConLai > 0
          AND (gdm.MaCNApDung IS NULL OR gdm.MaCNApDung = @MaCNChuan)
          AND @NgayGioTap < COALESCE(gdm.NgayHetHan, DATEADD(MONTH, gdv.ThoiHanThang, @Now));

        IF @@ROWCOUNT <> 1
            THROW 52025, N'Không thể trừ buổi hoặc kích hoạt gói PT.', 1;

        SET @MaLichHen = @MaLHChuan;

        COMMIT TRANSACTION;

        SELECT lh.MaLichHen,
               lh.MaHV,
               lh.MaPT,
               lh.MaCN,
               lh.MaGoiDaMua,
               lh.NgayGioTap,
               lh.TrangThai,
               gdm.SoBuoiConLai,
               gdm.NgayKichHoat,
               gdm.NgayHetHan,
               gdm.TrangThai AS TrangThaiGoi
        FROM dbo.LICH_HEN_PT AS lh
        JOIN dbo.GOI_DA_MUA AS gdm ON gdm.MaGoiDaMua = lh.MaGoiDaMua
        WHERE lh.MaLichHen = @MaLHChuan;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO


/* ============================================================================
   FL-02 / KB3.2: Chuyển trạng thái lịch hẹn PT (Hoàn thành / Hủy & hoàn buổi)
   Thứ tự khóa (docs/demo-contract.md & FL-10):
     1) Đọc MaGoiDaMua bằng RCSI (không giữ khóa LICH_HEN_PT)
     2) Khóa GOI_DA_MUA (UPDLOCK, HOLDLOCK) trước
     3) Khóa LICH_HEN_PT (UPDLOCK, HOLDLOCK) và xác thực lại MaGoiDaMua, TrangThai
   Quy tắc áp dụng: BR 50, 56, 57
     - Chỉ lịch N'$(PtBooked)' mới chuyển sang N'$(PtCompleted)' hoặc N'$(PtCanceled)'.
     - Hoàn thành yêu cầu @Now >= DATEADD(MINUTE, 60, NgayGioTap).
     - Hủy hoàn 1 buổi khi:
         (@LyDoHuy = 'HOI_VIEN' AND @Now <= DATEADD(HOUR, -2, NgayGioTap))
         OR @LyDoHuy IN ('PT', 'CHI_NHANH')
       Tại đúng 2h00m00s hoàn 1 buổi; tại 1h59m59s không hoàn buổi.
     - Hủy do hủy hóa đơn thuộc KB8 (không gọi trực tiếp qua @LyDoHuy = 'HOA_DON').
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_LichHenPT_ChuyenTrangThai
    @MaLichHen       CHAR(10),
    @TrangThaiMoi    NVARCHAR(20),
    @LyDoHuy         VARCHAR(12)  = NULL,
    @ThoiDiemThucHien DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @MaLHChuan     CHAR(10)     = NULLIF(LTRIM(RTRIM(@MaLichHen)), '');
    DECLARE @TrangThaiDich NVARCHAR(20) = NULLIF(LTRIM(RTRIM(@TrangThaiMoi)), N'');
    DECLARE @LyDoChuan     VARCHAR(12)  = UPPER(NULLIF(LTRIM(RTRIM(@LyDoHuy)), ''));
    DECLARE @Now           DATETIME2(0) = COALESCE(@ThoiDiemThucHien, CONVERT(DATETIME2(0), SYSDATETIME()));

    IF @MaLHChuan IS NULL
        THROW 52030, N'Mã lịch hẹn không được để trống.', 1;

    IF @TrangThaiDich IS NULL OR @TrangThaiDich NOT IN (N'$(PtCompleted)', N'$(PtCanceled)')
        THROW 52031, N'Trạng thái đích chỉ chấp nhận Đã hoàn thành hoặc Hủy.', 1;

    IF @TrangThaiDich = N'$(PtCanceled)'
       AND (@LyDoChuan IS NULL OR @LyDoChuan NOT IN ('HOI_VIEN', 'PT', 'CHI_NHANH'))
        THROW 52032, N'Lý do hủy không hợp lệ (chỉ chấp nhận HOI_VIEN, PT hoặc CHI_NHANH).', 1;

    DECLARE @MaGoiDaMua       CHAR(10);
    DECLARE @GoiTrangThai     NVARCHAR(20);
    DECLARE @LhMaGoiDaMua     CHAR(10);
    DECLARE @NgayGioTap       DATETIME2(0);
    DECLARE @LhTrangThai      NVARCHAR(20);
    DECLARE @DuDieuKienHoan   BIT = 0;
    DECLARE @DaHoanBuoi       BIT = 0;
    DECLARE @RowsAffected     INT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1. Tra mã gói bằng RCSI (chưa lấy khóa trên LICH_HEN_PT)
        SELECT @MaGoiDaMua = MaGoiDaMua
        FROM dbo.LICH_HEN_PT
        WHERE MaLichHen = @MaLHChuan;

        IF @MaGoiDaMua IS NULL
            THROW 52033, N'Lịch hẹn PT không tồn tại.', 1;

        -- 2. Khóa GOI_DA_MUA trước LICH_HEN_PT (đồng nhất thứ tự khóa với KB8 - FL-10)
        SELECT @GoiTrangThai = TrangThai
        FROM dbo.GOI_DA_MUA WITH (UPDLOCK, HOLDLOCK)
        WHERE MaGoiDaMua = @MaGoiDaMua;

        IF @GoiTrangThai IS NULL
            THROW 52034, N'Không tìm thấy gói PT nguồn của lịch hẹn.', 1;
        IF @GoiTrangThai = N'$(Canceled)'
            THROW 52035, N'Gói PT đã bị hủy (hóa đơn đã hủy), không thể chuyển trạng thái hoặc hoàn buổi.', 1;

        -- 3. Khóa LICH_HEN_PT và kiểm tra lại mã gói cùng trạng thái hiện tại
        SELECT @LhMaGoiDaMua = MaGoiDaMua,
               @NgayGioTap   = NgayGioTap,
               @LhTrangThai  = TrangThai
        FROM dbo.LICH_HEN_PT WITH (UPDLOCK, HOLDLOCK)
        WHERE MaLichHen = @MaLHChuan;

        IF @LhMaGoiDaMua IS NULL OR @LhMaGoiDaMua <> @MaGoiDaMua
            THROW 52036, N'Thông tin gói của lịch hẹn đã thay đổi, vui lòng thử lại.', 1;

        IF @LhTrangThai <> N'$(PtBooked)'
            THROW 52037, N'Chỉ lịch hẹn ở trạng thái Đã đặt mới được hoàn thành hoặc hủy.', 1;

        -- 4. Kiểm tra điều kiện thời gian theo trạng thái đích (BR 50, BR 56)
        IF @TrangThaiDich = N'$(PtCompleted)'
        BEGIN
            IF @Now < DATEADD(MINUTE, 60, @NgayGioTap)
                THROW 52038, N'Chỉ được hoàn thành lịch hẹn sau khi kết thúc ca tập 60 phút.', 1;
            SET @DuDieuKienHoan = 0;
        END
        ELSE
        BEGIN
            IF (@LyDoChuan = 'HOI_VIEN' AND @Now <= DATEADD(HOUR, -2, @NgayGioTap))
               OR @LyDoChuan IN ('PT', 'CHI_NHANH')
                SET @DuDieuKienHoan = 1;
            ELSE
                SET @DuDieuKienHoan = 0;
        END;

        -- 5. Cập nhật trạng thái lịch hẹn (chỉ chuyển từ hằng literal N'$(PtBooked)')
        UPDATE dbo.LICH_HEN_PT
        SET TrangThai   = @TrangThaiDich,
            ThoiDiemHuy = CASE WHEN @TrangThaiDich = N'$(PtCanceled)' THEN @Now ELSE NULL END
        WHERE MaLichHen = @MaLHChuan
          AND MaGoiDaMua = @MaGoiDaMua
          AND TrangThai = N'$(PtBooked)';

        SET @RowsAffected = @@ROWCOUNT;
        IF @RowsAffected <> 1
            THROW 52039, N'Lịch hẹn đã được chuyển trạng thái trước đó, không thể xử lý lặp.', 1;

        -- 6. Hoàn 1 buổi vào GOI_DA_MUA nếu hủy đủ điều kiện (giữ nguyên NgayKichHoat, NgayHetHan - BR 56, 57)
        IF @RowsAffected = 1 AND @DuDieuKienHoan = 1
        BEGIN
            UPDATE gdm
            SET gdm.SoBuoiConLai = gdm.SoBuoiConLai + 1
            FROM dbo.GOI_DA_MUA AS gdm
            JOIN dbo.GOI_DICH_VU AS gdv ON gdv.MaGoi = gdm.MaGoi
            WHERE gdm.MaGoiDaMua = @MaGoiDaMua
              AND gdm.TrangThai <> N'$(Canceled)'
              AND gdm.SoBuoiConLai IS NOT NULL
              AND gdm.SoBuoiConLai < gdv.SoBuoi;

            IF @@ROWCOUNT <> 1
                THROW 52040, N'Không thể hoàn buổi vào gói PT (gói đã hủy hoặc đã đạt số buổi tối đa).', 1;

            SET @DaHoanBuoi = 1;
        END
        -- 6b. Nếu buổi tập đã hoàn thành hoặc hủy mất buổi, và gói PT đã dùng hết buổi
        --     đồng thời không còn lịch hẹn 'Đã đặt' nào khác, chuyển gói sang 'Hết hạn'.
        ELSE IF @RowsAffected = 1 AND @DuDieuKienHoan = 0
        BEGIN
            UPDATE dbo.GOI_DA_MUA
            SET TrangThai = N'$(PackageExpired)'
            WHERE MaGoiDaMua = @MaGoiDaMua
              AND TrangThai = N'$(PackageActive)'
              AND SoBuoiConLai = 0
              AND NOT EXISTS (
                  SELECT 1
                  FROM dbo.LICH_HEN_PT
                  WHERE MaGoiDaMua = @MaGoiDaMua
                    AND TrangThai = N'$(PtBooked)'
              );
        END;

        COMMIT TRANSACTION;

        SELECT lh.MaLichHen,
               lh.MaGoiDaMua,
               lh.TrangThai,
               lh.ThoiDiemHuy,
               @DaHoanBuoi AS DaHoanBuoi,
               gdm.SoBuoiConLai,
               gdm.NgayKichHoat,
               gdm.NgayHetHan,
               gdm.TrangThai AS TrangThaiGoi
        FROM dbo.LICH_HEN_PT AS lh
        JOIN dbo.GOI_DA_MUA AS gdm ON gdm.MaGoiDaMua = lh.MaGoiDaMua
        WHERE lh.MaLichHen = @MaLHChuan;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO


/* ============================================================================
   KB3.3*: Chuyển giao lịch hẹn PT đã đặt cho HLV khác
   Thứ tự khóa (docs/demo-contract.md): NHAN_VIEN(@MaPTMoi) -> LICH_HEN_PT
   Quy tắc áp dụng: BR 44, 52, 54, 55, 65, 68
     - Hỗ trợ xử lý lịch PT tương lai trước khi điều chuyển PT (KB4.2) hoặc nghỉ việc.
     - Chỉ đổi MaPT trên lịch N'$(PtBooked)', giữ nguyên MaCN và không trừ thêm buổi.
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_LichHenPT_ChuyenGiaoPT
    @MaLichHen CHAR(10),
    @MaPTMoi   CHAR(7)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @MaLHChuan    CHAR(10) = NULLIF(LTRIM(RTRIM(@MaLichHen)), '');
    DECLARE @MaPTMoiChuan CHAR(7)  = NULLIF(LTRIM(RTRIM(@MaPTMoi)), '');

    IF @MaLHChuan IS NULL OR @MaPTMoiChuan IS NULL
        THROW 52050, N'Mã lịch hẹn và mã HLV mới không được để trống.', 1;

    DECLARE @PtChucVu     NVARCHAR(20);
    DECLARE @PtTrangThai  NVARCHAR(20);
    DECLARE @MaCN         CHAR(4);
    DECLARE @MaPTCu       CHAR(7);
    DECLARE @NgayGioTap   DATETIME2(0);
    DECLARE @LhTrangThai  NVARCHAR(20);

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1. Khóa dòng NHAN_VIEN của HLV mới trước (tuần tự hóa với KB4.2 và KB3.1)
        SELECT @PtChucVu    = ChucVu,
               @PtTrangThai = TrangThaiLamViec
        FROM dbo.NHAN_VIEN WITH (UPDLOCK, HOLDLOCK)
        WHERE MaNV = @MaPTMoiChuan;

        IF @PtChucVu IS NULL
            THROW 52051, N'HLV mới không tồn tại.', 1;
        IF @PtChucVu <> N'$(RoleTrainer)'
            THROW 52052, N'Nhân viên nhận chuyển giao không có chức vụ HLV.', 1;
        IF @PtTrangThai <> N'$(EmployeeWorking)'
            THROW 52053, N'HLV mới không ở trạng thái đang làm việc.', 1;

        -- 2. Khóa lịch hẹn cần chuyển giao
        SELECT @MaCN        = MaCN,
               @MaPTCu      = MaPT,
               @NgayGioTap  = NgayGioTap,
               @LhTrangThai = TrangThai
        FROM dbo.LICH_HEN_PT WITH (UPDLOCK, HOLDLOCK)
        WHERE MaLichHen = @MaLHChuan;

        IF @MaCN IS NULL
            THROW 52054, N'Lịch hẹn PT không tồn tại.', 1;
        IF @LhTrangThai <> N'$(PtBooked)'
            THROW 52055, N'Chỉ lịch hẹn ở trạng thái Đã đặt mới được chuyển giao HLV.', 1;
        IF @MaPTMoiChuan = @MaPTCu
            THROW 52056, N'HLV mới phải khác HLV hiện tại của lịch hẹn.', 1;

        -- 3. Kiểm tra đợt công tác của HLV mới tại (MaCN, NgayGioTap) (BR 44, BR 52)
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.LICH_SU_CONG_TAC
            WHERE MaNV = @MaPTMoiChuan
              AND MaCN = @MaCN
              AND TuLuc <= @NgayGioTap
              AND (DenLuc IS NULL OR @NgayGioTap < DenLuc)
        )
            THROW 52057, N'HLV mới không thuộc biên chế chi nhánh của lịch hẹn tại thời điểm tập.', 1;

        -- 4. Kiểm tra trùng ca của HLV mới (seek UX_LICH_HEN_PT_CaHLV - BR 54)
        IF EXISTS (
            SELECT 1
            FROM dbo.LICH_HEN_PT WITH (UPDLOCK, HOLDLOCK)
            WHERE MaPT = @MaPTMoiChuan
              AND NgayGioTap = @NgayGioTap
              AND TrangThai = N'$(PtBooked)'
        )
            THROW 52058, N'HLV mới đã có lịch hẹn khác ở khung giờ này.', 1;

        -- 5. Cập nhật MaPT mới (giữ nguyên MaCN và không trừ thêm buổi - BR 55, BR 68)
        UPDATE dbo.LICH_HEN_PT
        SET MaPT = @MaPTMoiChuan
        WHERE MaLichHen = @MaLHChuan
          AND TrangThai = N'$(PtBooked)';

        IF @@ROWCOUNT <> 1
            THROW 52059, N'Không thể chuyển giao lịch hẹn PT.', 1;

        COMMIT TRANSACTION;

        SELECT MaLichHen,
               MaHV,
               @MaPTCu AS MaPTCu,
               MaPT    AS MaPTMoi,
               MaCN,
               MaGoiDaMua,
               NgayGioTap,
               TrangThai
        FROM dbo.LICH_HEN_PT
        WHERE MaLichHen = @MaLHChuan;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO


/* ============================================================================
   KB4.1: Tính hoa hồng theo chi nhánh & tổng thu nhập tháng của PT
   Quy tắc áp dụng: BR 66–69 (giải quyết Vấn đề 5)
     - Chỉ tính các buổi TrangThai = N'$(PtCompleted)' trong [@DauThang, @DauThangSau).
     - Hoa hồng mỗi buổi = 30% * (SoLuong * DonGiaChot - GiamGiaDong) / GOI_DICH_VU.SoBuoi.
     - Nhóm theo LICH_HEN_PT.MaCN (chi nhánh tổ chức buổi tập, không dùng ChiNhanhHienTai).
     - Trả về 2 tập kết quả:
         (1) Chi tiết hoa hồng theo (MaPT, MaCN)
         (2) Tổng thu nhập tháng = LuongCoBan + SUM(HoaHongCN), không cộng lặp LuongCoBan;
             giữ đủ HLV đang làm có 0 buổi dạy, HLV nghỉ giữa tháng hoặc đã đổi chức vụ
             nhưng có buổi hoàn thành trong tháng.
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_PT_TinhHoaHongThang
    @Nam   SMALLINT,
    @Thang TINYINT,
    @MaPT  CHAR(7) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @MaPTChuan CHAR(7) = NULLIF(LTRIM(RTRIM(@MaPT)), '');

    IF @Nam IS NULL OR @Nam < 2000 OR @Nam > 2100
        THROW 52070, N'Năm báo cáo không hợp lệ.', 1;
    IF @Thang IS NULL OR @Thang < 1 OR @Thang > 12
        THROW 52071, N'Tháng báo cáo phải nằm trong khoảng từ 1 đến 12.', 1;

    DECLARE @DauThang    DATETIME2(0) = DATETIME2FROMPARTS(@Nam, @Thang, 1, 0, 0, 0, 0, 0);
    DECLARE @DauThangSau DATETIME2(0) = DATEADD(MONTH, 1, @DauThang);

    CREATE TABLE #HoaHongCN (
        MaPT      CHAR(7) COLLATE DATABASE_DEFAULT NOT NULL,
        MaCN      CHAR(4) COLLATE DATABASE_DEFAULT NOT NULL,
        SoBuoiCN  INT                              NOT NULL,
        HoaHongCN DECIMAL(19, 2)                   NOT NULL,
        PRIMARY KEY CLUSTERED (MaPT, MaCN)
    );

    -- Tổng hợp 1 lần vào bảng tạm cục bộ (dùng CAST BIGINT tránh tràn số INT)
    INSERT INTO #HoaHongCN (MaPT, MaCN, SoBuoiCN, HoaHongCN)
    SELECT lh.MaPT,
           lh.MaCN,
           COUNT(*) AS SoBuoiCN,
           SUM(
               CAST(
                   0.30 * (CAST(ct.SoLuong AS BIGINT) * ct.DonGiaChot - ct.GiamGiaDong) / gdv.SoBuoi
                   AS DECIMAL(19, 2)
               )
           ) AS HoaHongCN
    FROM dbo.LICH_HEN_PT AS lh
    JOIN dbo.GOI_DA_MUA AS gdm      ON gdm.MaGoiDaMua = lh.MaGoiDaMua
    JOIN dbo.GOI_DICH_VU AS gdv     ON gdv.MaGoi = gdm.MaGoi
    JOIN dbo.CHI_TIET_HOA_DON AS ct ON ct.MaHD = gdm.MaHD AND ct.MaDong = gdm.MaDong
    WHERE lh.TrangThai = N'$(PtCompleted)'
      AND lh.NgayGioTap >= @DauThang
      AND lh.NgayGioTap < @DauThangSau
      AND (@MaPTChuan IS NULL OR lh.MaPT = @MaPTChuan)
    GROUP BY lh.MaPT, lh.MaCN;

    -- Tầng 1: Chi tiết hoa hồng theo (HLV, Chi nhánh tổ chức buổi tập)
    SELECT hh.MaPT,
           nv.HoTen,
           hh.MaCN,
           cn.TenCN,
           hh.SoBuoiCN,
           hh.HoaHongCN
    FROM #HoaHongCN AS hh
    JOIN dbo.NHAN_VIEN AS nv ON nv.MaNV = hh.MaPT
    JOIN dbo.CHI_NHANH AS cn ON cn.MaCN = hh.MaCN
    ORDER BY hh.MaPT, hh.MaCN;

    -- Tầng 2: Tổng thu nhập tháng (giữ đủ HLV 0 buổi và NV đã đổi chức vụ / nghỉ có buổi)
    SELECT nv.MaNV,
           nv.HoTen,
           nv.ChucVu,
           nv.TrangThaiLamViec,
           nv.ChiNhanhHienTai,
           nv.LuongCoBan,
           COALESCE(SUM(hh.SoBuoiCN), 0) AS TongBuoiThang,
           COALESCE(SUM(hh.HoaHongCN), CAST(0.00 AS DECIMAL(19, 2))) AS TongHoaHong,
           CAST(nv.LuongCoBan AS DECIMAL(19, 2))
               + COALESCE(SUM(hh.HoaHongCN), CAST(0.00 AS DECIMAL(19, 2))) AS TongThuNhapThang
    FROM dbo.NHAN_VIEN AS nv
    LEFT JOIN #HoaHongCN AS hh ON hh.MaPT = nv.MaNV
    WHERE (@MaPTChuan IS NULL OR nv.MaNV = @MaPTChuan)
      AND (
            (nv.ChucVu = N'$(RoleTrainer)' AND nv.TrangThaiLamViec = N'$(EmployeeWorking)')
            OR hh.MaPT IS NOT NULL
          )
    GROUP BY nv.MaNV, nv.HoTen, nv.ChucVu, nv.TrangThaiLamViec, nv.ChiNhanhHienTai, nv.LuongCoBan
    ORDER BY nv.MaNV;

    DROP TABLE #HoaHongCN;
END;
GO


/* ============================================================================
   KB4.2: Điều chuyển nhân sự giữa các chi nhánh
   Thứ tự khóa (docs/demo-contract.md): NHAN_VIEN -> (LICH_HEN_PT / LICH_SU_CONG_TAC / CHI_NHANH)
   Quy tắc áp dụng: BR 62, 63, 64, 65
     - Quy ước vận hành GĐ2 (@Now*): ứng dụng/API để @ThoiDiemChuyen = NULL để thủ tục
       luôn chốt thời điểm hiện tại SYSDATETIME() (tránh lùi quá khứ hoặc đặt tương lai).
       Tham số @ThoiDiemChuyen chỉ dùng riêng cho fixture/kiểm thử tái lập trên snapshot (FL-14).
     - Nếu là HLV: chặn nếu còn lịch Đã đặt tại chi nhánh cũ có NgayGioTap >= @MocChuyen.
     - Kiểm tra chống chồng khoảng [TuLuc, DenLuc) với các đợt đã đóng (BR 63).
     - Đóng đợt cũ (DenLuc = @MocChuyen), mở đợt mới (TuLuc = @MocChuyen, DenLuc = NULL),
       cập nhật NHAN_VIEN.ChiNhanhHienTai và gỡ CHI_NHANH.MaNVQuanLy nếu là QL CN cũ
       trong cùng một giao dịch.
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_NhanVien_DieuChuyenChiNhanh
    @MaNV           CHAR(7),
    @MaCNMoi        CHAR(4),
    @ThoiDiemChuyen DATETIME2(0) = NULL,
    @MaDotMoi       CHAR(8)      = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @MaNVChuan     CHAR(7)      = NULLIF(LTRIM(RTRIM(@MaNV)), '');
    DECLARE @MaCNMoiChuan  CHAR(4)      = NULLIF(LTRIM(RTRIM(@MaCNMoi)), '');
    DECLARE @MaDotChuan    CHAR(8)      = NULLIF(LTRIM(RTRIM(@MaDotMoi)), '');
    DECLARE @MocChuyen     DATETIME2(0) = COALESCE(@ThoiDiemChuyen, CONVERT(DATETIME2(0), SYSDATETIME()));

    IF @MaNVChuan IS NULL OR @MaCNMoiChuan IS NULL
        THROW 52080, N'Mã nhân viên và mã chi nhánh mới không được để trống.', 1;

    DECLARE @ChucVu           NVARCHAR(20);
    DECLARE @MaCNCu           CHAR(4);
    DECLARE @TrangThaiLamViec NVARCHAR(20);
    DECLARE @CnMoiTrangThai   NVARCHAR(20);
    DECLARE @DotCuMaCN        CHAR(4);
    DECLARE @DotCuTuLuc       DATETIME2(0);

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1. Khóa dòng nhân viên ngay đầu giao dịch (tuần tự hóa theo nhân viên - BR 63)
        SELECT @ChucVu           = ChucVu,
               @MaCNCu           = ChiNhanhHienTai,
               @TrangThaiLamViec = TrangThaiLamViec
        FROM dbo.NHAN_VIEN WITH (UPDLOCK, HOLDLOCK)
        WHERE MaNV = @MaNVChuan;

        IF @ChucVu IS NULL
            THROW 52081, N'Nhân viên không tồn tại.', 1;
        IF @TrangThaiLamViec <> N'$(EmployeeWorking)' OR @MaCNCu IS NULL
            THROW 52082, N'Chỉ nhân viên đang làm việc mới được điều chuyển chi nhánh.', 1;
        IF @MaCNMoiChuan = @MaCNCu
            THROW 52083, N'Chi nhánh mới phải khác chi nhánh hiện tại của nhân viên.', 1;

        -- 2. Kiểm tra chi nhánh đích đang hoạt động (đọc tham chiếu dưới RCSI)
        SELECT @CnMoiTrangThai = TrangThai
        FROM dbo.CHI_NHANH
        WHERE MaCN = @MaCNMoiChuan;

        IF @CnMoiTrangThai IS NULL
            THROW 52084, N'Chi nhánh đích không tồn tại.', 1;
        IF @CnMoiTrangThai <> N'$(Active)'
            THROW 52085, N'Chi nhánh đích không ở trạng thái đang hoạt động.', 1;

        -- 3. Nếu là HLV, chặn nếu còn lịch Đã đặt tại chi nhánh cũ từ @MocChuyen trở đi (BR 65)
        IF @ChucVu = N'$(RoleTrainer)'
        BEGIN
            IF EXISTS (
                SELECT 1
                FROM dbo.LICH_HEN_PT
                WHERE MaPT = @MaNVChuan
                  AND MaCN = @MaCNCu
                  AND TrangThai = N'$(PtBooked)'
                  AND NgayGioTap >= @MocChuyen
            )
                THROW 52086, N'HLV còn lịch hẹn Đã đặt tại chi nhánh cũ từ thời điểm điều chuyển trở đi. Vui lòng chuyển giao hoặc hủy trước.', 1;
        END;

        -- 4. Kiểm tra chống chồng khoảng [TuLuc, DenLuc) với các đợt đã đóng & đợt đang mở (BR 63)
        IF EXISTS (
            SELECT 1
            FROM dbo.LICH_SU_CONG_TAC
            WHERE MaNV = @MaNVChuan
              AND DenLuc IS NOT NULL
              AND DenLuc > @MocChuyen
        )
            THROW 52087, N'Thời điểm điều chuyển bị chồng khoảng với đợt công tác đã đóng.', 1;

        SELECT @DotCuMaCN  = MaCN,
               @DotCuTuLuc = TuLuc
        FROM dbo.LICH_SU_CONG_TAC WITH (UPDLOCK, HOLDLOCK)
        WHERE MaNV = @MaNVChuan
          AND DenLuc IS NULL;

        IF @DotCuMaCN IS NULL
            THROW 52088, N'Không tìm thấy đợt công tác đang mở của nhân viên.', 1;
        IF @DotCuMaCN <> @MaCNCu
            THROW 52089, N'Đợt công tác đang mở không khớp với chi nhánh hiện tại của nhân viên.', 1;
        IF @MocChuyen <= @DotCuTuLuc
            THROW 52090, N'Thời điểm điều chuyển phải lớn hơn thời điểm bắt đầu đợt công tác hiện tại.', 1;

        -- 5. Đóng đợt cũ, mở đợt mới, cập nhật ChiNhanhHienTai và gỡ MaNVQuanLy nếu có (BR 62, 64)
        UPDATE dbo.LICH_SU_CONG_TAC
        SET DenLuc = @MocChuyen
        WHERE MaNV = @MaNVChuan
          AND DenLuc IS NULL
          AND TuLuc < @MocChuyen;

        IF @@ROWCOUNT <> 1
            THROW 52091, N'Không thể đóng đợt công tác hiện tại của nhân viên.', 1;

        IF @MaDotChuan IS NULL
        BEGIN
            DECLARE @SeqCT INT = NEXT VALUE FOR dbo.SEQ_LICH_SU_CONG_TAC;
            SET @MaDotChuan = 'CT' + RIGHT('000000' + CAST(@SeqCT AS VARCHAR(6)), 6);
        END;

        INSERT INTO dbo.LICH_SU_CONG_TAC (MaDot, MaNV, MaCN, TuLuc, DenLuc)
        VALUES (@MaDotChuan, @MaNVChuan, @MaCNMoiChuan, @MocChuyen, NULL);

        UPDATE dbo.NHAN_VIEN
        SET ChiNhanhHienTai = @MaCNMoiChuan
        WHERE MaNV = @MaNVChuan
          AND TrangThaiLamViec = N'$(EmployeeWorking)';

        IF @@ROWCOUNT <> 1
            THROW 52092, N'Không thể cập nhật chi nhánh hiện tại của nhân viên.', 1;

        UPDATE dbo.CHI_NHANH
        SET MaNVQuanLy = NULL
        WHERE MaCN = @MaCNCu
          AND MaNVQuanLy = @MaNVChuan;

        SET @MaDotMoi = @MaDotChuan;

        COMMIT TRANSACTION;

        SELECT @MaNVChuan    AS MaNV,
               @ChucVu       AS ChucVu,
               @MaCNCu       AS MaCNCu,
               @MaCNMoiChuan AS MaCNMoi,
               @MocChuyen    AS ThoiDiemChuyen,
               @MaDotChuan   AS MaDotMoi;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO


/* ============================================================================
   KB4.3*: Đối soát lịch sử công tác & chi nhánh buổi tập PT (Kiểm toán Vấn đề 5)
   Quy tắc áp dụng: BR 44, BR 68
     - Phát hiện mọi buổi PT Đã hoàn thành trong tháng không khớp chi nhánh
       với đợt công tác [TuLuc, DenLuc) của PT tại thời điểm NgayGioTap.
     - Kỳ vọng trả về 0 dòng khi dữ liệu nhất quán.
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_PT_DoiSoatLichSuCongTac
    @Nam   SMALLINT,
    @Thang TINYINT,
    @MaPT  CHAR(7) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @MaPTChuan CHAR(7) = NULLIF(LTRIM(RTRIM(@MaPT)), '');

    IF @Nam IS NULL OR @Nam < 2000 OR @Nam > 2100
        THROW 52075, N'Năm đối soát không hợp lệ.', 1;
    IF @Thang IS NULL OR @Thang < 1 OR @Thang > 12
        THROW 52076, N'Tháng đối soát phải nằm trong khoảng từ 1 đến 12.', 1;

    DECLARE @DauThang    DATETIME2(0) = DATETIME2FROMPARTS(@Nam, @Thang, 1, 0, 0, 0, 0, 0);
    DECLARE @DauThangSau DATETIME2(0) = DATEADD(MONTH, 1, @DauThang);

    SELECT lh.MaLichHen,
           lh.MaPT,
           nv.HoTen,
           lh.NgayGioTap,
           lh.MaCN AS MaCN_LichHen,
           ls.MaCN AS MaCN_CongTac,
           ls.TuLuc,
           ls.DenLuc
    FROM dbo.LICH_HEN_PT AS lh
    JOIN dbo.NHAN_VIEN AS nv ON nv.MaNV = lh.MaPT
    LEFT JOIN dbo.LICH_SU_CONG_TAC AS ls
           ON ls.MaNV = lh.MaPT
          AND lh.NgayGioTap >= ls.TuLuc
          AND (ls.DenLuc IS NULL OR lh.NgayGioTap < ls.DenLuc)
    WHERE lh.TrangThai = N'$(PtCompleted)'
      AND lh.NgayGioTap >= @DauThang
      AND lh.NgayGioTap < @DauThangSau
      AND (@MaPTChuan IS NULL OR lh.MaPT = @MaPTChuan)
      AND (ls.MaCN IS NULL OR ls.MaCN <> lh.MaCN)
    ORDER BY lh.MaPT, lh.NgayGioTap;
END;
GO
