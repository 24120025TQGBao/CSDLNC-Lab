const express = require('express');
const { sql, getPool, execProc, execQuery } = require('../db');

const router = express.Router();

const MODES = ['baseline', 'tuned'];
const HD_DO_KB7 = 'HD99220006';
const SO_LAN_DO = 5;

// Các tình huống bấm sẵn, dữ liệu do POST /reset-fixture tạo ra (HD9922*, HV9922*).
const KICH_BAN = [
  { maHD: 'HD99220001', kb: 'KB7', nhan: 'Sản phẩm + gói, lên hạng Gold', kyVong: 'Thành công' },
  { maHD: 'HD99220002', kb: 'KB7', nhan: 'Hạng Gold giảm 5%, dùng điểm', kyVong: 'Thành công', diemDung: 100 },
  { maHD: 'HD99220003', kb: 'KB7', nhan: 'Khách vãng lai mua sản phẩm', kyVong: 'Thành công' },
  { maHD: 'HD99220004', kb: 'KB7', nhan: 'Không đủ tồn kho', kyVong: 'Lỗi 51008' },
  { maHD: 'HD99220005', kb: 'KB7', nhan: 'Hội viên bị khóa mua gói', kyVong: 'Lỗi 51012' },
  { maHD: 'HD99220011', kb: 'KB8', nhan: 'Gói chưa dùng, có dùng điểm', kyVong: 'Hủy được' },
  { maHD: 'HD99220012', kb: 'KB8', nhan: 'Gói đã check-in', kyVong: 'Lỗi 51026' },
  { maHD: 'HD99220013', kb: 'KB8', nhan: 'Đúng 7 ngày 0 giây', kyVong: 'Hủy được' },
  { maHD: 'HD99220014', kb: 'KB8', nhan: 'Quá 7 ngày 1 giây', kyVong: 'Lỗi 51024' },
];

// Giờ trên màn hình là giờ Việt Nam ghi thẳng vào DATETIME2. Gắn 'Z' để driver mssql
// (useUTC) không dịch múi giờ theo máy chạy API.
function toSqlTime(value) {
  if (!value) return null;
  const d = new Date(`${String(value).replace(' ', 'T').replace(/(\.\d+)?Z$/, '')}Z`);
  if (Number.isNaN(d.getTime())) throw badRequest('Thời điểm không hợp lệ, cần dạng 2026-12-12T10:00:00.');
  return d;
}

function badRequest(message) {
  return Object.assign(new Error(message), { status: 400 });
}

function pickMode(value) {
  return MODES.includes(value) ? value : 'tuned';
}

function handle(fn) {
  return async (req, res) => {
    try {
      await fn(req, res);
    } catch (err) {
      res.status(err.status || 500).json({ ok: false, error: { number: err.number || null, message: err.message } });
    }
  };
}

function tomTat(times) {
  const sorted = [...times].sort((a, b) => a - b);
  return {
    trungVi: sorted[Math.floor(sorted.length / 2)],
    min: sorted[0],
    max: sorted[sorted.length - 1],
    soLan: sorted.length,
  };
}

async function doThoiGian(fn) {
  const start = process.hrtime.bigint();
  await fn();
  return Number((Number(process.hrtime.bigint() - start) / 1e6).toFixed(2));
}

// Đo một thủ tục có ghi: chạy thật trong giao dịch rồi ROLLBACK, chỉ tính thời gian EXEC.
async function doTrongRollback(mode, procName, inputs) {
  const { pool } = await getPool(mode);
  const tx = new sql.Transaction(pool);
  await tx.begin();
  try {
    const request = new sql.Request(tx);
    inputs.forEach((p) => request.input(p.name, p.type, p.value));
    return await doThoiGian(() => request.execute(procName));
  } finally {
    await tx.rollback().catch(() => {});
  }
}

