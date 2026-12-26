import React from 'react';

export default function ReportingTab({ mode }) {
  return (
    <div className="card">
      <h2>FL-23 — Chi nhánh & Báo cáo (Đăng)</h2>
      <p className="sub">
        Chế độ DB hiện tại: <strong>{mode}</strong>. Ráp vào <code>api/src/routes/reporting.js</code> và file này (<code>web/src/tabs/ReportingTab.jsx</code>):
      </p>
      <ul style={{ fontSize: 13.5, color: '#cbd5e1' }}>
        <li>KB5 Báo cáo lấp đầy theo giờ (<code>usp_BaoCao_LapDayTheoGio</code> — so sánh Baseline ~16s vs Tuned ~200ms).</li>
        <li>KB6 Doanh thu ngày (<code>usp_BaoCao_DoanhThuNgay</code> — nút chuyển <code>SUMMARY</code> vs <code>SOURCE</code> + nút sửa đối soát <code>usp_DoiSoat_DoanhThuNgay</code>).</li>
        <li>FL-07 Quản trị chi nhánh & dịch vụ (<code>usp_ChiNhanh_TaoMoi</code>, <code>usp_ChiNhanh_CapNhatThongTinVaDichVu</code>).</li>
      </ul>
    </div>
  );
}
