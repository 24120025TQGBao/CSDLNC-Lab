:r db/constants.sql
-- Stored procedures for FitLife Hub — Member & Check-in subsystem (HV-TVP / FL-01).
-- Error code range: 53001–53099 (avoids collision with FL-03 billing 51001–51099).
-- Run with sqlcmd -b -I -f 65001 from the repository root after db/01_schema.sql.
SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
GO

IF OBJECT_ID(N'dbo.SEQ_CHECK_IN', N'SO') IS NULL
BEGIN
    -- Start at 90,000,000 so runtime-generated IDs (CI90000000..CI99999999)
    -- never collide with seeded historical IDs (CI00000001..CI06423103).
    CREATE SEQUENCE dbo.SEQ_CHECK_IN
        AS INT
        START WITH 90000000
        INCREMENT BY 1
        MINVALUE 90000000
        MAXVALUE 99999999
        NO CYCLE
        CACHE 100;
END;
GO

/* ============================================================================
   FL-01 / KB1: Gate Check-in
   Lock order (docs/demo-contract.md): HOI_VIEN -> GOI_DA_MUA -> CHECK_IN
   Rules: BR 46–49, BR 75–80, BR 85
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_CheckIn_VaoCong
    @MaHV CHAR(10),
    @MaCN CHAR(4),
    @MaThietBi CHAR(6),
    @ThoiGianVao DATETIME2(0) = NULL,
    @MaCheckIn CHAR(10) = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @Now DATETIME2(0) = COALESCE(@ThoiGianVao, CONVERT(DATETIME2(0), SYSDATETIME()));
    DECLARE @NowTime TIME(0) = CAST(@Now AS TIME(0));
    DECLARE @MemberStatus NVARCHAR(20);
    DECLARE @MaDV VARCHAR(10);
    DECLARE @BranchStatus NVARCHAR(20);
    DECLARE @GioMoCua TIME(0);
    DECLARE @GioDongCua TIME(0);

    DECLARE @MaGoiDaMua CHAR(10);
    DECLARE @ThoiHanThang TINYINT;
    DECLARE @CatalogSoBuoi SMALLINT;
    DECLARE @NgayKichHoat DATETIME2(0);
    DECLARE @NgayHetHan DATETIME2(0);
    DECLARE @SoBuoiConLai SMALLINT;
    DECLARE @PkgStatus NVARCHAR(20);
    DECLARE @DeductSession BIT = 0;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- 1. Lock HOI_VIEN first (shared lock order + serializes concurrent scans for the same member).
        SELECT @MemberStatus = TrangThai
        FROM dbo.HOI_VIEN WITH (UPDLOCK, HOLDLOCK)
        WHERE MaHV = @MaHV;

        IF @MemberStatus IS NULL
            THROW 53001, N'Hội viên không tồn tại.', 1;
        IF @MemberStatus <> N'$(Active)'
            THROW 53002, N'Hồ sơ hội viên không ở trạng thái đang hoạt động.', 1;

        -- 2. Validate branch, opening hours, and gate device under RCSI.
        SELECT @MaDV = c.MaDV,
               @BranchStatus = n.TrangThai,
               @GioMoCua = n.GioMoCua,
               @GioDongCua = n.GioDongCua
        FROM dbo.CONG_QUET AS c
        JOIN dbo.CHI_NHANH AS n ON n.MaCN = c.MaCN
        WHERE c.MaCN = @MaCN AND c.MaThietBi = @MaThietBi;

        IF @MaDV IS NULL
            THROW 53003, N'Thiết bị cổng quét không hợp lệ tại chi nhánh.', 1;
        IF @MaDV = '$(ServicePt)'
            THROW 53004, N'Cổng quét không hỗ trợ dịch vụ PT 1-1.', 1;
        IF @BranchStatus <> N'$(Active)'
            THROW 53005, N'Chi nhánh không ở trạng thái đang hoạt động.', 1;
        IF @NowTime < @GioMoCua OR @NowTime >= @GioDongCua
            THROW 53006, N'Ngoài giờ hoạt động của chi nhánh.', 1;

        -- 3. Reject if the member already has an open visit anywhere in the chain (UX_CHECK_IN_LuotMo seek).
        IF EXISTS (
            SELECT 1
            FROM dbo.CHECK_IN
            WHERE MaHV = @MaHV AND ThoiGianRa IS NULL
        )
            THROW 53007, N'Hội viên đang có một lượt check-in chưa đóng.', 1;

        -- 4. Find best eligible package under RCSI (BR 85: unlimited before single-use Spa, nearest expiry first).
        SELECT TOP (1)
               @MaGoiDaMua = g.MaGoiDaMua
        FROM dbo.GOI_DA_MUA AS g
        JOIN dbo.HOA_DON AS h ON h.MaHD = g.MaHD
        JOIN dbo.GOI_DICH_VU AS d ON d.MaGoi = g.MaGoi
        WHERE h.MaHV = @MaHV
          AND h.TrangThai = N'$(InvoicePaid)'
          AND d.MaDV = @MaDV
          AND d.MaDV <> '$(ServicePt)'
          AND (g.MaCNApDung IS NULL OR g.MaCNApDung = @MaCN)
          AND (
                (d.SoBuoi IS NULL AND g.SoBuoiConLai IS NULL)
                OR (d.MaDV = '$(ServiceSpa)' AND d.SoBuoi IS NOT NULL AND g.SoBuoiConLai > 0)
              )
          AND (
                (g.TrangThai = N'$(PackageActive)' AND g.NgayKichHoat <= @Now AND @Now < g.NgayHetHan)
                OR (
                    g.TrangThai = N'$(PackageInactive)'
                    AND g.NgayKichHoat IS NULL
                    AND (
                        (d.SoBuoi IS NULL AND g.NgayHetHan IS NULL)
                        OR (g.NgayHetHan IS NOT NULL AND @Now < g.NgayHetHan)
                    )
                )
              )
        ORDER BY
            CASE WHEN d.SoBuoi IS NULL THEN 0 ELSE 1 END,
            CASE WHEN g.NgayHetHan IS NULL THEN 1 ELSE 0 END,
            g.NgayHetHan ASC,
            g.MaGoiDaMua ASC;

        IF @MaGoiDaMua IS NULL
            THROW 53008, N'Hội viên không có gói dịch vụ hợp lệ để vào cổng.', 1;

        -- 5. Lock GOI_DA_MUA by PK and re-validate all eligibility conditions (guards against concurrent KB8 cancel).
        SELECT @ThoiHanThang = d.ThoiHanThang,
               @CatalogSoBuoi = d.SoBuoi,
               @NgayKichHoat = g.NgayKichHoat,
               @NgayHetHan = g.NgayHetHan,
               @SoBuoiConLai = g.SoBuoiConLai,
               @PkgStatus = g.TrangThai
        FROM dbo.GOI_DA_MUA AS g WITH (UPDLOCK, HOLDLOCK)
        JOIN dbo.HOA_DON AS h ON h.MaHD = g.MaHD
        JOIN dbo.GOI_DICH_VU AS d ON d.MaGoi = g.MaGoi
        WHERE g.MaGoiDaMua = @MaGoiDaMua
          AND h.MaHV = @MaHV
          AND h.TrangThai = N'$(InvoicePaid)'
          AND d.MaDV = @MaDV
          AND d.MaDV <> '$(ServicePt)'
          AND (g.MaCNApDung IS NULL OR g.MaCNApDung = @MaCN)
          AND (
                (d.SoBuoi IS NULL AND g.SoBuoiConLai IS NULL)
                OR (d.MaDV = '$(ServiceSpa)' AND d.SoBuoi IS NOT NULL AND g.SoBuoiConLai > 0)
              )
          AND (
                (g.TrangThai = N'$(PackageActive)' AND g.NgayKichHoat <= @Now AND @Now < g.NgayHetHan)
                OR (
                    g.TrangThai = N'$(PackageInactive)'
                    AND g.NgayKichHoat IS NULL
                    AND (
                        (d.SoBuoi IS NULL AND g.NgayHetHan IS NULL)
                        OR (g.NgayHetHan IS NOT NULL AND @Now < g.NgayHetHan)
                    )
                )
              );

        IF @PkgStatus IS NULL
            THROW 53009, N'Gói dịch vụ không còn hợp lệ sau khi khóa.', 1;

        IF @CatalogSoBuoi IS NOT NULL
            SET @DeductSession = 1;

        -- 6. Activate package on first use and/or deduct 1 Spa session atomically.
        --    When a session-based Spa ticket drops 1 -> 0, transition directly to PackageExpired.
        IF @NgayKichHoat IS NULL OR @DeductSession = 1
        BEGIN
            UPDATE dbo.GOI_DA_MUA
            SET NgayKichHoat = COALESCE(NgayKichHoat, @Now),
                NgayHetHan   = COALESCE(NgayHetHan, DATEADD(MONTH, @ThoiHanThang, @Now)),
                TrangThai    = CASE
                                   WHEN @DeductSession = 1 AND SoBuoiConLai = 1 THEN N'$(PackageExpired)'
                                   ELSE N'$(PackageActive)'
                               END,
                SoBuoiConLai = CASE WHEN @DeductSession = 1 THEN SoBuoiConLai - 1 ELSE SoBuoiConLai END
            WHERE MaGoiDaMua = @MaGoiDaMua
              AND TrangThai IN (N'$(PackageActive)', N'$(PackageInactive)')
              AND (@DeductSession = 0 OR SoBuoiConLai > 0);

            IF @@ROWCOUNT <> 1
                THROW 53010, N'Không thể kích hoạt hoặc trừ lượt gói dịch vụ.', 1;
        END;

        -- 7. Record check-in (UX_CHECK_IN_LuotMo enforces at most one open visit chain-wide).
        IF @MaCheckIn IS NULL OR LEN(LTRIM(RTRIM(@MaCheckIn))) = 0
        BEGIN
            DECLARE @Seq INT = NEXT VALUE FOR dbo.SEQ_CHECK_IN;
            SET @MaCheckIn = 'CI' + RIGHT('00000000' + CAST(@Seq AS VARCHAR(8)), 8);
        END;

        INSERT INTO dbo.CHECK_IN (MaCheckIn, MaHV, MaCN, MaGoiDaMua, MaThietBi, ThoiGianVao, ThoiGianRa)
        VALUES (@MaCheckIn, @MaHV, @MaCN, @MaGoiDaMua, @MaThietBi, @Now, NULL);

        COMMIT TRANSACTION;

        SELECT ci.MaCheckIn,
               ci.MaHV,
               ci.MaCN,
               ci.MaThietBi,
               ci.MaGoiDaMua,
               ci.ThoiGianVao,
               ci.ThoiGianRa,
               g.NgayKichHoat,
               g.NgayHetHan,
               g.SoBuoiConLai,
               g.TrangThai AS TrangThaiGoi
        FROM dbo.CHECK_IN AS ci
        JOIN dbo.GOI_DA_MUA AS g ON g.MaGoiDaMua = ci.MaGoiDaMua
        WHERE ci.MaCheckIn = @MaCheckIn;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO

/* ============================================================================
   FL-01 / KB2a: Open-Visit Lookup (chain-wide, uses UX_CHECK_IN_LuotMo)
   Rules: BR 48
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_CheckIn_TraLuotMo
    @MaHV CHAR(10)
AS
BEGIN
    SET NOCOUNT ON;

    SELECT MaCheckIn,
           MaHV,
           MaCN,
           MaGoiDaMua,
           MaThietBi,
           ThoiGianVao
    FROM dbo.CHECK_IN
    WHERE MaHV = @MaHV
      AND ThoiGianRa IS NULL;
END;
GO

/* ============================================================================
   FL-01 / KB2b: Gate Check-out (or staff close of an overnight open visit)
   Rules: BR 49, BR 82, BR 84
   Does not re-check package expiry or remaining sessions.
   ============================================================================ */
