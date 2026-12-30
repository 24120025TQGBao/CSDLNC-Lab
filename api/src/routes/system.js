const express = require('express');
const { sql, execQuery, resolveDbName } = require('../db');

const router = express.Router();

// GET /api/health — check both Baseline & Tuned DB connectivity and active performance indexes
router.get('/health', async (_req, res) => {
  const modes = ['baseline', 'tuned'];
  const status = {};

  for (const mode of modes) {
    const dbName = resolveDbName(mode);
    try {
      const r = await execQuery(mode, `
        SELECT i.name AS IndexName, OBJECT_NAME(i.object_id) AS TableName, ds.name AS DataSpace
        FROM sys.indexes AS i
        JOIN sys.data_spaces AS ds ON ds.data_space_id = i.data_space_id
        WHERE i.name LIKE 'IX_%'
          AND OBJECTPROPERTY(i.object_id, 'IsUserTable') = 1
        ORDER BY TableName, IndexName;
      `);
      const partCheck = await execQuery(mode, `
        SELECT CASE WHEN EXISTS (SELECT 1 FROM sys.partition_schemes WHERE name = N'ps_CheckIn_Thang') THEN 1 ELSE 0 END AS IsPartitioned;
      `);
      status[mode] = {
        connected: true,
        database: dbName,
        isPartitioned: partCheck.rows[0]?.IsPartitioned === 1,
        activePerfIndexes: r.rows,
      };
    } catch (err) {
      status[mode] = {
        connected: false,
        database: dbName,
        error: err.message,
      };
    }
  }

  res.json({ ok: true, status });
});