// Ảnh chụp mọi dữ liệu mà KB7/KB8 chạm tới, dùng để so trước và sau.
async function chupTrangThai(mode, maHD, ngay) {
  const r = await execQuery(
    mode,
    `
    SELECT h.MaHD, h.MaCN, h.MaNVLap, h.MaHV, h.NgayLap, h.TrangThai, h.HinhThucThanhToan,
           h.NgayThanhToan, h.NgayHuy, h.TongTien, h.GiamGia,
           v.HoTen, v.SDT, v.HangHoiVien, v.DiemHienCo, v.ChiTieu12Thang, v.TrangThai AS TrangThaiHV
    FROM dbo.HOA_DON AS h LEFT JOIN dbo.HOI_VIEN AS v ON v.MaHV = h.MaHV
    WHERE h.MaHD = @MaHD;

    SELECT d.MaDong, d.LoaiDong, COALESCE(d.MaSP, d.MaGoi) AS Ma, COALESCE(s.TenSP, g.TenGoi) AS Ten,
           d.SoLuong, d.DonGiaChot, d.GiamGiaDong
    FROM dbo.CHI_TIET_HOA_DON AS d
    LEFT JOIN dbo.SAN_PHAM AS s ON s.MaSP = d.MaSP
    LEFT JOIN dbo.GOI_DICH_VU AS g ON g.MaGoi = d.MaGoi
    WHERE d.MaHD = @MaHD ORDER BY d.MaDong;

    SELECT t.MaSP, s.TenSP, t.SoLuongTon
    FROM dbo.HOA_DON AS h
    JOIN dbo.TON_KHO AS t ON t.MaCN = h.MaCN
    JOIN dbo.SAN_PHAM AS s ON s.MaSP = t.MaSP
    WHERE h.MaHD = @MaHD
      AND EXISTS (SELECT 1 FROM dbo.CHI_TIET_HOA_DON AS d WHERE d.MaHD = h.MaHD AND d.MaSP = t.MaSP)
    ORDER BY t.MaSP;

    SELECT p.MaGoiDaMua, p.MaGoi, g.TenGoi, p.TrangThai, p.NgayKichHoat, p.SoBuoiConLai
    FROM dbo.GOI_DA_MUA AS p JOIN dbo.GOI_DICH_VU AS g ON g.MaGoi = p.MaGoi
    WHERE p.MaHD = @MaHD ORDER BY p.MaGoiDaMua;

    SELECT MaGD, Loai, SoDiem, ThoiDiem, MaYeuCau
    FROM dbo.LICH_SU_DIEM WHERE MaHD = @MaHD ORDER BY MaGD;

    SELECT t.Ngay, t.DoanhThuSP + t.DoanhThuGoi AS DoanhThu, t.SoHoaDon
    FROM dbo.HOA_DON AS h JOIN dbo.TH_DOANH_THU_NGAY AS t ON t.MaCN = h.MaCN
    WHERE h.MaHD = @MaHD AND t.Ngay = @Ngay;
    `,
    [
      { name: 'MaHD', type: sql.Char(10), value: maHD },
      { name: 'Ngay', type: sql.Date, value: ngay || new Date() },
    ]
  );
  const [hoaDon, dong, tonKho, goi, diem, doanhThu] = r.recordsets;
  return { hoaDon: hoaDon[0] || null, dong, tonKho, goi, diem, doanhThu: doanhThu[0] || null };
}

function thamSoThanhToan({ maHD, hinhThuc, diemDung, thoiDiem }) {
  const diem = Number(diemDung || 0);
  if (!Number.isInteger(diem) || Math.abs(diem) > 2147483647) throw badRequest('Số điểm dùng phải là số nguyên.');
  return [
    { name: 'MaHD', type: sql.Char(10), value: maHD },
    { name: 'HinhThucThanhToan', type: sql.NVarChar(20), value: hinhThuc },
    { name: 'DiemDung', type: sql.Int, value: diem },
    { name: 'ThoiDiem', type: sql.DateTime2(0), value: toSqlTime(thoiDiem) },
  ];
}

function docMaHD(value) {
  const maHD = String(value || '').trim().toUpperCase();
  if (!maHD) throw badRequest('Chưa chọn hóa đơn.');
  if (maHD.length > 10) throw badRequest('Mã hóa đơn tối đa 10 ký tự.');
  return maHD;
}

