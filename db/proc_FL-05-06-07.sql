:r db/constants.sql
-- ============================================================================
-- File: db/proc_FL-05-06-07.sql
-- Mục tiêu: Cài đặt các Stored Procedures cho 3 phân hệ chức năng FL-05, FL-06, FL-07
--   - FL-05: Báo cáo tỷ lệ lấp đầy và hội viên hiện diện theo giờ (KB5)
--   - FL-06: Báo cáo doanh thu từ bảng tổng hợp, truy vấn nguồn có dấu & đối soát bảo vệ (KB6)
--   - FL-07: Quản trị chi nhánh và dịch vụ cung cấp (CN-TVP5, CN-TVP6, BR 7, BR 36, BR 37)
-- Cách chạy (từ thư mục gốc repo):
--   sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHub -i db/proc_FL-05-06-07.sql
-- Lưu ý:
--   - Cơ sở dữ liệu bật sẵn READ_COMMITTED_SNAPSHOT ON (RCSI).
--   - Thứ tự khóa cập nhật tuân thủ docs/demo-contract.md:
--     NHAN_VIEN -> HOA_DON -> HOI_VIEN -> TON_KHO -> GOI_DA_MUA -> CHECK_IN -> LICH_HEN_PT -> TH_DOANH_THU_NGAY.
-- ============================================================================

SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO


-- ############################################################################
-- PHẦN 1: FL-05 - BÁO CÁO TỶ LỆ LẤP ĐẦY THEO GIỜ (KB5, BR 43)
-- ############################################################################

/*
 * TÓM TẮT SP: dbo.usp_BaoCao_LapDayTheoGio
 * - Làm gì:
 *     Thống kê số hội viên phân biệt (COUNT DISTINCT MaHV) đang hiện diện tại
 *     từng mốc đầu giờ trong khung giờ mở cửa [GioMoCua, GioDongCua) của một
 *     chi nhánh trong ngày báo cáo, kèm sức chứa và tỷ lệ lấp đầy (%).
 * - Làm như thế nào:
 *     1) Kiểm tra tham số đầu vào và tra thông tin chi nhánh (SucChua, GioMoCua, GioDongCua).
 *     2) Sinh tối đa 24 mốc đầu giờ (00:00..23:00) của @NgayBaoCao, lọc giữ các mốc
 *        nằm trong [GioMoCua, GioDongCua).
 *     3) Lọc một lần tập CHECK_IN liên quan của chi nhánh giao với cửa sổ [MocDau, MocCuoi]
 *        (gồm cả các lượt check-in từ ngày trước nhưng chưa check-out hoặc check-out sau MocDau),
 *        sau đó LEFT JOIN với từng mốc đầu giờ bằng điều kiện:
 *        ThoiGianVao <= MocThoiGian AND (ThoiGianRa IS NULL OR ThoiGianRa > MocThoiGian).
 */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE dbo.usp_BaoCao_LapDayTheoGio
    @MaCN       CHAR(4),
    @NgayBaoCao DATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @MaCNChuan   CHAR(4)       = NULLIF(LTRIM(RTRIM(@MaCN)), '');
    DECLARE @TenCN       NVARCHAR(100);
    DECLARE @SucChua     SMALLINT;
    DECLARE @GioMoCua    TIME(0);
    DECLARE @GioDongCua  TIME(0);

    IF @MaCNChuan IS NULL
        THROW 50501, N'Mã chi nhánh không được để trống.', 1;

    IF @NgayBaoCao IS NULL
        THROW 50502, N'Ngày báo cáo không được để trống.', 1;

    -- Đọc thông tin chi nhánh dưới RCSI (không lấy khóa ghi)
    SELECT @TenCN      = cn.TenCN,
           @SucChua    = cn.SucChua,
           @GioMoCua   = cn.GioMoCua,
           @GioDongCua = cn.GioDongCua
    FROM dbo.CHI_NHANH AS cn
    WHERE cn.MaCN = @MaCNChuan;

    IF @@ROWCOUNT = 0
        THROW 50503, N'Không tìm thấy chi nhánh yêu cầu.', 1;

    -- Xác định mốc đầu giờ nhỏ nhất và lớn nhất trong ngày thuộc [GioMoCua, GioDongCua)
    DECLARE @MocDau  DATETIME2(0);
    DECLARE @MocCuoi DATETIME2(0);

    ;WITH GioTrongNgay AS (
        SELECT v.Gio,
               DATEADD(HOUR, v.Gio, CAST(@NgayBaoCao AS DATETIME2(0))) AS MocThoiGian
        FROM (VALUES
            (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),
            (12),(13),(14),(15),(16),(17),(18),(19),(20),(21),(22),(23)
        ) AS v(Gio)
    )
    SELECT @MocDau  = MIN(MocThoiGian),
           @MocCuoi = MAX(MocThoiGian)
    FROM GioTrongNgay
    WHERE CAST(MocThoiGian AS TIME(0)) >= @GioMoCua
      AND CAST(MocThoiGian AS TIME(0)) <  @GioDongCua;

    -- Trường hợp biên: giờ mở/đóng cửa quá hẹp không chứa mốc đầu giờ tròn nào
    IF @MocDau IS NULL
    BEGIN
        SELECT CAST(NULL AS CHAR(4))        AS MaCN,
               CAST(NULL AS NVARCHAR(100))  AS TenCN,
               CAST(NULL AS DATE)           AS NgayBaoCao,
               CAST(NULL AS TINYINT)        AS Gio,
               CAST(NULL AS DATETIME2(0))   AS MocThoiGian,
               CAST(NULL AS INT)            AS SoHoiVienHienDien,
               CAST(NULL AS SMALLINT)       AS SucChuaToiDa,
               CAST(NULL AS DECIMAL(6, 2))  AS TyLeLapDayPhanTram
        WHERE 1 = 0;
        RETURN;
    END;

    ;WITH KhungGio AS (
        -- Chỉ giữ các mốc đầu giờ nằm trọn trong [GioMoCua, GioDongCua)
        SELECT CAST(v.Gio AS TINYINT) AS Gio,
               DATEADD(HOUR, v.Gio, CAST(@NgayBaoCao AS DATETIME2(0))) AS MocThoiGian
        FROM (VALUES
            (0),(1),(2),(3),(4),(5),(6),(7),(8),(9),(10),(11),
            (12),(13),(14),(15),(16),(17),(18),(19),(20),(21),(22),(23)
        ) AS v(Gio)
        WHERE CAST(DATEADD(HOUR, v.Gio, CAST(@NgayBaoCao AS DATETIME2(0))) AS TIME(0)) >= @GioMoCua
          AND CAST(DATEADD(HOUR, v.Gio, CAST(@NgayBaoCao AS DATETIME2(0))) AS TIME(0)) <  @GioDongCua
    ),
    LuotLienQuan AS (
        /*
         * Tối ưu đọc 1 lượt thay vì quét CHECK_IN 16 lần theo từng giờ:
         * - Bất kỳ lượt nào có ThoiGianVao > @MocCuoi đều vào sau mốc cuối ngày -> loại.
         * - Bất kỳ lượt nào có ThoiGianRa <= @MocDau đều đã ra trước khi mở cửa -> loại.
         * - Lượt từ ngày trước còn mở (ThoiGianRa IS NULL) hoặc ra sau @MocDau vẫn được giữ lại.
         * - Khi dùng cấu hình phân vùng + H1, điều kiện (MaCN, ThoiGianVao <= @MocCuoi) tận dụng
         *   index IX_CHECK_IN_MaCN_ThoiGianVao (INCLUDE ThoiGianRa, MaHV).
         */
        SELECT ci.MaHV,
               ci.ThoiGianVao,
               ci.ThoiGianRa
        FROM dbo.CHECK_IN AS ci
        WHERE ci.MaCN = @MaCNChuan
          AND ci.ThoiGianVao <= @MocCuoi
          AND (ci.ThoiGianRa IS NULL OR ci.ThoiGianRa > @MocDau)
    )
    SELECT @MaCNChuan AS MaCN,
           @TenCN     AS TenCN,
           @NgayBaoCao AS NgayBaoCao,
           kg.Gio,
           kg.MocThoiGian,
           -- COUNT(DISTINCT ...) đảm bảo theo đúng acceptance criteria (dù BR 48 chỉ cho 1 lượt mở)
           COUNT(DISTINCT l.MaHV) AS SoHoiVienHienDien,
           @SucChua               AS SucChuaToiDa,
           -- Nhân 100.0 để trả tỷ lệ phần trăm 0-100; DECIMAL(6,2) tránh tràn nếu vượt 100% sức chứa
           CAST(COUNT(DISTINCT l.MaHV) * 100.0 / NULLIF(@SucChua, 0) AS DECIMAL(6, 2)) AS TyLeLapDayPhanTram
    FROM KhungGio AS kg
    LEFT JOIN LuotLienQuan AS l
        -- Biên nửa đóng: vào đúng đầu giờ (<=) được tính; ra đúng đầu giờ (>) bị loại
        ON l.ThoiGianVao <= kg.MocThoiGian
       AND (l.ThoiGianRa IS NULL OR l.ThoiGianRa > kg.MocThoiGian)
    GROUP BY kg.Gio, kg.MocThoiGian
    ORDER BY kg.Gio ASC;