// POST /api/system/reset-fl08 — reset isolated FL-08 check-in demo fixtures on BOTH Baseline & Tuned DBs
// Preserves full parity with TH_DOANH_THU_NGAY (KB6), TH_CHI_TIEU_NGAY & HOI_VIEN (KB9), and LICH_SU_DIEM.
router.post('/reset-fl08', async (req, res) => {
  const targetModes = req.body?.mode && req.body?.both === false ? [req.body.mode] : ['baseline', 'tuned'];
  const resetSql = `
      SET XACT_ABORT ON;
      BEGIN TRANSACTION;

      DECLARE @OldGoi DECIMAL(12, 2) = 0;
      DECLARE @OldCnt INT = 0;
      SELECT @OldGoi = COALESCE(SUM(TongTien - GiamGia), 0),
             @OldCnt = COUNT(*)
      FROM dbo.HOA_DON
      WHERE MaHD LIKE 'HD9999%'
        AND TrangThai = N'Đã thanh toán'
        AND MaCN = 'CN01'
        AND CONVERT(date, NgayThanhToan) = '2026-12-01';

      DELETE FROM dbo.CHECK_IN
      WHERE ThoiGianVao >= CAST('2026-12-01T00:00:00' AS DATETIME2(0))
        AND MaHV IN ('HV99990001','HV99990002','HV99990003','HV99990004');
      DELETE FROM dbo.LICH_SU_DIEM WHERE MaHD LIKE 'HD9999%' OR MaHV IN ('HV99990001','HV99990002','HV99990003','HV99990004');
      DELETE FROM dbo.TH_CHI_TIEU_NGAY WHERE MaHV IN ('HV99990001','HV99990002','HV99990003','HV99990004');
      DELETE FROM dbo.GOI_DA_MUA WHERE MaGoiDaMua LIKE 'GM9999%';
      DELETE FROM dbo.CHI_TIET_HOA_DON WHERE MaHD LIKE 'HD9999%';
      DELETE FROM dbo.HOA_DON WHERE MaHD LIKE 'HD9999%';
      DELETE FROM dbo.HOI_VIEN WHERE MaHV IN ('HV99990001','HV99990002','HV99990003','HV99990004');

      DECLARE @MaNV CHAR(7) = (SELECT TOP (1) MaNV FROM dbo.NHAN_VIEN ORDER BY MaNV);
      DECLARE @GateGymCN01 CHAR(6) = (SELECT TOP (1) MaThietBi FROM dbo.CONG_QUET WHERE MaCN = 'CN01' AND MaDV = 'GYM' ORDER BY MaThietBi);

      INSERT INTO dbo.HOI_VIEN (MaHV, HoTen, SDT, NgaySinh, TrangThai, DiemHienCo, HangHoiVien, ChiTieu12Thang) VALUES
        ('HV99990001', N'FL08 Test Member Active 1',  '0909990001', '1998-01-01', N'Đang hoạt động', 50, 'Silver', 5000000),
        ('HV99990002', N'FL08 Test Member Overnight', '0909990002', '1997-02-02', N'Đang hoạt động', 50, 'Silver', 5000000),
        ('HV99990003', N'FL08 Test Member Spa Scope', '0909990003', '1996-03-03', N'Đang hoạt động', 10, 'Silver', 1000000),
        ('HV99990004', N'FL08 Test Member Locked',    '0909990004', '1995-04-04', N'Bị khóa',        50, 'Silver', 5000000);

      INSERT INTO dbo.HOA_DON (MaHD, MaCN, MaNVLap, MaHV, NgayLap, TrangThai, HinhThucThanhToan, NgayThanhToan, TongTien, GiamGia) VALUES
        ('HD99990001', 'CN01', @MaNV, 'HV99990001', '2026-12-01T09:00:00', N'Đã thanh toán', N'Tiền mặt', '2026-12-01T09:00:00', 5000000, 0),
        ('HD99990002', 'CN01', @MaNV, 'HV99990002', '2026-12-01T09:00:00', N'Đã thanh toán', N'Tiền mặt', '2026-12-01T09:00:00', 5000000, 0),
        ('HD99990003', 'CN01', @MaNV, 'HV99990003', '2026-12-01T09:00:00', N'Đã thanh toán', N'Tiền mặt', '2026-12-01T09:00:00', 1000000, 0),
        ('HD99990004', 'CN01', @MaNV, 'HV99990004', '2026-12-01T09:00:00', N'Đã thanh toán', N'Tiền mặt', '2026-12-01T09:00:00', 5000000, 0);

      INSERT INTO dbo.CHI_TIET_HOA_DON (MaHD, MaDong, LoaiDong, MaSP, MaGoi, DonGiaChot, SoLuong, GiamGiaDong) VALUES
        ('HD99990001', 1, 'GOI', NULL, 'GYM12', 5000000, 1, 0),
        ('HD99990002', 1, 'GOI', NULL, 'GYM12', 5000000, 1, 0),
        ('HD99990003', 1, 'GOI', NULL, 'SPA1',  1000000, 1, 0),
        ('HD99990004', 1, 'GOI', NULL, 'GYM12', 5000000, 1, 0);

      INSERT INTO dbo.GOI_DA_MUA (MaGoiDaMua, MaGoi, MaHD, MaDong, MaCNApDung, NgayKichHoat, NgayHetHan, SoBuoiConLai, TrangThai) VALUES
        ('GM99990001', 'GYM12', 'HD99990001', 1, NULL,   NULL,                  NULL,                  NULL, N'Chưa kích hoạt'),
        ('GM99990002', 'GYM12', 'HD99990002', 1, NULL,   '2026-12-01T09:00:00', '2027-12-01T09:00:00', NULL, N'Đang hiệu lực'),
        ('GM99990003', 'SPA1',  'HD99990003', 1, 'CN01', NULL,                  '2027-03-01T09:00:00', 1,    N'Chưa kích hoạt'),
        ('GM99990004', 'GYM12', 'HD99990004', 1, NULL,   '2026-12-01T09:00:00', '2027-12-01T09:00:00', NULL, N'Đang hiệu lực');

      INSERT INTO dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau) VALUES
        ('GD99990001', 'HV99990001', 'HD99990001', N'Tích điểm', 50, '2026-12-01T09:00:00', 'FL08-EARN-HD99990001'),
        ('GD99990002', 'HV99990002', 'HD99990002', N'Tích điểm', 50, '2026-12-01T09:00:00', 'FL08-EARN-HD99990002'),
        ('GD99990003', 'HV99990003', 'HD99990003', N'Tích điểm', 10, '2026-12-01T09:00:00', 'FL08-EARN-HD99990003'),
        ('GD99990004', 'HV99990004', 'HD99990004', N'Tích điểm', 50, '2026-12-01T09:00:00', 'FL08-EARN-HD99990004');

      INSERT INTO dbo.TH_CHI_TIEU_NGAY (MaHV, Ngay, TongChiTieuHopLe) VALUES
        ('HV99990001', '2026-12-01', 5000000),
        ('HV99990002', '2026-12-01', 5000000),
        ('HV99990003', '2026-12-01', 1000000),
        ('HV99990004', '2026-12-01', 5000000);

      DECLARE @DeltaGoi DECIMAL(12, 2) = 16000000 - @OldGoi;
      DECLARE @DeltaCnt INT = 4 - @OldCnt;
      IF @DeltaGoi <> 0 OR @DeltaCnt <> 0
      BEGIN
        UPDATE dbo.TH_DOANH_THU_NGAY WITH (UPDLOCK, HOLDLOCK)
        SET DoanhThuGoi = DoanhThuGoi + @DeltaGoi,
            SoHoaDon    = SoHoaDon + @DeltaCnt
        WHERE Ngay = '2026-12-01' AND MaCN = 'CN01';

        IF @@ROWCOUNT = 0
          INSERT INTO dbo.TH_DOANH_THU_NGAY (Ngay, MaCN, DoanhThuSP, DoanhThuGoi, SoHoaDon)
          VALUES ('2026-12-01', 'CN01', 0, @DeltaGoi, @DeltaCnt);
      END;

      INSERT INTO dbo.CHECK_IN (MaCheckIn, MaHV, MaCN, MaGoiDaMua, MaThietBi, ThoiGianVao, ThoiGianRa)
      VALUES ('CI99990002', 'HV99990002', 'CN01', 'GM99990002', @GateGymCN01, '2026-12-10T21:00:00', NULL);

      COMMIT TRANSACTION;
  `;
  try {
    const results = [];
    for (const m of targetModes) {
      const r = await execQuery(m, resetSql);
      results.push(`${r.database} (${r.elapsedMs} ms)`);
    }
    res.json({ ok: true, message: `Đã reset fixture FL-08 trên ${results.join(' & ')} (đồng bộ TH_DOANH_THU_NGAY & TH_CHI_TIEU_NGAY).` });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

// POST /api/system/compare-crud-overhead — Measure Read-Gain vs CRUD Write-Penalty
// across Baseline (0 IX_*) vs Tuned (6 IX_* + Partition). Every write probe runs inside
// BEGIN TRAN ... ROLLBACK TRAN so zero rows are permanently modified.
router.post('/compare-crud-overhead', async (req, res) => {
  const rawN = Number(req.body?.batchSize ?? 500);
  const batchSize = Number.isFinite(rawN) ? Math.max(50, Math.min(1000, Math.trunc(rawN))) : 500;

  const probeSql = `
    SET NOCOUNT ON;
    SET XACT_ABORT ON;

    DECLARE @N INT = @BatchSize;
    DECLARE @lr0 BIGINT, @lr1 BIGINT, @cpu0 INT, @cpu1 INT, @t0 DATETIME2(7), @us BIGINT, @cnt INT;

    DECLARE @Results TABLE (
      SortOrder    INT IDENTITY(1,1),
      ProbeKey     VARCHAR(32),
      Category     VARCHAR(10),
      OpType       VARCHAR(10),
      TableName    VARCHAR(40),
      IndexTarget  NVARCHAR(80),
      Description  NVARCHAR(160),
      RowCountOp   INT,
      LogicalReads BIGINT,
      CpuMs        INT,
      ElapsedMs    DECIMAL(12, 3)
    );

    -- Shared deterministic lookup values (prepared before any timing)
    DECLARE @SampleHV CHAR(10), @SampleSDT VARCHAR(12), @SampleGoi CHAR(10), @SamplePT CHAR(7);
    SELECT TOP (1) @SampleHV = MaHV FROM dbo.HOA_DON WHERE MaHV IS NOT NULL ORDER BY MaHD;
    SELECT @SampleSDT = SDT FROM dbo.HOI_VIEN WHERE MaHV = @SampleHV;
    SELECT TOP (1) @SampleGoi = MaGoiDaMua FROM dbo.GOI_DA_MUA ORDER BY MaGoiDaMua;
    SELECT TOP (1) @SamplePT = MaNV FROM dbo.NHAN_VIEN ORDER BY MaNV;

    SELECT ROW_NUMBER() OVER (ORDER BY MaCN) - 1 AS BranchIdx, MaCN, MIN(MaThietBi) AS MaThietBi
    INTO #BranchGates
    FROM dbo.CONG_QUET
    GROUP BY MaCN;
    CREATE UNIQUE CLUSTERED INDEX CX_BranchGates ON #BranchGates (BranchIdx);
    DECLARE @BranchCount INT = (SELECT COUNT(*) FROM #BranchGates);

    -- Pre-build seed/key temp tables OUTSIDE timed blocks
    SELECT TOP (@N) ROW_NUMBER() OVER (ORDER BY MaHV) AS rn, MaHV
    INTO #HvSeed
    FROM dbo.HOI_VIEN
    ORDER BY MaHV;
    CREATE UNIQUE CLUSTERED INDEX CX_HvSeed ON #HvSeed (rn);

    SELECT TOP (@N) ThoiGianVao, MaCheckIn
    INTO #CiKeys
    FROM dbo.CHECK_IN
    WHERE ThoiGianVao >= CAST('2026-12-01T00:00:00' AS DATETIME2(0))
      AND ThoiGianRa IS NOT NULL
    ORDER BY ThoiGianVao DESC, MaCheckIn DESC;
    CREATE UNIQUE CLUSTERED INDEX CX_CiKeys ON #CiKeys (ThoiGianVao, MaCheckIn);

    SELECT TOP (@N) ROW_NUMBER() OVER (ORDER BY MaHD DESC) AS rn, MaHD, MaHV
    INTO #HdSeed
    FROM dbo.HOA_DON
    WHERE TrangThai = N'Đã thanh toán'
      AND NgayThanhToan IS NOT NULL
      AND MaHV IS NOT NULL
    ORDER BY MaHD DESC;
    CREATE UNIQUE CLUSTERED INDEX CX_HdSeed ON #HdSeed (MaHD);

    SELECT TOP (@N) MaGD
    INTO #LsdDelKeys
    FROM dbo.LICH_SU_DIEM
    WHERE MaHD IS NOT NULL
    ORDER BY MaGD DESC;
    CREATE UNIQUE CLUSTERED INDEX CX_LsdDelKeys ON #LsdDelKeys (MaGD);

    -- =====================================================================
    -- PART A: WRITE-PENALTY CRUD PROBES (each wrapped in BEGIN TRAN ... ROLLBACK)
    -- =====================================================================

    -- 1. INSERT CHECK_IN spread evenly across all 12 branches (touches I2 on 6.42M partitioned table)
    BEGIN TRANSACTION;
    SELECT @lr0 = logical_reads, @cpu0 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t0 = SYSDATETIME();

    INSERT INTO dbo.CHECK_IN (MaCheckIn, MaHV, MaCN, MaGoiDaMua, MaThietBi, ThoiGianVao, ThoiGianRa)
    SELECT
      'WP' + RIGHT('00000000' + CAST(s.rn AS VARCHAR(8)), 8),
      s.MaHV,
      g.MaCN,
      @SampleGoi,
      g.MaThietBi,
      DATEADD(SECOND, s.rn, CAST('2026-12-12T10:00:00' AS DATETIME2(0))),
      DATEADD(MINUTE, 30, DATEADD(SECOND, s.rn, CAST('2026-12-12T10:00:00' AS DATETIME2(0))))
    FROM #HvSeed AS s
    JOIN #BranchGates AS g ON g.BranchIdx = (s.rn - 1) % @BranchCount;

    SET @us = DATEDIFF_BIG(MICROSECOND, @t0, SYSDATETIME());
    SELECT @lr1 = logical_reads, @cpu1 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    ROLLBACK TRANSACTION;
    INSERT INTO @Results (ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs)
    VALUES ('C1_CHECKIN_INS', 'WRITE', 'INSERT', 'CHECK_IN', N'I2 (Aligned, 6.42M)', N'Chèn lượt quẹt cổng trải đều 12 chi nhánh (bảng nóng 6,42M dòng)', @N, @lr1 - @lr0, @cpu1 - @cpu0, CAST(@us / 1000.0 AS DECIMAL(12,3)));

    -- 2. UPDATE CHECK_IN.ThoiGianRa (I2 INCLUDE column -> in-place leaf update)
    BEGIN TRANSACTION;
    SELECT @lr0 = logical_reads, @cpu0 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t0 = SYSDATETIME();

    UPDATE c
    SET ThoiGianRa = DATEADD(MINUTE, 1, c.ThoiGianRa)
    FROM dbo.CHECK_IN AS c
    JOIN #CiKeys AS k ON k.ThoiGianVao = c.ThoiGianVao AND k.MaCheckIn = c.MaCheckIn;

    SET @us = DATEDIFF_BIG(MICROSECOND, @t0, SYSDATETIME());
    SELECT @lr1 = logical_reads, @cpu1 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    ROLLBACK TRANSACTION;
    INSERT INTO @Results (ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs)
    VALUES ('U1_CHECKIN_OUT', 'WRITE', 'UPDATE', 'CHECK_IN', N'I2 (cột INCLUDE)', N'Check-out cập nhật ThoiGianRa (cập nhật cột INCLUDE trên I2)', @N, @lr1 - @lr0, @cpu1 - @cpu0, CAST(@us / 1000.0 AS DECIMAL(12,3)));

    -- 3. INSERT LICH_SU_DIEM (touches BOTH I4 and I5)
    BEGIN TRANSACTION;
    SELECT @lr0 = logical_reads, @cpu0 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t0 = SYSDATETIME();

    INSERT INTO dbo.LICH_SU_DIEM (MaGD, MaHV, MaHD, Loai, SoDiem, ThoiDiem, MaYeuCau)
    SELECT
      'WP' + RIGHT('00000000' + CAST(rn AS VARCHAR(8)), 8),
      MaHV,
      MaHD,
      N'Tích điểm',
      10,
      CAST('2026-12-12T10:00:00' AS DATETIME2(0)),
      'WP-LSD-' + CAST(rn AS VARCHAR(10))
    FROM #HdSeed;

    SET @us = DATEDIFF_BIG(MICROSECOND, @t0, SYSDATETIME());
    SELECT @lr1 = logical_reads, @cpu1 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    ROLLBACK TRANSACTION;
    INSERT INTO @Results (ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs)
    VALUES ('C2_LSD_INS', 'WRITE', 'INSERT', 'LICH_SU_DIEM', N'I4 + I5 (2 index)', N'Ghi bút toán tích điểm (bảo trì đồng thời 2 index)', @N, @lr1 - @lr0, @cpu1 - @cpu0, CAST(@us / 1000.0 AS DECIMAL(12,3)));

    -- 4. DELETE LICH_SU_DIEM (removes from BOTH I4 and I5)
    BEGIN TRANSACTION;
    SELECT @lr0 = logical_reads, @cpu0 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t0 = SYSDATETIME();

    DELETE d
    FROM dbo.LICH_SU_DIEM AS d
    JOIN #LsdDelKeys AS k ON k.MaGD = d.MaGD;

    SET @us = DATEDIFF_BIG(MICROSECOND, @t0, SYSDATETIME());
    SELECT @lr1 = logical_reads, @cpu1 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    ROLLBACK TRANSACTION;
    INSERT INTO @Results (ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs)
    VALUES ('D1_LSD_DEL', 'WRITE', 'DELETE', 'LICH_SU_DIEM', N'I4 + I5 (2 index)', N'Xóa bút toán điểm (xóa khóa khỏi 2 cây B-tree)', @N, @lr1 - @lr0, @cpu1 - @cpu0, CAST(@us / 1000.0 AS DECIMAL(12,3)));

    -- 5. UPDATE HOA_DON.TrangThai (I1 Key column -> delete + insert key move)
    BEGIN TRANSACTION;
    SELECT @lr0 = logical_reads, @cpu0 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t0 = SYSDATETIME();

    UPDATE h
    SET TrangThai = N'Đã hủy',
        NgayHuy = DATEADD(MINUTE, 1, h.NgayThanhToan)
    FROM dbo.HOA_DON AS h
    JOIN #HdSeed AS k ON k.MaHD = h.MaHD;

    SET @us = DATEDIFF_BIG(MICROSECOND, @t0, SYSDATETIME());
    SELECT @lr1 = logical_reads, @cpu1 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    ROLLBACK TRANSACTION;
    INSERT INTO @Results (ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs)
    VALUES ('U2_HD_KEY', 'WRITE', 'UPDATE', 'HOA_DON', N'I1 (cột Key)', N'Đổi trạng thái hóa đơn (di chuyển khóa trên B-tree I1)', @N, @lr1 - @lr0, @cpu1 - @cpu0, CAST(@us / 1000.0 AS DECIMAL(12,3)));

    -- 6. INSERT LICH_HEN_PT ('Đã đặt' -> I3 Filtered skips entirely => +0 LR)
    BEGIN TRANSACTION;
    SELECT @lr0 = logical_reads, @cpu0 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t0 = SYSDATETIME();

    INSERT INTO dbo.LICH_HEN_PT (MaLichHen, MaHV, MaPT, MaCN, MaGoiDaMua, NgayGioTap, TrangThai)
    SELECT
      'WP' + RIGHT('00000000' + CAST(rn AS VARCHAR(8)), 8),
      MaHV,
      @SamplePT,
      'CN01',
      @SampleGoi,
      DATEADD(HOUR, rn, CAST('2028-01-01T00:00:00' AS DATETIME2(0))),
      N'Đã đặt'
    FROM #HvSeed;

    SET @us = DATEDIFF_BIG(MICROSECOND, @t0, SYSDATETIME());
    SELECT @lr1 = logical_reads, @cpu1 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    ROLLBACK TRANSACTION;
    INSERT INTO @Results (ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs)
    VALUES ('C3_PT_BOOK', 'WRITE', 'INSERT', 'LICH_HEN_PT', N'I3 (Filtered)', N'Đặt lịch PT mới (Đã đặt — kỳ vọng +0 LR nhờ lọc I3)', @N, @lr1 - @lr0, @cpu1 - @cpu0, CAST(@us / 1000.0 AS DECIMAL(12,3)));

    -- 7. UPDATE LICH_HEN_PT -> 'Đã hoàn thành' (enters filtered I3)
    BEGIN TRANSACTION;
    INSERT INTO dbo.LICH_HEN_PT (MaLichHen, MaHV, MaPT, MaCN, MaGoiDaMua, NgayGioTap, TrangThai)
    SELECT
      'WP' + RIGHT('00000000' + CAST(rn AS VARCHAR(8)), 8),
      MaHV,
      @SamplePT,
      'CN01',
      @SampleGoi,
      DATEADD(HOUR, rn, CAST('2028-01-01T00:00:00' AS DATETIME2(0))),
      N'Đã đặt'
    FROM #HvSeed;

    SELECT @lr0 = logical_reads, @cpu0 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t0 = SYSDATETIME();

    UPDATE dbo.LICH_HEN_PT
    SET TrangThai = N'Đã hoàn thành'
    WHERE MaLichHen LIKE 'WP%';

    SET @us = DATEDIFF_BIG(MICROSECOND, @t0, SYSDATETIME());
    SELECT @lr1 = logical_reads, @cpu1 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    ROLLBACK TRANSACTION;
    INSERT INTO @Results (ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs)
    VALUES ('U3_PT_DONE', 'WRITE', 'UPDATE', 'LICH_HEN_PT', N'I3 (Filtered)', N'Hoàn thành buổi PT (chèn mới dòng vào Filtered I3)', @N, @lr1 - @lr0, @cpu1 - @cpu0, CAST(@us / 1000.0 AS DECIMAL(12,3)));

    -- 8. UPDATE HOI_VIEN.DiemHienCo (I6 narrow, NO INCLUDE => +0 LR)
    BEGIN TRANSACTION;
    SELECT @lr0 = logical_reads, @cpu0 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t0 = SYSDATETIME();

    UPDATE hv
    SET DiemHienCo = hv.DiemHienCo + 1,
        ChiTieu12Thang = hv.ChiTieu12Thang + 100000
    FROM dbo.HOI_VIEN AS hv
    JOIN #HvSeed AS k ON k.MaHV = hv.MaHV;

    SET @us = DATEDIFF_BIG(MICROSECOND, @t0, SYSDATETIME());
    SELECT @lr1 = logical_reads, @cpu1 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    ROLLBACK TRANSACTION;
    INSERT INTO @Results (ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs)
    VALUES ('U4_HV_PTS', 'WRITE', 'UPDATE', 'HOI_VIEN', N'I6 (Hẹp, 0 INCLUDE)', N'Cộng điểm & chi tiêu KB7 (kỳ vọng +0 LR nhờ không INCLUDE)', @N, @lr1 - @lr0, @cpu1 - @cpu0, CAST(@us / 1000.0 AS DECIMAL(12,3)));

    -- 9. INSERT HOI_VIEN (pays I6 narrow maintenance)
    BEGIN TRANSACTION;
    SELECT @lr0 = logical_reads, @cpu0 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t0 = SYSDATETIME();

    INSERT INTO dbo.HOI_VIEN (MaHV, HoTen, SDT, NgaySinh, TrangThai, DiemHienCo, HangHoiVien, ChiTieu12Thang)
    SELECT
      'WP' + RIGHT('00000000' + CAST(rn AS VARCHAR(8)), 8),
      N'Write Probe ' + CAST(rn AS NVARCHAR(10)),
      '089' + RIGHT('0000000' + CAST(rn AS VARCHAR(7)), 7),
      CAST('1995-01-01' AS DATE),
      N'Đang hoạt động',
      0,
      'Silver',
      0
    FROM #HvSeed;

    SET @us = DATEDIFF_BIG(MICROSECOND, @t0, SYSDATETIME());
    SELECT @lr1 = logical_reads, @cpu1 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    ROLLBACK TRANSACTION;
    INSERT INTO @Results (ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs)
    VALUES ('C4_HV_INS', 'WRITE', 'INSERT', 'HOI_VIEN', N'I6 (SDT)', N'Đăng ký hội viên mới (thêm khóa SDT vào I6)', @N, @lr1 - @lr0, @cpu1 - @cpu0, CAST(@us / 1000.0 AS DECIMAL(12,3)));

    -- =====================================================================
    -- PART B: READ-GAIN ANCHORS (1 execution each, for Net Read vs Write ROI)
    -- =====================================================================

    SELECT @lr0 = logical_reads, @cpu0 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t0 = SYSDATETIME();
    SELECT @cnt = COUNT(*) FROM dbo.HOA_DON WHERE MaHV = @SampleHV AND TrangThai = N'Đã thanh toán';
    SET @us = DATEDIFF_BIG(MICROSECOND, @t0, SYSDATETIME());
    SELECT @lr1 = logical_reads, @cpu1 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    INSERT INTO @Results (ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs)
    VALUES ('R1_KB1_HD', 'READ', 'SELECT', 'HOA_DON', N'I1 (MaHV, TrangThai)', N'KB1: Kiểm tra hóa đơn đã thanh toán của 1 hội viên', 1, @lr1 - @lr0, @cpu1 - @cpu0, CAST(@us / 1000.0 AS DECIMAL(12,3)));

    SELECT @lr0 = logical_reads, @cpu0 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t0 = SYSDATETIME();
    SELECT @cnt = COUNT(*) FROM dbo.HOI_VIEN WHERE SDT = @SampleSDT;
    SET @us = DATEDIFF_BIG(MICROSECOND, @t0, SYSDATETIME());
    SELECT @lr1 = logical_reads, @cpu1 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    INSERT INTO @Results (ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs)
    VALUES ('R2_BL_TV1', 'READ', 'SELECT', 'HOI_VIEN', N'I6 (SDT)', N'BL-TV1: Tra cứu hội viên theo SĐT tại quầy', 1, @lr1 - @lr0, @cpu1 - @cpu0, CAST(@us / 1000.0 AS DECIMAL(12,3)));

    SELECT @lr0 = logical_reads, @cpu0 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t0 = SYSDATETIME();
    SELECT @cnt = COUNT(*) FROM (
      SELECT TOP (20) MaGD, Loai, SoDiem, ThoiDiem, MaHD
      FROM dbo.LICH_SU_DIEM
      WHERE MaHV = @SampleHV
      ORDER BY ThoiDiem DESC
    ) AS t;
    SET @us = DATEDIFF_BIG(MICROSECOND, @t0, SYSDATETIME());
    SELECT @lr1 = logical_reads, @cpu1 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    INSERT INTO @Results (ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs)
    VALUES ('R3_BL_TV5', 'READ', 'SELECT', 'LICH_SU_DIEM', N'I5 (MaHV, ThoiDiem)', N'BL-TV5: Lấy 20 giao dịch điểm gần nhất (không Sort)', 1, @lr1 - @lr0, @cpu1 - @cpu0, CAST(@us / 1000.0 AS DECIMAL(12,3)));

    SELECT @lr0 = logical_reads, @cpu0 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    SET @t0 = SYSDATETIME();
    SELECT @cnt = COUNT(*)
    FROM dbo.LICH_HEN_PT
    WHERE TrangThai = N'Đã hoàn thành'
      AND NgayGioTap >= CAST('2026-11-01T00:00:00' AS DATETIME2(0))
      AND NgayGioTap < CAST('2026-12-01T00:00:00' AS DATETIME2(0));
    SET @us = DATEDIFF_BIG(MICROSECOND, @t0, SYSDATETIME());
    SELECT @lr1 = logical_reads, @cpu1 = cpu_time FROM sys.dm_exec_requests WHERE session_id = @@SPID;
    INSERT INTO @Results (ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs)
    VALUES ('R4_KB43_PT', 'READ', 'SELECT', 'LICH_HEN_PT', N'I3 (Filtered)', N'KB4.1/4.3*: Quét buổi PT hoàn thành trong 1 tháng', 1, @lr1 - @lr0, @cpu1 - @cpu0, CAST(@us / 1000.0 AS DECIMAL(12,3)));

    SELECT ProbeKey, Category, OpType, TableName, IndexTarget, Description, RowCountOp, LogicalReads, CpuMs, ElapsedMs
    FROM @Results
    ORDER BY SortOrder;
  `;

  try {
    const baseRes = await execQuery('baseline', probeSql, [
      { name: 'BatchSize', type: sql.Int, value: batchSize },
    ]);
    const tunedRes = await execQuery('tuned', probeSql, [
      { name: 'BatchSize', type: sql.Int, value: batchSize },
    ]);

    const tunedMap = new Map(tunedRes.rows.map((r) => [r.ProbeKey, r]));
    const probes = baseRes.rows.map((b) => {
      const t = tunedMap.get(b.ProbeKey) || {};
      const baseLR = Number(b.LogicalReads || 0);
      const tunedLR = Number(t.LogicalReads || 0);
      const deltaLR = tunedLR - baseLR;
      const pctLR = baseLR > 0 ? Number(((deltaLR / baseLR) * 100).toFixed(1)) : 0;
      const rowCount = Number(b.RowCountOp || 1);
      const deltaPerRowLR = Number((deltaLR / rowCount).toFixed(2));
      const baseMs = Number(b.ElapsedMs || 0);
      const tunedMs = Number(t.ElapsedMs || 0);
      const deltaMs = Number((tunedMs - baseMs).toFixed(2));

      return {
        probeKey: b.ProbeKey,
        category: b.Category,
        opType: b.OpType,
        tableName: b.TableName,
        indexTarget: b.IndexTarget,
        description: b.Description,
        rowCount,
        baseline: { logicalReads: baseLR, cpuMs: Number(b.CpuMs || 0), elapsedMs: baseMs },
        tuned: { logicalReads: tunedLR, cpuMs: Number(t.CpuMs || 0), elapsedMs: tunedMs },
        delta: {
          logicalReads: deltaLR,
          pctLR,
          perRowLR: deltaPerRowLR,
          elapsedMs: deltaMs,
        },
      };
    });

    res.json({
      ok: true,
      batchSize,
      baselineDb: baseRes.database,
      tunedDb: tunedRes.database,
      writeProbes: probes.filter((p) => p.category === 'WRITE'),
      readProbes: probes.filter((p) => p.category === 'READ'),
    });
  } catch (err) {
    res.status(500).json({ ok: false, error: { message: err.message } });
  }
});

module.exports = router;