// GET /api/billing/overview?mode=&clock= : tình huống demo, hóa đơn chờ, hóa đơn còn hạn hủy, quản lý
router.get('/overview', handle(async (req, res) => {
  const mode = pickMode(req.query.mode);
  const clock = toSqlTime(req.query.clock || '2026-12-12T10:00:00');
  const r = await execQuery(
    mode,
    `
    SELECT MaHD, TrangThai FROM dbo.HOA_DON WHERE MaHD LIKE 'HD9922%';

    SELECT TOP (15) h.MaHD, h.MaCN, h.NgayLap, h.MaHV, v.HoTen, v.HangHoiVien,
           (SELECT SUM(CAST(d.SoLuong AS BIGINT) * d.DonGiaChot) FROM dbo.CHI_TIET_HOA_DON AS d WHERE d.MaHD = h.MaHD) AS TongTien
    FROM dbo.HOA_DON AS h LEFT JOIN dbo.HOI_VIEN AS v ON v.MaHV = h.MaHV
    WHERE h.TrangThai = N'Chờ thanh toán' AND h.NgayLap <= @Now AND h.MaHD NOT LIKE 'HD9922%'
    ORDER BY h.NgayLap DESC, h.MaHD DESC;

    SELECT TOP (15) h.MaHD, h.MaCN, h.NgayThanhToan, h.MaHV, v.HoTen, v.HangHoiVien, h.TongTien - h.GiamGia AS TongTien
    FROM dbo.HOA_DON AS h LEFT JOIN dbo.HOI_VIEN AS v ON v.MaHV = h.MaHV
    WHERE h.TrangThai = N'Đã thanh toán' AND h.NgayThanhToan <= @Now
      AND h.NgayThanhToan >= DATEADD(day, -7, @Now) AND h.MaHD NOT LIKE 'HD99%'
    ORDER BY h.NgayThanhToan DESC, h.MaHD DESC;

    SELECT MaNV, HoTen, ChucVu, ChiNhanhHienTai AS MaCN FROM dbo.NHAN_VIEN
    WHERE ChucVu = N'Quản lý chi nhánh' AND TrangThaiLamViec = N'Đang làm'
    ORDER BY ChiNhanhHienTai, MaNV;
    `,
    [{ name: 'Now', type: sql.DateTime2(0), value: clock }]
  );
  const [demo, cho, coTheHuy, quanLy] = r.recordsets;
  const trangThai = new Map(demo.map((d) => [d.MaHD.trim(), d.TrangThai]));
  res.json({
    ok: true,
    mode,
    database: r.database,
    coFixture: demo.length > 0,
    kichBan: KICH_BAN.map((k) => ({ ...k, trangThai: trangThai.get(k.maHD) || null })),
    cho,
    coTheHuy,
    quanLy,
  });
}));

// GET /api/billing/hoa-don/:maHD?mode=&clock=
router.get('/hoa-don/:maHD', handle(async (req, res) => {
  const mode = pickMode(req.query.mode);
  const anh = await chupTrangThai(mode, docMaHD(req.params.maHD), toSqlTime(req.query.clock));
  if (!anh.hoaDon) return res.status(404).json({ ok: false, error: { message: 'Không tìm thấy hóa đơn.' } });
  res.json({ ok: true, mode, ...anh });
}));

// POST /api/billing/thanh-toan : KB7. dongThoi = true gửi 2 yêu cầu giống nhau cùng lúc (callback lặp).
router.post('/thanh-toan', handle(async (req, res) => {
  const body = req.body || {};
  const mode = pickMode(body.mode);
  const maHD = docMaHD(body.maHD);
  const thamSo = thamSoThanhToan({ ...body, maHD });
  const ngay = toSqlTime(body.thoiDiem);

  const truoc = await chupTrangThai(mode, maHD, ngay);
  const lanGoi = await Promise.all(
    Array.from({ length: body.dongThoi ? 2 : 1 }, () => execProc(mode, 'dbo.usp_ThanhToanHoaDon', thamSo))
  );
  const sau = await chupTrangThai(mode, maHD, ngay);
  const chinh = lanGoi.find((r) => r.ok && r.returnValue === 0) || lanGoi[0];
  res.status(chinh.ok ? 200 : 400).json({ ...chinh, daXuLyTruoc: chinh.returnValue === 1, lanGoi, truoc, sau });
}));

// POST /api/billing/huy-hd : KB8
router.post('/huy-hd', handle(async (req, res) => {
  const { maHD: ma, maNVQuanLy, thoiDiem, mode: m } = req.body || {};
  const mode = pickMode(m);
  const maHD = docMaHD(ma);
  const ngay = toSqlTime(thoiDiem);

  const truoc = await chupTrangThai(mode, maHD, ngay);
  const kq = await execProc(mode, 'dbo.usp_HuyHoaDonDaThanhToan', [
    { name: 'MaHD', type: sql.Char(10), value: maHD },
    { name: 'MaNVQuanLy', type: sql.Char(7), value: maNVQuanLy || null },
    { name: 'ThoiDiem', type: sql.DateTime2(0), value: ngay },
  ]);
  const sau = await chupTrangThai(mode, maHD, ngay);
  res.status(kq.ok ? 200 : 400).json({ ...kq, truoc, sau });
}));