END;
GO


-- ############################################################################
-- PHẦN 2: FL-06 - BÁO CÁO DOANH THU, TRUY VẤN NGUỒN CÓ DẤU & ĐỐI SOÁT BẢO VỆ (KB6, BR 25, BR 34, BR 45)
-- ############################################################################

/*
 * TÓM TẮT HÀM BỔ TRỢ (Inline TVF): dbo.fn_FL06_NguonDoanhThuNgay
 * - Làm gì:
 *     Tính doanh thu sản phẩm (SP), doanh thu gói (GOI) và số hóa đơn ròng theo
 *     từng cặp (Ngay, MaCN) trực tiếp từ dữ liệu gốc HOA_DON + CHI_TIET_HOA_DON.
 * - Làm như thế nào:
 *     Tách thành 2 nhánh UNION ALL:
 *       + Nhánh thanh toán (+1): ghi nhận vào CONVERT(date, NgayThanhToan) mọi hóa đơn
 *         đã từng thanh toán (kể cả hóa đơn sau đó bị hủy ở ngày khác).
 *       + Nhánh hủy sau thanh toán (-1): ghi dấu trừ vào CONVERT(date, NgayHuy) khi
 *         NgayThanhToan IS NOT NULL AND NgayHuy IS NOT NULL.
 *     Hóa đơn hủy khi chưa thanh toán (NgayThanhToan IS NULL) không lọt vào nhánh nào.
 *     Dùng Inline TVF để dùng chung một công thức duy nhất giữa báo cáo đối chứng và
 *     thủ tục đối soát (DRY), đồng thời cho phép SQL Server inline trực tiếp vào plan.
 */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER FUNCTION dbo.fn_FL06_NguonDoanhThuNgay
(
    @MaCN   CHAR(4),
    @TuNgay DATE,
    @DenNgay DATE
)
RETURNS TABLE
AS
RETURN
(
    WITH SuKien AS (
        -- Nhánh +1: ngày thanh toán. So sánh cận trên dạng nửa mở [< ngày kế tiếp] để giữ sargability cho index.
        SELECT h.MaHD,
               h.MaCN,
               CONVERT(DATE, h.NgayThanhToan) AS Ngay,
               1 AS Dau
        FROM dbo.HOA_DON AS h
        WHERE (@MaCN IS NULL OR h.MaCN = @MaCN)
          AND h.NgayThanhToan >= CAST(@TuNgay AS DATETIME2(0))
          AND h.NgayThanhToan <  DATEADD(DAY, 1, CAST(@DenNgay AS DATETIME2(0)))

        UNION ALL

        -- Nhánh -1: ngày hủy (chỉ tính hóa đơn đã từng thanh toán trước khi hủy; giữ nguyên doanh thu ngày thanh toán gốc).
        SELECT h.MaHD,
               h.MaCN,
               CONVERT(DATE, h.NgayHuy) AS Ngay,
               -1 AS Dau
        FROM dbo.HOA_DON AS h
        WHERE (@MaCN IS NULL OR h.MaCN = @MaCN)
          AND h.NgayThanhToan IS NOT NULL
          AND h.NgayHuy >= CAST(@TuNgay AS DATETIME2(0))
          AND h.NgayHuy <  DATEADD(DAY, 1, CAST(@DenNgay AS DATETIME2(0)))
    ),
    TheoHoaDon AS (
        -- Gom theo từng sự kiện hóa đơn trước khi cộng ngày để mỗi hóa đơn đóng góp đúng +/-1 vào SoHoaDon.
        SELECT s.MaHD,
               s.MaCN,
               s.Ngay,
               s.Dau,
               SUM(CASE WHEN d.LoaiDong = '$(LineProduct)'
                        -- Ép SoLuong sang BIGINT trước khi nhân DonGiaChot (INT) để tránh tràn số học 32-bit
                        THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong
                        ELSE 0
                   END) AS DTSP,
               SUM(CASE WHEN d.LoaiDong = '$(LinePackage)'
                        THEN CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong
                        ELSE 0
                   END) AS DTGoi
        FROM SuKien AS s
        INNER JOIN dbo.CHI_TIET_HOA_DON AS d
            ON d.MaHD = s.MaHD
        GROUP BY s.MaHD, s.MaCN, s.Ngay, s.Dau
    )
    SELECT t.Ngay,
           t.MaCN,
           CAST(SUM(t.Dau * t.DTSP) AS DECIMAL(12, 2))  AS DoanhThuSP,
           CAST(SUM(t.Dau * t.DTGoi) AS DECIMAL(12, 2)) AS DoanhThuGoi,
           SUM(t.Dau)                                   AS SoHoaDon
    FROM TheoHoaDon AS t
    GROUP BY t.Ngay, t.MaCN
);
GO


