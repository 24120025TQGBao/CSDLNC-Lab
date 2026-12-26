import React, { useEffect, useState } from 'react';
import { apiRequest } from './api';
import CheckInTab from './tabs/CheckInTab';
import PtTab from './tabs/PtTab';
import BillingTab from './tabs/BillingTab';
import ReportingTab from './tabs/ReportingTab';

const TABS = [
  { id: 'checkin', label: '1. Check-in & Hội viên (KB1–KB2 · Bảo)' },
  { id: 'pt', label: '2. Lịch PT & Nhân sự (KB3–KB4 · Thư)' },
  { id: 'billing', label: '3. Bán lẻ & Hạng (KB7–KB9 · Dung)' },
  { id: 'reporting', label: '4. Chi nhánh & Báo cáo (KB5–KB6 · Đăng)' },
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

  return (
    <div className="app-shell">
      <header className="topbar">
        <div className="brand">
          <h1>FitLife Hub — CSDLNC Phase 2 Demo</h1>
          <p>React + Express · Gọi trực tiếp Stored Procedures & đo thời gian phản hồi (ms)</p>
        </div>

        <div className="mode-switch">
          <button
            className={`mode-btn ${mode === 'baseline' ? 'active-baseline' : ''}`}
            onClick={() => setMode('baseline')}
          >
            Baseline ({health?.baseline?.database || 'FitLifeHub'})
          </button>
          <button
            className={`mode-btn ${mode === 'tuned' ? 'active-tuned' : ''}`}
            onClick={() => setMode('tuned')}
          >
            Tuned ({health?.tuned?.database || 'FitLifeHubPartitioned'})
          </button>
        </div>
      </header>

      <div className="health-bar">
        {['baseline', 'tuned'].map((k) => {
          const info = health?.[k];
          if (!info) {
            return <span key={k} className="pill warn">{k}: chưa kết nối API (:4000)</span>;
          }
          if (!info.connected) {
            return <span key={k} className="pill err">{k} ({info.database}): lỗi kết nối</span>;
          }
          return (
            <span key={k} className="pill ok">
              {k}: {info.database} · {info.isPartitioned ? 'Partitioned' : 'Unpartitioned'} · {info.activePerfIndexes?.length || 0} IX_*
            </span>
          );
        })}
        <button className="pill" style={{ cursor: 'pointer' }} onClick={refreshHealth}>
          ↻ Kiểm tra DB
        </button>
      </div>

      <nav className="tabs">
        {TABS.map((t) => (
          <button
            key={t.id}
            className={`tab-btn ${activeTab === t.id ? 'active' : ''}`}
            onClick={() => setActiveTab(t.id)}
          >
            {t.label}
          </button>
        ))}
      </nav>

      <main>
        {activeTab === 'checkin' && <CheckInTab mode={mode} />}
        {activeTab === 'pt' && <PtTab mode={mode} />}
        {activeTab === 'billing' && <BillingTab mode={mode} />}
        {activeTab === 'reporting' && <ReportingTab mode={mode} />}
      </main>
    </div>
  );
}