// POST /api/billing/compare-kb7 : cùng một hóa đơn, chạy xen kẽ trên 2 DB, luôn ROLLBACK
router.post('/compare-kb7', handle(async (req, res) => {
  const thamSo = thamSoThanhToan({ maHD: HD_DO_KB7, hinhThuc: 'Thẻ', diemDung: 0, thoiDiem: req.body?.thoiDiem });
  for (const mode of MODES) {
    const r = await execQuery(mode, 'SELECT TrangThai FROM dbo.HOA_DON WHERE MaHD = @MaHD;', [thamSo[0]]);
    if (r.rows[0]?.TrangThai !== 'Chờ thanh toán') {
      throw badRequest(`${r.database} chưa có hóa đơn đo ${HD_DO_KB7}. Bấm "Tạo lại dữ liệu demo" rồi đo lại.`);
    }
  }
  const lan = { baseline: [], tuned: [] };
  for (let i = 0; i <= SO_LAN_DO; i += 1) {
    for (const mode of MODES) {
      const ms = await doTrongRollback(mode, 'dbo.usp_ThanhToanHoaDon', thamSo);
      if (i > 0) lan[mode].push(ms);
    }
  }
  res.json({ ok: true, maHD: HD_DO_KB7, baseline: tomTat(lan.baseline), tuned: tomTat(lan.tuned) });
}));

const SQL_HOI_VIEN_DEMO = `
  SELECT MaHV, HoTen, HangHoiVien, ChiTieu12Thang FROM dbo.HOI_VIEN WHERE MaHV LIKE 'HV9922%' ORDER BY MaHV;`;

// POST /api/billing/xet-hang : KB9 chạy thật, có lưu kết quả
router.post('/xet-hang', handle(async (req, res) => {
  const mode = pickMode(req.body?.mode);
  const truoc = await execQuery(mode, SQL_HOI_VIEN_DEMO);
  const kq = await execProc(mode, 'dbo.usp_XetHangHangDem', [
    { name: 'Ngay', type: sql.Date, value: toSqlTime(req.body?.thoiDiem) },
    { name: 'ChoKhoaMs', type: sql.Int, value: 10000 },
  ]);
  const sau = await execQuery(mode, SQL_HOI_VIEN_DEMO);
  const sauById = new Map((sau.rows || []).map((r) => [r.MaHV.trim(), r]));
  const hoiVienDemo = truoc.rows.map((t) => {
    const s = sauById.get(t.MaHV.trim());
    return {
      MaHV: t.MaHV,
      HoTen: t.HoTen,
      HangCu: t.HangHoiVien,
      HangMoi: s ? s.HangHoiVien : t.HangHoiVien,
      ChiTieu: s ? s.ChiTieu12Thang : t.ChiTieu12Thang,
    };
  });
  res.status(kq.ok ? 200 : 400).json({ ...kq, hoiVienDemo });
}));

// POST /api/billing/doi-soat-hang : đối chiếu hạng đang lưu với hóa đơn gốc, chỉ đọc
router.post('/doi-soat-hang', handle(async (req, res) => {
  const kq = await execProc(pickMode(req.body?.mode), 'dbo.usp_DoiSoatHangTuHoaDon', [
    { name: 'Ngay', type: sql.Date, value: toSqlTime(req.body?.thoiDiem) },
  ]);
  res.status(kq.ok ? 200 : 400).json({
    ...kq,
    soLech: kq.recordsets?.[0]?.[0]?.SoHoiVienLech ?? null,
    lech: kq.recordsets?.[1] || [],
  });
}));

const SQL_TU_TONG_HOP = `
  SELECT COUNT(*) AS SoHoiVien, SUM(x.ChiTieu) AS TongChiTieu
  FROM (SELECT MaHV, SUM(TongChiTieuHopLe) AS ChiTieu FROM dbo.TH_CHI_TIEU_NGAY
        WHERE Ngay > DATEADD(month, -12, @D) AND Ngay <= @D AND MaHV NOT LIKE 'HV9999%'
        GROUP BY MaHV HAVING SUM(TongChiTieuHopLe) > 0) AS x;`;
