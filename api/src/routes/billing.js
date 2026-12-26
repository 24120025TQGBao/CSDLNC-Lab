const express = require('express');
const router = express.Router();

// TODO (FL-22 — Dung): Implement Retail, Billing & Tier routes using execProc from ../db
//   POST /api/billing/thanh-toan -> dbo.usp_ThanhToanHoaDon (KB7)
//   POST /api/billing/huy-hd     -> dbo.usp_HuyHoaDonDaThanhToan (KB8)
//   POST /api/billing/xet-hang   -> dbo.usp_XetHangHangDem / usp_DoiSoatHangTuHoaDon (KB9)

router.all('*', (_req, res) => {
  res.status(501).json({ ok: false, error: { message: 'FL-22 (Bán lẻ, Hóa đơn & Hạng) chưa được cài đặt.' } });
});

module.exports = router;