/*
 * TÓM TẮT SP: dbo.usp_BaoCao_DoanhThuNgay
 * - Làm gì:
 *     Trả báo cáo doanh thu ròng (sản phẩm, gói, tổng doanh thu và số hóa đơn ròng)
 *     theo từng chi nhánh theo ngày (@MaCN có giá trị) hoặc tổng hợp toàn hệ thống
 *     (@MaCN IS NULL) trong khoảng [@TuNgay, @DenNgay].
 * - Làm như thế nào:
 *     Hỗ trợ 2 chế độ qua @CheDoNguon:
 *       + 'SUMMARY' (mặc định): đọc nhanh trực tiếp từ bảng tổng hợp TH_DOANH_THU_NGAY.
 *       + 'SOURCE' : chạy truy vấn đối chứng trực tiếp từ HOA_DON qua fn_FL06_NguonDoanhThuNgay.
 *     Cho phép doanh thu và số hóa đơn ròng mang giá trị âm vào ngày chỉ có bút toán hủy.
 */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE dbo.usp_BaoCao_DoanhThuNgay
    @MaCN       CHAR(4)     = NULL,
    @TuNgay     DATE,
    @DenNgay    DATE,
    @CheDoNguon VARCHAR(10) = 'SUMMARY'
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @MaCNChuan CHAR(4)     = NULLIF(LTRIM(RTRIM(@MaCN)), '');
    DECLARE @CheDo     VARCHAR(10) = UPPER(LTRIM(RTRIM(COALESCE(@CheDoNguon, 'SUMMARY'))));

    IF @TuNgay IS NULL OR @DenNgay IS NULL
        THROW 50601, N'Khoảng ngày báo cáo (@TuNgay, @DenNgay) không được để trống.', 1;

    IF @TuNgay > @DenNgay
        THROW 50602, N'Ngày bắt đầu không được lớn hơn ngày kết thúc.', 1;

    IF @CheDo NOT IN ('SUMMARY', 'SOURCE')
        THROW 50603, N'Chế độ nguồn dữ liệu chỉ nhận ''SUMMARY'' hoặc ''SOURCE''.', 1;

    IF @MaCNChuan IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.CHI_NHANH WHERE MaCN = @MaCNChuan)
        THROW 50604, N'Không tìm thấy chi nhánh yêu cầu.', 1;

    IF @CheDo = 'SUMMARY'
    BEGIN
        IF @MaCNChuan IS NOT NULL
        BEGIN
            -- Nhánh 1A: Báo cáo chi tiết theo ngày cho 1 chi nhánh từ bảng tổng hợp
            SELECT th.Ngay,
                   cn.MaCN,
                   cn.TenCN,
                   th.SoHoaDon,
                   th.DoanhThuGoi,
                   th.DoanhThuSP,
                   (th.DoanhThuGoi + th.DoanhThuSP) AS TongDoanhThu
            FROM dbo.TH_DOANH_THU_NGAY AS th
            INNER JOIN dbo.CHI_NHANH AS cn
                ON cn.MaCN = th.MaCN
            WHERE th.MaCN = @MaCNChuan
              AND th.Ngay BETWEEN @TuNgay AND @DenNgay
            ORDER BY th.Ngay ASC;
        END
        ELSE
        BEGIN
            -- Nhánh 1B: Báo cáo tổng hợp toàn hệ thống theo từng chi nhánh
            SELECT cn.MaCN,
                   cn.TenCN,
                   SUM(th.SoHoaDon)                  AS TongSoHoaDon,
                   SUM(th.DoanhThuGoi)               AS TongDoanhThuGoi,
                   SUM(th.DoanhThuSP)                AS TongDoanhThuSP,
                   SUM(th.DoanhThuGoi + th.DoanhThuSP) AS TongDoanhThu
            FROM dbo.TH_DOANH_THU_NGAY AS th
            INNER JOIN dbo.CHI_NHANH AS cn
                ON cn.MaCN = th.MaCN
            WHERE th.Ngay BETWEEN @TuNgay AND @DenNgay
            GROUP BY cn.MaCN, cn.TenCN
            ORDER BY TongDoanhThu DESC;
        END;
        RETURN;
    END;

    -- Chế độ 'SOURCE': đối chứng trực tiếp từ hóa đơn gốc (OPTION RECOMPILE giúp sargable khi @MaCNChuan cố định)
    IF @MaCNChuan IS NOT NULL
    BEGIN
        SELECT s.Ngay,
               cn.MaCN,
               cn.TenCN,
               s.SoHoaDon,
               s.DoanhThuGoi,
               s.DoanhThuSP,
               (s.DoanhThuGoi + s.DoanhThuSP) AS TongDoanhThu
        FROM dbo.fn_FL06_NguonDoanhThuNgay(@MaCNChuan, @TuNgay, @DenNgay) AS s
        INNER JOIN dbo.CHI_NHANH AS cn
            ON cn.MaCN = s.MaCN
        ORDER BY s.Ngay ASC
        OPTION (RECOMPILE);
    END
    ELSE
    BEGIN
        SELECT cn.MaCN,
               cn.TenCN,
               SUM(s.SoHoaDon)                 AS TongSoHoaDon,
               SUM(s.DoanhThuGoi)              AS TongDoanhThuGoi,
               SUM(s.DoanhThuSP)               AS TongDoanhThuSP,
               SUM(s.DoanhThuGoi + s.DoanhThuSP) AS TongDoanhThu
        FROM dbo.fn_FL06_NguonDoanhThuNgay(NULL, @TuNgay, @DenNgay) AS s
        INNER JOIN dbo.CHI_NHANH AS cn
            ON cn.MaCN = s.MaCN
        GROUP BY cn.MaCN, cn.TenCN
        ORDER BY TongDoanhThu DESC
        OPTION (RECOMPILE);
    END;
