import React, { useEffect, useState } from 'react';
import { apiRequest } from './api';
import CheckInTab from './tabs/CheckInTab';
import PtTab from './tabs/PtTab';
import BillingTab from './tabs/BillingTab';
import ReportingTab from './tabs/ReportingTab';
import BenchmarkLabTab from './tabs/BenchmarkLabTab';

const OPS_NAV = [
  { id: 'checkin', title: 'Quầy Check-in / Ra vào', sub: 'KB1 · KB2 (Bảo)' },
  { id: 'pt', title: 'Lịch hẹn PT & Nhân sự', sub: 'KB3 · KB4 (Thư)' },
  { id: 'billing', title: 'Bán lẻ, Hóa đơn & Hạng', sub: 'KB7 · KB8 · KB9 (Dung)' },
  { id: 'reporting', title: 'Chi nhánh & Báo cáo', sub: 'KB5 · KB6 · FL-07 (Đăng)' },
];

export default function App() {
  const [mode, setMode] = useState('tuned');
  const [activeTab, setActiveTab] = useState('checkin');
  const [health, setHealth] = useState(null);

  async function refreshHealth() {
    try {
      const r = await apiRequest('/api/health');
      if (r.ok) setHealth(r.status);
    } catch {
      setHealth(null);
    }
  }

  useEffect(() => {
    refreshHealth();
  }, []);

  const currentDb = health?.[mode];

  return (
    <div className="layout">
      <aside className="sidebar">
        <div className="logo">
          <div className="logo-mark">FL</div>
          <div>
            <h1>FitLife Hub</h1>
            <span>Quản lý chuỗi 12 chi nhánh</span>
          </div>
        </div>

        <div>
          <div className="nav-section">Nghiệp vụ vận hành</div>
          <nav className="nav-list">
            {OPS_NAV.map((item) => (
              <button
                key={item.id}
                className={`nav-item ${activeTab === item.id ? 'active' : ''}`}
                onClick={() => setActiveTab(item.id)}
              >
                <span>{item.title}</span>
                <small>{item.sub}</small>
              </button>
            ))}
          </nav>
        </div>

        <div>
          <div className="nav-section">CSDLNC Demo & Đo kiểm</div>
          <nav className="nav-list">
            <button
              className={`nav-item ${activeTab === 'lab' ? 'active' : ''}`}
              onClick={() => setActiveTab('lab')}
            >
              <span>Phòng Đo Hiệu Năng (Lab)</span>
              <small>Baseline vs Tuned · Race Test</small>
            </button>
          </nav>
        </div>

        <div className="db-panel">
          <div className="db-panel-title">Cấu hình SQL Server</div>
          <div className="mode-toggle">
            <button
              className={`mode-btn ${mode === 'baseline' ? 'active-baseline' : ''}`}
              onClick={() => setMode('baseline')}
            >
              Baseline
            </button>
            <button
              className={`mode-btn ${mode === 'tuned' ? 'active-tuned' : ''}`}
              onClick={() => setMode('tuned')}
            >
              Tuned
            </button>
          </div>
          {currentDb ? (
            <div style={{ fontSize: 12, color: currentDb.connected ? '#86efac' : '#fca5a5' }}>
              {currentDb.connected ? '● Đã kết nối' : '● Lỗi kết nối'}: <strong>{currentDb.database}</strong>
              {currentDb.connected && (
                <div style={{ color: '#94a3b8', marginTop: 2 }}>
                  {currentDb.isPartitioned ? 'Partitioned' : 'Unpartitioned'} · {currentDb.activePerfIndexes?.length || 0} IX_*
                </div>
              )}
            </div>
          ) : (
            <div style={{ fontSize: 12, color: '#fcd34d' }}>● Chưa kết nối API (:4000)</div>
          )}
          <button className="btn secondary sm" onClick={refreshHealth}>
            ↻ Kiểm tra kết nối DB
          </button>
        </div>
      </aside>

      <main className="main">
        {activeTab === 'checkin' && <CheckInTab mode={mode} />}
        {activeTab === 'pt' && <PtTab mode={mode} />}
        {activeTab === 'billing' && <BillingTab mode={mode} />}
        {activeTab === 'reporting' && <ReportingTab mode={mode} />}
        {activeTab === 'lab' && <BenchmarkLabTab mode={mode} />}
      </main>
    </div>
  );
}
