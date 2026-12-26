const express = require('express');
const router = express.Router();

// TODO (FL-21 — Thư): Implement PT & HR routes using execProc from ../db
//   POST /api/pt/dat-lich        -> dbo.usp_LichHenPT_DatLich (KB3.1)
//   POST /api/pt/race-overbook   -> 2 concurrent KB3.1 calls (FL-09)
//   POST /api/pt/chuyen-tt       -> dbo.usp_LichHenPT_ChuyenTrangThai (KB3.2)
//   GET  /api/pt/hoa-hong        -> dbo.usp_PT_TinhHoaHongThang (KB4.1)
//   POST /api/pt/dieu-chuyen     -> dbo.usp_NhanVien_DieuChuyenChiNhanh (KB4.2)

router.all('*', (_req, res) => {
  res.status(501).json({ ok: false, error: { message: 'FL-21 (PT & Nhân sự) chưa được cài đặt.' } });
});

module.exports = router;