END;
GO


/*
 * TÓM TẮT SP: dbo.usp_DoiSoat_DoanhThuNgay (Protected Repair)
 * - Làm gì:
 *     Tính lại và đồng bộ (idempotent repair) số liệu bảng TH_DOANH_THU_NGAY cho
 *     đúng một cặp (MaCN, NgayDoiSoat) từ nguồn hóa đơn gốc HOA_DON + CHI_TIET_HOA_DON.
 * - Làm như thế nào (cơ chế Protected):
 *     1) Bảo vệ quyền thực thi: Chỉ cho phép tác vụ hệ thống/Ban giám đốc (@MaNVThucHien IS NULL)
 *        hoặc Quản lý chi nhánh đang làm việc tại chính @MaCN (@MaNVThucHien IS NOT NULL).
 *     2) Bảo vệ đồng thời (không deadlock với KB7/KB8):
 *        - Khóa trước dòng hoặc khoảng khóa (NgayDoiSoat, MaCN) trên TH_DOANH_THU_NGAY
 *          bằng WITH (UPDLOCK, HOLDLOCK) trước khi đọc nguồn.
 *        - HOLDLOCK giữ range lock bảo vệ cả trường hợp dòng (Ngay, MaCN) chưa tồn tại.
 *        - Không xin khóa ghi lên HOA_DON để không đảo ngược thứ tự khóa của KB7/KB8
 *          (KB7/KB8 khóa HOA_DON -> ... -> TH_DOANH_THU_NGAY).
 *        - Đọc nguồn trong một câu lệnh RCSI duy nhất sau khi đã giữ khóa tổng hợp:
 *          snapshot RCSI bảo đảm thấy đủ mọi giao dịch KB7/KB8 đã commit trước khi giữ khóa,
 *          còn các giao dịch KB7/KB8 mới muốn ghi ngày đó sẽ phải chờ khóa (Ngay, MaCN).
 *     3) Upsert idempotent: nếu dòng đã tồn tại -> UPDATE (về 0 nếu không còn phát sinh);
 *        nếu chưa tồn tại và có phát sinh -> INSERT; chạy lại nhiều lần vẫn cho kết quả giống nhau.
 */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE dbo.usp_DoiSoat_DoanhThuNgay
    @MaCN         CHAR(4),
    @NgayDoiSoat  DATE,
    @MaNVThucHien CHAR(7) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @MaCNChuan CHAR(4) = NULLIF(LTRIM(RTRIM(@MaCN)), '');
    DECLARE @MaNVChuan CHAR(7) = NULLIF(LTRIM(RTRIM(@MaNVThucHien)), '');

    IF @MaCNChuan IS NULL
        THROW 50605, N'Mã chi nhánh đối soát không được để trống.', 1;

    IF @NgayDoiSoat IS NULL
        THROW 50606, N'Ngày đối soát không được để trống.', 1;

    IF NOT EXISTS (SELECT 1 FROM dbo.CHI_NHANH WHERE MaCN = @MaCNChuan)
        THROW 50607, N'Không tìm thấy chi nhánh cần đối soát.', 1;

    -- Bảo vệ phân quyền ứng dụng/nhân sự khi có truyền mã nhân viên thao tác
    -- (Ban giám đốc / SQL Agent Job truyền @MaNVThucHien = NULL; Quản lý chỉ sửa chi nhánh mình)
    IF @MaNVChuan IS NOT NULL
    BEGIN
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.NHAN_VIEN AS nv
            WHERE nv.MaNV = @MaNVChuan
              AND nv.TrangThaiLamViec = N'$(EmployeeWorking)'
              AND nv.ChucVu = N'$(RoleManager)'
              AND nv.ChiNhanhHienTai = @MaCNChuan
        )
            THROW 50608, N'Nhân viên không có quyền đối soát cho chi nhánh này.', 1;
    END;

    DECLARE @DaTonTai      BIT            = 0;
    DECLARE @DoanhThuSPCu  DECIMAL(12, 2) = 0;
    DECLARE @DoanhThuGoiCu DECIMAL(12, 2) = 0;
    DECLARE @SoHoaDonCu    INT            = 0;

    DECLARE @CoPhatSinh     BIT            = 0;
    DECLARE @DoanhThuSPMoi  DECIMAL(12, 2) = 0;
    DECLARE @DoanhThuGoiMoi DECIMAL(12, 2) = 0;
    DECLARE @SoHoaDonMoi    INT            = 0;
    DECLARE @TrangThaiXuLy  VARCHAR(15);

    BEGIN TRANSACTION;

    -- Bước 1: Khóa trước khóa chính (Ngay, MaCN) trên bảng tổng hợp bằng UPDLOCK + HOLDLOCK.
    -- HOLDLOCK đặt range lock ngay cả khi dòng chưa tồn tại, chặn KB7/KB8 chèn song song.
    SELECT @DaTonTai      = 1,
           @DoanhThuSPCu  = th.DoanhThuSP,
           @DoanhThuGoiCu = th.DoanhThuGoi,
           @SoHoaDonCu    = th.SoHoaDon
    FROM dbo.TH_DOANH_THU_NGAY AS th WITH (UPDLOCK, HOLDLOCK)
    WHERE th.Ngay = @NgayDoiSoat
      AND th.MaCN = @MaCNChuan;

    -- Bước 2: Đọc dữ liệu chuẩn từ nguồn bằng đúng 1 câu lệnh SELECT dưới RCSI sau khi đã giữ khóa.
    SELECT @CoPhatSinh     = 1,
           @DoanhThuSPMoi  = s.DoanhThuSP,
           @DoanhThuGoiMoi = s.DoanhThuGoi,
           @SoHoaDonMoi    = s.SoHoaDon
    FROM dbo.fn_FL06_NguonDoanhThuNgay(@MaCNChuan, @NgayDoiSoat, @NgayDoiSoat) AS s
    OPTION (RECOMPILE);

    -- Bước 3: Đồng bộ bảng tổng hợp (idempotent)
    IF @DaTonTai = 1
    BEGIN
        IF @DoanhThuSPCu  <> @DoanhThuSPMoi
        OR @DoanhThuGoiCu <> @DoanhThuGoiMoi
        OR @SoHoaDonCu    <> @SoHoaDonMoi
        BEGIN
            -- Nếu ngày không còn giao dịch (@CoPhatSinh = 0), các biến Mới đều bằng 0 -> đưa dòng về (0, 0, 0) đúng mẫu KB6
            UPDATE dbo.TH_DOANH_THU_NGAY
            SET DoanhThuSP  = @DoanhThuSPMoi,
                DoanhThuGoi = @DoanhThuGoiMoi,
                SoHoaDon    = @SoHoaDonMoi
            WHERE Ngay = @NgayDoiSoat
              AND MaCN = @MaCNChuan;

            SET @TrangThaiXuLy = 'UPDATED';
        END
        ELSE
        BEGIN
            SET @TrangThaiXuLy = 'NO_CHANGE';
        END;
    END
    ELSE
    BEGIN
        IF @CoPhatSinh = 1
        BEGIN
            INSERT INTO dbo.TH_DOANH_THU_NGAY (Ngay, MaCN, DoanhThuSP, DoanhThuGoi, SoHoaDon)
            VALUES (@NgayDoiSoat, @MaCNChuan, @DoanhThuSPMoi, @DoanhThuGoiMoi, @SoHoaDonMoi);

            SET @TrangThaiXuLy = 'INSERTED';
        END
        ELSE
        BEGIN
            -- Không có phát sinh và bảng tổng hợp cũng chưa có dòng -> giữ bảng gọn, không chèn dòng thừa
            SET @TrangThaiXuLy = 'NO_DATA';
        END;
    END;

    COMMIT TRANSACTION;

    -- Trả kết quả đối soát trước/sau để lớp API hoặc SQL Agent Job ghi nhật ký kiểm toán nếu cần
    SELECT @MaCNChuan      AS MaCN,
           @NgayDoiSoat    AS NgayDoiSoat,
           @TrangThaiXuLy  AS TrangThaiXuLy,
           @SoHoaDonCu     AS SoHoaDonCu,
           @SoHoaDonMoi    AS SoHoaDonMoi,
           @DoanhThuSPCu   AS DoanhThuSPCu,
           @DoanhThuSPMoi  AS DoanhThuSPMoi,
           @DoanhThuGoiCu  AS DoanhThuGoiCu,
           @DoanhThuGoiMoi AS DoanhThuGoiMoi;
