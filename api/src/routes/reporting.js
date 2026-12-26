const express = require('express');
const router = express.Router();

// TODO (FL-23 — Đăng): Implement Branch & Reporting routes using execProc from ../db
//   GET  /api/reporting/lap-day    -> dbo.usp_BaoCao_LapDayTheoGio (KB5)
//   GET  /api/reporting/doanh-thu  -> dbo.usp_BaoCao_DoanhThuNgay (KB6 SUMMARY/SOURCE)
//   POST /api/reporting/doi-soat   -> dbo.usp_DoiSoat_DoanhThuNgay (KB6 repair)
//   POST /api/reporting/chi-nhanh  -> dbo.usp_ChiNhanh_TaoMoi / CapNhatThongTinVaDichVu (FL-07)

router.all('*', (_req, res) => {
  res.status(501).json({ ok: false, error: { message: 'FL-23 (Chi nhánh & Báo cáo) chưa được cài đặt.' } });
});

module.exports = router;
