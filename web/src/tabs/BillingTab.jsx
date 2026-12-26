import React from 'react';

export default function BillingTab({ mode }) {
  return (
    <div className="card">
      <h2>FL-22 — Bán lẻ, Hóa đơn & Hạng hội viên (Dung)</h2>
      <p className="sub">
        Chế độ DB hiện tại: <strong>{mode}</strong>. Ráp vào <code>api/src/routes/billing.js</code> và file này (<code>web/src/tabs/BillingTab.jsx</code>):
      </p>
      <ul style={{ fontSize: 13.5, color: '#cbd5e1' }}>
        <li>KB7 Thanh toán hóa đơn (<code>usp_ThanhToanHoaDon</code> — hiện điểm, tồn kho, hạng mới & thời gian Baseline vs Tuned <code>I4</code>).</li>
        <li>KB8 Hủy hóa đơn 7 ngày (<code>usp_HuyHoaDonDaThanhToan</code> — chặn gói đã dùng <code>51026</code> & hoàn nguyên tử).</li>
        <li>KB9 Xét hạng hằng đêm (<code>usp_XetHangHangDem</code> vs <code>usp_DoiSoatHangTuHoaDon</code>).</li>
      </ul>
    </div>
  );
}