END;
GO


-- ############################################################################
-- PHẦN 3: FL-07 - QUẢN TRỊ CHI NHÁNH VÀ DỊCH VỤ CUNG CẤP (CN-TVP5, CN-TVP6, BR 7, BR 36, BR 37)
-- ############################################################################

/*
 * TÓM TẮT SP: dbo.usp_ChiNhanh_TaoMoi
 * - Làm gì:
 *     Tạo hồ sơ chi nhánh mới khi khai trương (trạng thái mặc định 'Đang hoạt động'),
 *     gán danh sách dịch vụ cung cấp ban đầu và khởi tạo tồn kho bằng 0 cho mọi sản
 *     phẩm đang kinh doanh trong cùng một giao dịch nguyên tử.
 * - Làm như thế nào:
 *     1) Kiểm tra dữ liệu bắt buộc: MaCN, TenCN, DiaChi, SDT hợp lệ (bắt buộc theo
 *        acceptance criteria và schema NOT NULL, kiểm tra định dạng SĐT VN),
 *        GioMoCua < GioDongCua, SucChua > 0.
 *     2) Tách và khử trùng danh sách @DanhSachMaDV (nếu truyền dạng CSV như 'GYM,YOGA,PT'),
 *        xác thực mọi MaDV đều tồn tại trong DICH_VU.
 *     3) Trong 1 transaction (UPDLOCK, HOLDLOCK kiểm tra MaCN chưa tồn tại):
 *        INSERT CHI_NHANH -> INSERT CHI_NHANH_DICH_VU -> INSERT TON_KHO = 0 cho các
 *        SAN_PHAM đang ở trạng thái 'Đang bán' (BR 7).
 */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE dbo.usp_ChiNhanh_TaoMoi
    @MaCN         CHAR(4),
    @TenCN        NVARCHAR(100),
    @DiaChi       NVARCHAR(200),
    @SDT          VARCHAR(15),
    @GioMoCua     TIME(0),
    @GioDongCua   TIME(0),
    @SucChua      SMALLINT,
    @DanhSachMaDV VARCHAR(200) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @MaCNChuan   CHAR(4)       = NULLIF(LTRIM(RTRIM(@MaCN)), '');
    DECLARE @TenCNChuan  NVARCHAR(100) = NULLIF(LTRIM(RTRIM(@TenCN)), '');
    DECLARE @DiaChiChuan NVARCHAR(200) = NULLIF(LTRIM(RTRIM(@DiaChi)), '');
    DECLARE @SDTChuan    VARCHAR(15)   = NULLIF(LTRIM(RTRIM(@SDT)), '');
    DECLARE @DSDichVu    VARCHAR(200)  = NULLIF(LTRIM(RTRIM(@DanhSachMaDV)), '');

    IF @MaCNChuan IS NULL OR @TenCNChuan IS NULL OR @DiaChiChuan IS NULL
        THROW 50701, N'Mã, tên và địa chỉ chi nhánh không được để trống.', 1;

    -- Schema CHI_NHANH.SDT đã NOT NULL nhưng chưa có CHECK định dạng như NHAN_VIEN.SDT -> kiểm tra chặt ở SP
    IF @SDTChuan IS NULL
        THROW 50702, N'Số điện thoại chi nhánh là bắt buộc.', 1;

    -- Chấp nhận dạng chuẩn VN: 0xxxxxxxxx (10-11 số) hoặc +84xxxxxxxxx (11-12 ký tự)
    IF NOT (
        (LEN(@SDTChuan) BETWEEN 10 AND 11 AND LEFT(@SDTChuan, 1) = '0'
         AND @SDTChuan COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9]%')
        OR
        (LEN(@SDTChuan) BETWEEN 12 AND 13 AND LEFT(@SDTChuan, 3) = '+84'
         AND SUBSTRING(@SDTChuan, 4, 15) COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9]%')
    )
        THROW 50703, N'Số điện thoại chi nhánh không đúng định dạng hợp lệ.', 1;

    IF @GioMoCua IS NULL OR @GioDongCua IS NULL OR @GioMoCua >= @GioDongCua
        THROW 50704, N'Giờ mở cửa phải nhỏ hơn giờ đóng cửa.', 1;

    IF @SucChua IS NULL OR @SucChua <= 0
        THROW 50705, N'Sức chứa tối đa của chi nhánh phải lớn hơn 0.', 1;

    -- Bảng tạm gom danh sách MaDV truyền vào để kiểm tra trùng và kiểm tra khóa ngoại trước khi ghi
    DECLARE @DichVuBanDau TABLE (
        MaDV VARCHAR(10) NOT NULL PRIMARY KEY
    );

    IF @DSDichVu IS NOT NULL
    BEGIN
        INSERT INTO @DichVuBanDau (MaDV)
        SELECT DISTINCT UPPER(LTRIM(RTRIM(s.value)))
        FROM STRING_SPLIT(@DSDichVu, ',') AS s
        WHERE NULLIF(LTRIM(RTRIM(s.value)), '') IS NOT NULL;

        IF EXISTS (
            SELECT 1
            FROM @DichVuBanDau AS dv
            WHERE NOT EXISTS (SELECT 1 FROM dbo.DICH_VU AS cat WHERE cat.MaDV = dv.MaDV)
        )
            THROW 50706, N'Danh sách dịch vụ ban đầu chứa mã dịch vụ không tồn tại.', 1;
    END;

    BEGIN TRANSACTION;

    -- Khóa phạm vi theo MaCN trước khi chèn để tránh trùng lặp khi 2 yêu cầu tạo cùng mã chạy song song
    IF EXISTS (SELECT 1 FROM dbo.CHI_NHANH WITH (UPDLOCK, HOLDLOCK) WHERE MaCN = @MaCNChuan)
        THROW 50707, N'Mã chi nhánh đã tồn tại trong hệ thống.', 1;

    INSERT INTO dbo.CHI_NHANH (MaCN, TenCN, DiaChi, SDT, GioMoCua, GioDongCua, TrangThai, SucChua, MaNVQuanLy)
    VALUES (@MaCNChuan, @TenCNChuan, @DiaChiChuan, @SDTChuan, @GioMoCua, @GioDongCua, N'$(Active)', @SucChua, NULL);

    IF EXISTS (SELECT 1 FROM @DichVuBanDau)
    BEGIN
        INSERT INTO dbo.CHI_NHANH_DICH_VU (MaCN, MaDV)
        SELECT @MaCNChuan, dv.MaDV
        FROM @DichVuBanDau AS dv;
    END;

    -- Thực thi BR 7: Khởi tạo TON_KHO = 0 cho tất cả sản phẩm đang bán tại chi nhánh mới
    INSERT INTO dbo.TON_KHO (MaCN, MaSP, SoLuongTon)
    SELECT @MaCNChuan, sp.MaSP, 0
    FROM dbo.SAN_PHAM AS sp
    WHERE sp.TrangThai = N'$(OnSale)'
      AND NOT EXISTS (
          SELECT 1
          FROM dbo.TON_KHO AS tk
          WHERE tk.MaCN = @MaCNChuan AND tk.MaSP = sp.MaSP
      );

    COMMIT TRANSACTION;