const SQL_TU_HOA_DON = `
  SELECT COUNT(*) AS SoHoiVien, SUM(x.ChiTieu) AS TongChiTieu
  FROM (SELECT MaHV, SUM(TongTien - GiamGia) AS ChiTieu FROM dbo.HOA_DON
        WHERE TrangThai = N'Đã thanh toán' AND MaHV NOT LIKE 'HV9999%'
          AND NgayThanhToan >= DATEADD(day, 1, DATEADD(month, -12, @D))
          AND NgayThanhToan < DATEADD(day, 1, @D)
        GROUP BY MaHV HAVING SUM(TongTien - GiamGia) > 0) AS x;`;

// HV9999* là dữ liệu thử của FL-08, chèn thẳng hóa đơn không qua KB7 nên không có trong bảng tổng hợp.
// POST /api/billing/compare-kb9 : đo cả thủ tục và riêng bước cộng chi tiêu 12 tháng
router.post('/compare-kb9', handle(async (req, res) => {
  const mode = pickMode(req.body?.mode);
  const ngay = toSqlTime(req.body?.thoiDiem || '2026-12-12T00:00:00');
  const D = [{ name: 'D', type: sql.Date, value: ngay }];
  const lan = { thuTucTongHop: [], thuTucHoaDon: [], congTongHop: [], congHoaDon: [] };
  let database;
  let tongHop;
  let hoaDon;

  for (let i = 0; i <= SO_LAN_DO; i += 1) {
    const a = await doTrongRollback(mode, 'dbo.usp_XetHangHangDem', [
      { name: 'Ngay', type: sql.Date, value: ngay },
      { name: 'ChoKhoaMs', type: sql.Int, value: 10000 },
    ]);
    const b = await execProc(mode, 'dbo.usp_DoiSoatHangTuHoaDon', [{ name: 'Ngay', type: sql.Date, value: ngay }]);
    if (!b.ok) throw Object.assign(new Error(b.error.message), { number: b.error.number });
    tongHop = await execQuery(mode, SQL_TU_TONG_HOP, D);
    hoaDon = await execQuery(mode, SQL_TU_HOA_DON, D);
    database = b.database;
    if (i > 0) {
      lan.thuTucTongHop.push(a);
      lan.thuTucHoaDon.push(b.elapsedMs);
      lan.congTongHop.push(tongHop.elapsedMs);
      lan.congHoaDon.push(hoaDon.elapsedMs);
    }
  }
  const [t, h] = [tongHop.rows[0], hoaDon.rows[0]];
  res.json({
    ok: true,
    mode,
    database,
    ...Object.fromEntries(Object.entries(lan).map(([k, v]) => [k, tomTat(v)])),
    khop: t.SoHoiVien === h.SoHoiVien && t.TongChiTieu === h.TongChiTieu,
    soHoiVien: t.SoHoiVien,
  });
}));

async function doTraCuuHaiDb(sqlText, inputs) {
  const kq = {};
  for (const mode of MODES) {
    const lan = [];
    let r;
    for (let i = 0; i <= SO_LAN_DO; i += 1) {
      r = await execQuery(mode, sqlText, inputs);
      if (i > 0) lan.push(r.elapsedMs);
    }
    kq[mode] = { database: r.database, rows: r.rows, ...tomTat(lan) };
  }
  return kq;
}

// GET /api/billing/tra-sdt?sdt= : BL-TV1
router.get('/tra-sdt', handle(async (req, res) => {
  const sdt = String(req.query.sdt || '').replace(/[\s.-]/g, '');
  if (!sdt) throw badRequest('Nhập số điện thoại cần tìm.');
  if (sdt.length > 12) throw badRequest('Số điện thoại tối đa 12 ký tự.');
  const kq = await doTraCuuHaiDb(
    'SELECT MaHV, HoTen, HangHoiVien, DiemHienCo FROM dbo.HOI_VIEN WHERE SDT = @SDT;',
    [{ name: 'SDT', type: sql.VarChar(12), value: sdt }]
  );
  res.json({ ok: true, ...kq });
}));

// GET /api/billing/lich-su-diem?maHV= : BL-TV5
router.get('/lich-su-diem', handle(async (req, res) => {
  const maHV = String(req.query.maHV || '').trim().toUpperCase();
  if (!maHV) throw badRequest('Nhập mã hội viên.');
  if (maHV.length > 10) throw badRequest('Mã hội viên tối đa 10 ký tự.');
  const kq = await doTraCuuHaiDb(
    `SELECT TOP (20) ThoiDiem, Loai, SoDiem, MaHD FROM dbo.LICH_SU_DIEM
     WHERE MaHV = @MaHV ORDER BY ThoiDiem DESC;`,
    [{ name: 'MaHV', type: sql.Char(10), value: maHV }]
  );
  res.json({ ok: true, maHV, ...kq });
}));

