import React from 'react';

export default function PtTab({ mode }) {
  return (
    <div className="card">
      <h2>FL-21 — Lịch hẹn PT & Nhân sự (Thư)</h2>
      <p className="sub">
        Chế độ DB hiện tại: <strong>{mode}</strong>. Ráp vào <code>api/src/routes/pt.js</code> và file này (<code>web/src/tabs/PtTab.jsx</code>):
      </p>
      <ul style={{ fontSize: 13.5, color: '#cbd5e1' }}>
        <li>KB3.1 Đặt lịch PT (<code>usp_LichHenPT_DatLich</code>) + nút gửi 2 request song song demo chống double-booking (FL-09).</li>
        <li>KB3.2 Hoàn thành / Hủy lịch PT (<code>usp_LichHenPT_ChuyenTrangThai</code> — biên 2h00 vs 1h59m59s).</li>
        <li>KB4.1 Hoa hồng tháng PT (<code>usp_PT_TinhHoaHongThang</code> — đo thời gian Baseline vs Tuned <code>I3</code>).</li>
        <li>KB4.2 Điều chuyển nhân sự (<code>usp_NhanVien_DieuChuyenChiNhanh</code>).</li>
      </ul>
    </div>
  );
}