END;
GO


/*
 * TÓM TẮT SP: dbo.usp_ChiNhanh_CapNhatThongTinVaDichVu
 * - Làm gì:
 *     Cập nhật thông tin vận hành chi nhánh (địa chỉ, SĐT, giờ mở/đóng cửa, sức chứa)
 *     và/hoặc bổ sung ('ADD') hay ngừng cung cấp ('REMOVE') dịch vụ của chi nhánh.
 *     Không thay đổi TrangThai chi nhánh ở thủ tục này (tách riêng theo BR 36).
 * - Làm như thế nào:
 *     1) Khóa dòng CHI_NHANH bằng UPDLOCK, HOLDLOCK và xác thực tham số cập nhật.
 *     2) Nếu @HanhDongDV = 'ADD': kiểm tra danh mục DICH_VU và chèn vào CHI_NHANH_DICH_VU
 *        nếu chưa có (idempotent).
 *     3) Nếu @HanhDongDV = 'REMOVE':
 *        - Khóa dòng (MaCN, MaDV) trong CHI_NHANH_DICH_VU.
 *        - Khóa & kiểm tra CONG_QUET: nếu còn cổng quét tham chiếu thì THROW 50005
 *          (giữ nguyên cổng và lịch sử CHECK_IN).
 *        - Khóa & kiểm tra các gói GOI_DA_MUA áp dụng riêng cho chi nhánh thuộc dịch vụ đó
 *          còn 'Đang hiệu lực', và nếu là dịch vụ 'PT' thì kiểm tra thêm LICH_HEN_PT
 *          'Đã đặt' từ hiện tại trở đi (do PT không có cổng quét trong CONG_QUET).
 *        - DELETE cứng dòng trong CHI_NHANH_DICH_VU (lược đồ không có cột DangCungCap).
 */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE dbo.usp_ChiNhanh_CapNhatThongTinVaDichVu
    @MaCN       CHAR(4),
    @DiaChi     NVARCHAR(200) = NULL,
    @SDT        VARCHAR(15)   = NULL,
    @GioMoCua   TIME(0)       = NULL,
    @GioDongCua TIME(0)       = NULL,
    @SucChua    SMALLINT      = NULL,
    @HanhDongDV VARCHAR(10)   = NULL,   -- 'ADD' | 'REMOVE' | NULL
    @MaDV       VARCHAR(10)   = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @MaCNChuan   CHAR(4)       = NULLIF(LTRIM(RTRIM(@MaCN)), '');
    DECLARE @DiaChiChuan NVARCHAR(200) = CASE WHEN @DiaChi IS NULL THEN NULL ELSE LTRIM(RTRIM(@DiaChi)) END;
    DECLARE @SDTChuan    VARCHAR(15)   = CASE WHEN @SDT IS NULL THEN NULL ELSE LTRIM(RTRIM(@SDT)) END;
    DECLARE @HanhDong    VARCHAR(10)   = UPPER(NULLIF(LTRIM(RTRIM(@HanhDongDV)), ''));
    DECLARE @MaDVChuan   VARCHAR(10)   = UPPER(NULLIF(LTRIM(RTRIM(@MaDV)), ''));

    IF @MaCNChuan IS NULL
        THROW 50708, N'Mã chi nhánh không được để trống.', 1;

    IF @DiaChi IS NOT NULL AND LEN(@DiaChiChuan) = 0
        THROW 50709, N'Địa chỉ chi nhánh không được để trống khi cập nhật.', 1;

    IF @SDT IS NOT NULL
    BEGIN
        IF LEN(@SDTChuan) = 0
            THROW 50702, N'Số điện thoại chi nhánh không được để trống khi cập nhật.', 1;

        IF NOT (
            (LEN(@SDTChuan) BETWEEN 10 AND 11 AND LEFT(@SDTChuan, 1) = '0'
             AND @SDTChuan COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9]%')
            OR
            (LEN(@SDTChuan) BETWEEN 12 AND 13 AND LEFT(@SDTChuan, 3) = '+84'
             AND SUBSTRING(@SDTChuan, 4, 15) COLLATE Latin1_General_100_BIN2 NOT LIKE '%[^0-9]%')
        )
            THROW 50703, N'Số điện thoại chi nhánh không đúng định dạng hợp lệ.', 1;
    END;

    IF @SucChua IS NOT NULL AND @SucChua <= 0
        THROW 50705, N'Sức chứa tối đa của chi nhánh phải lớn hơn 0.', 1;

    IF @HanhDong IS NOT NULL AND @HanhDong NOT IN ('ADD', 'REMOVE')
        THROW 50710, N'Hành động dịch vụ chỉ nhận ''ADD'' hoặc ''REMOVE''.', 1;

    IF (@HanhDong IS NOT NULL AND @MaDVChuan IS NULL)
    OR (@HanhDong IS NULL AND @MaDVChuan IS NOT NULL)
        THROW 50711, N'Phải truyền đồng thời @HanhDongDV và @MaDV khi thêm hoặc gỡ dịch vụ.', 1;

    IF @MaDVChuan IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.DICH_VU WHERE MaDV = @MaDVChuan)
        THROW 50712, N'Mã dịch vụ không tồn tại trong danh mục.', 1;

    DECLARE @GioMoHienTai   TIME(0);
    DECLARE @GioDongHienTai TIME(0);
    DECLARE @GioMoMoi       TIME(0);
    DECLARE @GioDongMoi     TIME(0);

    BEGIN TRANSACTION;

    -- Khóa bản ghi chi nhánh trước khi đọc giờ mở/đóng hiện tại để kiểm tra biến động giờ đồng thời
    SELECT @GioMoHienTai   = cn.GioMoCua,
           @GioDongHienTai = cn.GioDongCua
    FROM dbo.CHI_NHANH AS cn WITH (UPDLOCK, HOLDLOCK)
    WHERE cn.MaCN = @MaCNChuan;

    IF @@ROWCOUNT = 0
        THROW 50713, N'Không tìm thấy chi nhánh cần cập nhật.', 1;

    SET @GioMoMoi   = COALESCE(@GioMoCua, @GioMoHienTai);
    SET @GioDongMoi = COALESCE(@GioDongCua, @GioDongHienTai);

    IF @GioMoMoi >= @GioDongMoi
        THROW 50704, N'Giờ mở cửa phải nhỏ hơn giờ đóng cửa.', 1;

    -- Chỉ UPDATE các thuộc tính vận hành được truyền vào (không đụng TrangThai theo BR 36)
    IF @DiaChiChuan IS NOT NULL
    OR @SDTChuan IS NOT NULL
    OR @GioMoCua IS NOT NULL
    OR @GioDongCua IS NOT NULL
    OR @SucChua IS NOT NULL
    BEGIN
        UPDATE dbo.CHI_NHANH
        SET DiaChi     = COALESCE(@DiaChiChuan, DiaChi),
            SDT        = COALESCE(@SDTChuan, SDT),
            GioMoCua   = @GioMoMoi,
            GioDongCua = @GioDongMoi,
            SucChua    = COALESCE(@SucChua, SucChua)
        WHERE MaCN = @MaCNChuan;
    END;

    IF @HanhDong = 'ADD'
    BEGIN
        -- Khóa phạm vi cặp (MaCN, MaDV) để tránh lỗi trùng PK khi 2 phiên thêm cùng lúc
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.CHI_NHANH_DICH_VU WITH (UPDLOCK, HOLDLOCK)
            WHERE MaCN = @MaCNChuan AND MaDV = @MaDVChuan
        )
        BEGIN
            INSERT INTO dbo.CHI_NHANH_DICH_VU (MaCN, MaDV)
            VALUES (@MaCNChuan, @MaDVChuan);
        END;
    END
    ELSE IF @HanhDong = 'REMOVE'
    BEGIN
        -- Khóa cặp (MaCN, MaDV) trước khi kiểm tra ràng buộc phụ thuộc
        IF NOT EXISTS (
            SELECT 1
            FROM dbo.CHI_NHANH_DICH_VU WITH (UPDLOCK, HOLDLOCK)
            WHERE MaCN = @MaCNChuan AND MaDV = @MaDVChuan
        )
            THROW 50714, N'Chi nhánh hiện không cung cấp dịch vụ này.', 1;

        -- Kiểm tra cổng quét tham chiếu (FK_CONG_QUET_CHI_NHANH_DICH_VU) -> báo lỗi 50005 rõ ràng
        IF EXISTS (
            SELECT 1
            FROM dbo.CONG_QUET WITH (UPDLOCK, HOLDLOCK)
            WHERE MaCN = @MaCNChuan AND MaDV = @MaDVChuan
        )
            THROW 50005, N'Dịch vụ còn cổng quét tham chiếu, không thể gỡ khỏi chi nhánh.', 1;

        DECLARE @Now DATETIME2(0) = SYSDATETIME();

        -- Đọc RCSI (không dùng UPDLOCK, HOLDLOCK trên quét chưa có index) để tránh lock escalation
        -- toàn bảng trên GOI_DA_MUA (141k dòng) và LICH_HEN_PT; CHI_NHANH & CHI_NHANH_DICH_VU đã được khóa.
        -- Kiểm tra hiệu lực thực tế: gồm cả gói Đang hiệu lực lẫn Chưa kích hoạt còn hạn & còn buổi.
        IF EXISTS (
            SELECT 1
            FROM dbo.GOI_DA_MUA AS p
            INNER JOIN dbo.GOI_DICH_VU AS g
                ON g.MaGoi = p.MaGoi
            WHERE p.MaCNApDung = @MaCNChuan
              AND g.MaDV = @MaDVChuan
              AND (
                    (
                        p.TrangThai = N'$(PackageActive)'
                        AND p.NgayHetHan > @Now
                        AND (p.SoBuoiConLai IS NULL OR p.SoBuoiConLai > 0)
                    )
                    OR (
                        p.TrangThai = N'$(PackageInactive)'
                        AND (p.NgayHetHan IS NULL OR p.NgayHetHan > @Now)
                        AND (p.SoBuoiConLai IS NULL OR p.SoBuoiConLai > 0)
                    )
                  )
        )
            THROW 50715, N'Không thể gỡ dịch vụ vì vẫn còn gói áp dụng riêng cho chi nhánh còn hiệu lực hoặc chưa kích hoạt.', 1;

        -- Do dịch vụ PT không có cổng quét trong CONG_QUET, cần chặn thêm nếu còn lịch PT đã đặt tương lai
        IF @MaDVChuan = '$(ServicePt)'
           AND EXISTS (
               SELECT 1
               FROM dbo.LICH_HEN_PT
               WHERE MaCN = @MaCNChuan
                 AND TrangThai = N'$(PtBooked)'
                 AND NgayGioTap >= @Now
           )
            THROW 50716, N'Không thể gỡ dịch vụ PT vì chi nhánh vẫn còn lịch hẹn PT đã đặt.', 1;

        DELETE FROM dbo.CHI_NHANH_DICH_VU
        WHERE MaCN = @MaCNChuan AND MaDV = @MaDVChuan;
    END;

    COMMIT TRANSACTION;