CREATE OR ALTER PROCEDURE dbo.usp_CheckIn_CheckOut
    @MaHV CHAR(10),
    @MaCheckIn CHAR(10) = NULL,
    @ThoiGianRa DATETIME2(0) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @OutTime DATETIME2(0) = COALESCE(@ThoiGianRa, CONVERT(DATETIME2(0), SYSDATETIME()));
    DECLARE @TargetCheckIn CHAR(10) = @MaCheckIn;
    DECLARE @ThoiGianVao DATETIME2(0);

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Lookup open visit if MaCheckIn was not supplied (UX_CHECK_IN_LuotMo seek).
        IF @TargetCheckIn IS NULL OR LEN(LTRIM(RTRIM(@TargetCheckIn))) = 0
        BEGIN
            SELECT @TargetCheckIn = MaCheckIn,
                   @ThoiGianVao = ThoiGianVao
            FROM dbo.CHECK_IN WITH (UPDLOCK, HOLDLOCK)
            WHERE MaHV = @MaHV
              AND ThoiGianRa IS NULL;
        END
        ELSE
        BEGIN
            SELECT @ThoiGianVao = ThoiGianVao
            FROM dbo.CHECK_IN WITH (UPDLOCK, HOLDLOCK)
            WHERE MaCheckIn = @TargetCheckIn
              AND MaHV = @MaHV
              AND ThoiGianRa IS NULL;
        END;

        IF @TargetCheckIn IS NULL OR @ThoiGianVao IS NULL
            THROW 53020, N'Không tìm thấy lượt check-in đang mở để đóng.', 1;

        IF @OutTime < @ThoiGianVao
            THROW 53021, N'Thời gian ra không được sớm hơn thời gian vào.', 1;

        UPDATE dbo.CHECK_IN
        SET ThoiGianRa = @OutTime
        WHERE MaCheckIn = @TargetCheckIn
          AND MaHV = @MaHV
          AND ThoiGianRa IS NULL
          AND ThoiGianVao <= @OutTime;

        IF @@ROWCOUNT <> 1
            THROW 53022, N'Lượt check-in đã được đóng trước đó hoặc không hợp lệ.', 1;

        COMMIT TRANSACTION;

        SELECT MaCheckIn,
               MaHV,
               MaCN,
               MaGoiDaMua,
               MaThietBi,
               ThoiGianVao,
               ThoiGianRa
        FROM dbo.CHECK_IN
        WHERE MaCheckIn = @TargetCheckIn;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0
            ROLLBACK TRANSACTION;
        THROW;
    END CATCH;
END;
GO