// Tạo lại dữ liệu demo. Gỡ đúng phần tồn kho và doanh thu mà hóa đơn demo đã cộng/trừ, rồi
// dựng lại bằng chính KB7 và KB1 để hạng, điểm, bảng tổng hợp luôn khớp hóa đơn.
// Hóa đơn nền HD9922002* chỉ tạo một lần: mỗi gói bị xóa khiến FK quét cả bảng CHECK_IN.
const SQL_RESET = `
SET NOCOUNT ON;
SET XACT_ABORT ON;
BEGIN TRANSACTION;

SELECT h.MaHD, h.MaCN, h.TrangThai, CONVERT(date, h.NgayThanhToan) AS NgayTT, CONVERT(date, h.NgayHuy) AS NgayHuy,
       d.LoaiDong, d.MaSP, d.SoLuong, CAST(d.SoLuong AS BIGINT) * d.DonGiaChot - d.GiamGiaDong AS Tien
INTO #Cu
FROM dbo.HOA_DON AS h WITH (UPDLOCK, HOLDLOCK)
JOIN dbo.CHI_TIET_HOA_DON AS d ON d.MaHD = h.MaHD
WHERE h.MaHD LIKE 'HD992200[01]%' AND h.NgayThanhToan IS NOT NULL;

UPDATE t SET SoLuongTon += x.SL
FROM dbo.TON_KHO AS t
JOIN (SELECT MaCN, MaSP, SUM(SoLuong) AS SL FROM #Cu
      WHERE MaSP IS NOT NULL AND TrangThai = N'Đã thanh toán' GROUP BY MaCN, MaSP) AS x
  ON x.MaCN = t.MaCN AND x.MaSP = t.MaSP;

UPDATE t SET DoanhThuSP -= x.SP, DoanhThuGoi -= x.Goi, SoHoaDon -= x.SoHD
FROM dbo.TH_DOANH_THU_NGAY AS t
JOIN (SELECT Ngay, MaCN, SUM(CASE WHEN LoaiDong = 'SP' THEN Dau * Tien ELSE 0 END) AS SP,
             SUM(CASE WHEN LoaiDong = 'GOI' THEN Dau * Tien ELSE 0 END) AS Goi,
             COUNT(DISTINCT CASE WHEN Dau = 1 THEN MaHD END) - COUNT(DISTINCT CASE WHEN Dau = -1 THEN MaHD END) AS SoHD
      FROM (SELECT NgayTT AS Ngay, MaCN, MaHD, LoaiDong, Tien, 1 AS Dau FROM #Cu
            UNION ALL
            SELECT NgayHuy, MaCN, MaHD, LoaiDong, Tien, -1 FROM #Cu WHERE NgayHuy IS NOT NULL) AS s
      GROUP BY Ngay, MaCN) AS x
  ON x.Ngay = t.Ngay AND x.MaCN = t.MaCN;
DELETE FROM dbo.TH_DOANH_THU_NGAY
WHERE Ngay > '2026-12-11' AND DoanhThuSP = 0 AND DoanhThuGoi = 0 AND SoHoaDon = 0;

DELETE FROM dbo.CHECK_IN WHERE ThoiGianVao >= '2026-12-01' AND MaHV LIKE 'HV9922%';
DELETE FROM dbo.GOI_DA_MUA WHERE MaHD LIKE 'HD992200[01]%';
DELETE FROM dbo.LICH_SU_DIEM WHERE MaHV LIKE 'HV9922%' AND MaHD LIKE 'HD992200[01]%';
DELETE FROM dbo.TH_CHI_TIEU_NGAY WHERE MaHV LIKE 'HV9922%' AND Ngay > '2026-11-20';
DELETE FROM dbo.CHI_TIET_HOA_DON WHERE MaHD LIKE 'HD992200[01]%';
DELETE FROM dbo.HOA_DON WHERE MaHD LIKE 'HD992200[01]%';

DECLARE @HV TABLE (MaHV CHAR(10), HoTen NVARCHAR(100), SDT VARCHAR(12));
INSERT @HV VALUES
  ('HV99220001', N'Nguyễn Minh Khoa', '0909922001'), ('HV99220002', N'Trần Thu Hà', '0909922002'),
  ('HV99220003', N'Lê Quốc Bảo', '0909922003'),      ('HV99220004', N'Phạm Ngọc Anh', '0909922004'),
  ('HV99220005', N'Đỗ Hoàng Long', '0909922005'),    ('HV99220006', N'Vũ Thanh Mai', '0909922006');
UPDATE h SET TrangThai = N'Đang hoạt động', DiemHienCo = n.Diem, ChiTieu12Thang = n.ChiTieu,
             HangHoiVien = CASE WHEN n.ChiTieu >= 50000000 THEN 'Platinum' WHEN n.ChiTieu >= 20000000 THEN 'Gold' ELSE 'Silver' END
FROM dbo.HOI_VIEN AS h
JOIN @HV AS x ON x.MaHV = h.MaHV
CROSS APPLY (SELECT COALESCE((SELECT SUM(SoDiem) FROM dbo.LICH_SU_DIEM AS d WHERE d.MaHV = h.MaHV), 0) AS Diem,
                    COALESCE((SELECT SUM(TongChiTieuHopLe) FROM dbo.TH_CHI_TIEU_NGAY AS t WHERE t.MaHV = h.MaHV), 0) AS ChiTieu) AS n;
INSERT dbo.HOI_VIEN (MaHV, HoTen, SDT, NgaySinh, NgayDangKy)
SELECT MaHV, HoTen, SDT, '1998-05-20', '2026-11-01' FROM @HV AS x
WHERE NOT EXISTS (SELECT 1 FROM dbo.HOI_VIEN AS h WHERE h.MaHV = x.MaHV);

DECLARE @MaNV CHAR(7) = (SELECT TOP (1) MaNV FROM dbo.NHAN_VIEN
                         WHERE ChiNhanhHienTai = 'CN01' AND TrangThaiLamViec = N'Đang làm'
                         ORDER BY CASE WHEN ChucVu = N'Lễ tân' THEN 0 ELSE 1 END, MaNV);
DECLARE @HD TABLE (MaHD CHAR(10) PRIMARY KEY, MaHV CHAR(10), NgayLap DATETIME2(0), ThanhToanLuc DATETIME2(0), DiemDung INT);
INSERT @HD VALUES
  ('HD99220021', 'HV99220001', '2026-11-20T09:00:00', '2026-11-20T09:05:00', 0),
  ('HD99220022', 'HV99220002', '2026-11-20T09:00:00', '2026-11-20T09:10:00', 0),
  ('HD99220024', 'HV99220004', '2026-11-20T09:00:00', '2026-11-20T09:15:00', 0),
  ('HD99220014', 'HV99220006', '2026-12-05T09:30:00', '2026-12-05T09:59:59', 0),
  ('HD99220013', 'HV99220006', '2026-12-05T09:30:00', '2026-12-05T10:00:00', 0),
  ('HD99220012', 'HV99220005', '2026-12-09T09:00:00', '2026-12-09T09:05:00', 0),
  ('HD99220011', 'HV99220004', '2026-12-10T09:00:00', '2026-12-10T09:05:00', 50),
  ('HD99220001', 'HV99220001', '2026-12-12T08:00:00', NULL, 0),
  ('HD99220002', 'HV99220002', '2026-12-12T08:00:00', NULL, 0),
  ('HD99220003', NULL,         '2026-12-12T08:00:00', NULL, 0),
  ('HD99220004', 'HV99220002', '2026-12-12T08:00:00', NULL, 0),
  ('HD99220005', 'HV99220003', '2026-12-12T08:00:00', NULL, 0),
  ('HD99220006', 'HV99220005', '2026-12-12T08:00:00', NULL, 0);
DELETE x FROM @HD AS x WHERE EXISTS (SELECT 1 FROM dbo.HOA_DON AS h WHERE h.MaHD = x.MaHD);
DECLARE @CT TABLE (MaHD CHAR(10), MaDong SMALLINT, MaSP CHAR(7), MaGoi VARCHAR(10), SoLuong SMALLINT);
INSERT @CT VALUES
  ('HD99220021', 1, NULL, 'PT6', 1),        ('HD99220021', 2, NULL, 'GYM12', 1),
  ('HD99220022', 1, NULL, 'PT6', 1),        ('HD99220022', 2, NULL, 'GYM12', 1), ('HD99220022', 3, NULL, 'SPA3', 1),
  ('HD99220024', 1, NULL, 'PT6', 1),        ('HD99220024', 2, NULL, 'GYM12', 1),
  ('HD99220014', 1, 'SP00003', NULL, 1),    ('HD99220013', 1, 'SP00002', NULL, 2),
  ('HD99220012', 1, NULL, 'GYM12', 1),
  ('HD99220011', 1, 'SP00002', NULL, 2),    ('HD99220011', 2, NULL, 'YOGA6', 1),
  ('HD99220001', 1, 'SP00001', NULL, 1),    ('HD99220001', 2, NULL, 'GROUPX3', 1),
  ('HD99220002', 1, 'SP00001', NULL, 2),    ('HD99220002', 2, 'SP00003', NULL, 1),
  ('HD99220003', 1, 'SP00002', NULL, 1),    ('HD99220003', 2, 'SP00004', NULL, 2),
  ('HD99220004', 1, 'SP00002', NULL, 1),    ('HD99220004', 2, 'SP00005', NULL, 500),
  ('HD99220005', 1, NULL, 'GYM12', 1),
  ('HD99220006', 1, 'SP00001', NULL, 1),    ('HD99220006', 2, NULL, 'GROUPX3', 1);

INSERT dbo.HOA_DON (MaHD, MaCN, MaNVLap, MaHV, NgayLap, TongTien)
SELECT h.MaHD, 'CN01', @MaNV, h.MaHV, h.NgayLap,
       (SELECT SUM(CAST(c.SoLuong AS BIGINT) * COALESCE(s.GiaBan, g.GiaTien))
        FROM @CT AS c LEFT JOIN dbo.SAN_PHAM AS s ON s.MaSP = c.MaSP LEFT JOIN dbo.GOI_DICH_VU AS g ON g.MaGoi = c.MaGoi
        WHERE c.MaHD = h.MaHD)
FROM @HD AS h;
INSERT dbo.CHI_TIET_HOA_DON (MaHD, MaDong, LoaiDong, MaSP, MaGoi, DonGiaChot, SoLuong)
SELECT c.MaHD, c.MaDong, CASE WHEN c.MaSP IS NULL THEN 'GOI' ELSE 'SP' END, c.MaSP, c.MaGoi,
       COALESCE(s.GiaBan, g.GiaTien), c.SoLuong
FROM @CT AS c JOIN @HD AS h ON h.MaHD = c.MaHD
LEFT JOIN dbo.SAN_PHAM AS s ON s.MaSP = c.MaSP LEFT JOIN dbo.GOI_DICH_VU AS g ON g.MaGoi = c.MaGoi;

DECLARE @MaHD CHAR(10), @Luc DATETIME2(0) = '2000-01-01', @Diem INT;
WHILE 1 = 1
BEGIN
    SELECT TOP (1) @MaHD = MaHD, @Luc = ThanhToanLuc, @Diem = DiemDung
    FROM @HD WHERE ThanhToanLuc > @Luc ORDER BY ThanhToanLuc;
    IF @@ROWCOUNT = 0 BREAK;
    EXEC dbo.usp_ThanhToanHoaDon @MaHD = @MaHD, @HinhThucThanhToan = N'Thẻ', @DiemDung = @Diem,
                                 @ThoiDiem = @Luc, @TraKetQua = 0;
END;

UPDATE dbo.HOI_VIEN SET TrangThai = N'Bị khóa' WHERE MaHV = 'HV99220003';

DECLARE @Cong CHAR(6) = (SELECT TOP (1) MaThietBi FROM dbo.CONG_QUET WHERE MaCN = 'CN01' AND MaDV = 'GYM' ORDER BY MaThietBi);
EXEC dbo.usp_CheckIn_VaoCong @MaHV = 'HV99220005', @MaCN = 'CN01', @MaThietBi = @Cong, @ThoiGianVao = '2026-12-10T08:00:00';
EXEC dbo.usp_CheckIn_CheckOut @MaHV = 'HV99220005', @ThoiGianRa = '2026-12-10T09:30:00';

COMMIT TRANSACTION;
`;

// POST /api/billing/reset-fixture : tạo lại dữ liệu demo trên cả 2 DB
router.post('/reset-fixture', handle(async (_req, res) => {
  const kq = await Promise.all(MODES.map((mode) => execQuery(mode, SQL_RESET)));
  res.json({ ok: true, message: `Đã tạo lại dữ liệu demo bán lẻ trên ${kq.map((r) => r.database).join(' và ')}.` });
}));

module.exports = router;