END;
GO


/*
 * TÓM TẮT SP: dbo.usp_ChiNhanh_DoiTrangThai
 * - Làm gì:
 *     Đổi trạng thái hoạt động của chi nhánh ('Đang hoạt động', 'Tạm ngưng', 'Đóng cửa')
 *     dành cho Ban giám đốc (BR 36) và thực thi các điều kiện bảo vệ trước khi
 *     tạm ngưng hoặc đóng chi nhánh (BR 37).
 * - Làm như thế nào:
 *     1) Kiểm tra @TrangThaiMoi thuộc miền hợp lệ và khóa CHI_NHANH bằng UPDLOCK, HOLDLOCK.
 *     2) Nếu chuyển sang 'Tạm ngưng' hoặc 'Đóng cửa', khóa dòng CHI_NHANH và kiểm tra
 *        trên ảnh chụp RCSI (không đặt UPDLOCK, HOLDLOCK lên quét chưa có index để tránh
 *        lock escalation toàn chuỗi trên GOI_DA_MUA / CHECK_IN / LICH_HEN_PT):
 *        - Không còn gói GOI_DA_MUA áp dụng riêng (MaCNApDung = @MaCN) còn hiệu lực thực tế
 *          hoặc chưa kích hoạt (còn hạn & còn buổi).
 *        - Không còn lượt CHECK_IN đang mở (ThoiGianRa IS NULL) tại @MaCN.
 *        - Không còn lịch hẹn PT 'Đã đặt' từ thời điểm hiện tại trở đi tại @MaCN.
 *     3) Cập nhật TrangThai và giữ nguyên toàn bộ dữ liệu lịch sử cùng quyền của các
 *        gói toàn hệ thống (MaCNApDung IS NULL).
 */
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE dbo.usp_ChiNhanh_DoiTrangThai
    @MaCN         CHAR(4),
    @TrangThaiMoi NVARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @MaCNChuan      CHAR(4)      = NULLIF(LTRIM(RTRIM(@MaCN)), '');
    DECLARE @TrangThaiChuan NVARCHAR(20) = NULLIF(LTRIM(RTRIM(@TrangThaiMoi)), N'');
    DECLARE @TrangThaiCu    NVARCHAR(20);

    IF @MaCNChuan IS NULL
        THROW 50708, N'Mã chi nhánh không được để trống.', 1;

    IF @TrangThaiChuan IS NULL
       OR @TrangThaiChuan NOT IN (N'$(Active)', N'$(BranchPaused)', N'$(BranchClosed)')
        THROW 50717, N'Trạng thái chi nhánh không hợp lệ.', 1;

    BEGIN TRANSACTION;

    SELECT @TrangThaiCu = cn.TrangThai
    FROM dbo.CHI_NHANH AS cn WITH (UPDLOCK, HOLDLOCK)
    WHERE cn.MaCN = @MaCNChuan;

    IF @@ROWCOUNT = 0
        THROW 50713, N'Không tìm thấy chi nhánh cần đổi trạng thái.', 1;

    IF @TrangThaiChuan <> @TrangThaiCu
    BEGIN
        IF @TrangThaiChuan IN (N'$(BranchPaused)', N'$(BranchClosed)')
        BEGIN
            DECLARE @Now DATETIME2(0) = SYSDATETIME();

            -- Đọc RCSI (không dùng UPDLOCK, HOLDLOCK trên quét chưa có index) để tránh lock escalation
            -- toàn bảng trên GOI_DA_MUA (141k dòng), CHECK_IN (6.42M dòng) và LICH_HEN_PT.
            IF EXISTS (
                SELECT 1
                FROM dbo.GOI_DA_MUA AS p
                WHERE p.MaCNApDung = @MaCNChuan
                  AND (
                        (
                            p.TrangThai = N'$(PackageActive)'
                            AND p.NgayHetHan > @Now
                            AND (p.SoBuoiConLai IS NULL OR p.SoBuoiConLai > 0)
                        )
                        OR (
                            p.TrangThai = N'$(PackageInactive)'
                            AND (p.NgayHetHan IS NULL OR p.NgayHetHan > @Now)
                            AND (p.SoBuoiConLai IS NULL OR p.SoBuoiConLai > 0)
                        )
                      )
            )
                THROW 50718, N'Không thể tạm ngưng hoặc đóng cửa khi còn gói áp dụng riêng cho chi nhánh còn hiệu lực hoặc chưa kích hoạt.', 1;

            IF EXISTS (
                SELECT 1
                FROM dbo.CHECK_IN
                WHERE MaCN = @MaCNChuan
                  AND ThoiGianRa IS NULL
            )
                THROW 50719, N'Không thể tạm ngưng hoặc đóng cửa khi vẫn còn lượt check-in đang mở tại chi nhánh.', 1;

            IF EXISTS (
                SELECT 1
                FROM dbo.LICH_HEN_PT
                WHERE MaCN = @MaCNChuan
                  AND TrangThai = N'$(PtBooked)'
                  AND NgayGioTap >= @Now
            )
                THROW 50720, N'Không thể tạm ngưng hoặc đóng cửa khi vẫn còn lịch hẹn PT đã đặt tại chi nhánh.', 1;
        END;

        UPDATE dbo.CHI_NHANH
        SET TrangThai = @TrangThaiChuan
        WHERE MaCN = @MaCNChuan;
    END;

    COMMIT TRANSACTION;
END;
GO
