import React, { useEffect, useMemo, useRef, useState } from 'react';
import { apiRequest } from '../api';
import ResultPanel from '../components/ResultPanel';

function fmtTime(v) {
  if (!v) return '—';
  return String(v).replace('T', ' ').slice(0, 19);
}

function fmtMoney(v) {
  if (v === null || v === undefined || Number.isNaN(Number(v))) return '—';
  return `${Number(v).toLocaleString('vi-VN')} ₫`;
}

/**
 * Shift a wall-clock datetime string ('YYYY-MM-DD[T ]HH:mm:ss') by deltaSeconds
 * without local timezone drift.
 */
function shiftWallTime(str, deltaSeconds) {
  if (!str) return '';
  const m = String(str).match(/^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2}))?/);
  if (!m) return '';
  const [, y, mo, d, h, mi, sec = '00'] = m;
  const dt = new Date(
    Date.UTC(Number(y), Number(mo) - 1, Number(d), Number(h), Number(mi), Number(sec)) + deltaSeconds * 1000
  );
  const pad = (n) => String(n).padStart(2, '0');
  return `${dt.getUTCFullYear()}-${pad(dt.getUTCMonth() + 1)}-${pad(dt.getUTCDate())}T${pad(dt.getUTCHours())}:${pad(dt.getUTCMinutes())}:${pad(dt.getUTCSeconds())}`;
}

function statusPillClass(tt) {
  if (tt === 'Đã đặt') return 'warn';
  if (tt === 'Đã hoàn thành') return 'ok';
  if (tt === 'Hủy' || tt === 'Đã hủy') return 'err';
  if (tt === 'Đang hiệu lực' || tt === 'Đang làm' || tt === 'Đang hoạt động') return 'ok';
  return '';
}

const formGridStyle = {
  display: 'grid',
  gridTemplateColumns: 'repeat(auto-fit, minmax(185px, 1fr))',
  gap: 10,
  marginBottom: 12,
};

const fieldStyle = {
  display: 'flex',
  flexDirection: 'column',
  gap: 4,
};

const labelStyle = {
  fontSize: 11.5,
  fontWeight: 600,
  color: 'var(--muted)',
};

const inputStyle = {
  width: '100%',
  background: 'var(--surface-2)',
  border: '1px solid var(--border)',
  color: 'var(--text)',
  padding: '8px 10px',
  borderRadius: 8,
  fontSize: 13,
};

const subCardBoxStyle = {
  background: 'var(--surface)',
  padding: 10,
  borderRadius: 8,
  border: '1px solid var(--border)',
};

export default function PtTab({ mode }) {
  const [subTab, setSubTab] = useState('booking'); // 'booking' | 'race' | 'commission' | 'hr'
  const [busy, setBusy] = useState(false);
  const [overview, setOverview] = useState(null);
  const [packages, setPackages] = useState([]);
  const [fixtureMsg, setFixtureMsg] = useState(null);
  const [loadError, setLoadError] = useState(null);

  // Filters for appointments table
  const [filterBranch, setFilterBranch] = useState('');
  const [filterStatus, setFilterStatus] = useState('');
  const [fixtureOnly, setFixtureOnly] = useState(false);

  // KB3.1 Booking Form state
  const [bookForm, setBookForm] = useState({
    maCN: 'CN91',
    maPT: 'NV89002',
    maHV: 'HV89000001',
    maGoiDaMua: 'GM89000002',
    ngayGioTap: '2026-12-18T18:00:00',
    thoiDiemDat: '2026-12-12T10:00:00',
  });
  const [bookResult, setBookResult] = useState(null);

  // KB3.2 Status Transition / KB3.3* Reassign state
  const [selectedAppt, setSelectedAppt] = useState(null);
  const [statusAction, setStatusAction] = useState('cancel'); // 'complete' | 'cancel' | 'reassign'
  const [statusForm, setStatusForm] = useState({
    maLichHen: 'LH89000004',
    lyDoHuy: 'HOI_VIEN',
    thoiDiemThucHien: '2026-12-12T06:00:00',
    maPTMoi: 'NV89002',
  });
  const [statusResult, setStatusResult] = useState(null);
  const [kb32Flash, setKb32Flash] = useState(false);
  const [kb32Notice, setKb32Notice] = useState(null);
  const kb32CardRef = useRef(null);
  const kb32FlashTimerRef = useRef(null);

  // FL-09 Race Test & FL-14 Boundary Demo state
  const [raceSlotA, setRaceSlotA] = useState('2026-12-18T18:00:00');
  const [raceSlotB, setRaceSlotB] = useState('2026-12-18T19:00:00');
  const [raceResult, setRaceResult] = useState(null);
  const [boundaryResult, setBoundaryResult] = useState(null);
  const [edgeResult, setEdgeResult] = useState(null);

  // KB4.1 Commission & KB4.3* Reconciliation & I3 Compare state
  const [commFilter, setCommFilter] = useState({ nam: 2026, thang: 11, maPT: '' });
  const [commResult, setCommResult] = useState(null);
  const [reconResult, setReconResult] = useState(null);
  const [compareI3Result, setCompareI3Result] = useState(null);

  // KB4.2 HR Transfer & Staff History state
  const [staffSearch, setStaffSearch] = useState('');
  const [staffFixtureOnly, setStaffFixtureOnly] = useState(false);
  const [selectedStaff, setSelectedStaff] = useState(null);
  const [staffDetail, setStaffDetail] = useState(null);
  const [transferForm, setTransferForm] = useState({
    maNV: 'NV89001',
    maCNMoi: 'CN92',
    useCustomTime: true,
    thoiDiemChuyen: '2026-11-15T12:00:00',
  });
  const [transferResult, setTransferResult] = useState(null);
  const [inlineReassignPt, setInlineReassignPt] = useState('NV89002');
  const [hrReassignResult, setHrReassignResult] = useState(null);

  async function refreshOverview(
    b = filterBranch,
    s = filterStatus,
    fx = fixtureOnly
  ) {
    const qs = new URLSearchParams({
      mode,
      maCN: b,
      trangThai: s,
      fixtureOnly: fx ? '1' : '0',
    });
    const r = await apiRequest(`/api/pt/overview?${qs.toString()}`);
    setOverview(r.ok ? r : null);
    setLoadError(r.ok ? null : r.error?.message || 'Không tải được dữ liệu.');
  }

  async function refreshPackages(maCN = '') {
    const qs = new URLSearchParams({ mode, maCN });
    const r = await apiRequest(`/api/pt/packages?${qs.toString()}`);
    setPackages(r.ok ? r.rows || [] : []);
  }

  async function loadStaffDetail(maNV) {
    if (!maNV) return;
    setSelectedStaff(maNV);
    const r = await apiRequest(`/api/pt/staff/${encodeURIComponent(maNV)}/history?mode=${mode}`);
    if (r.ok) {
      setStaffDetail(r);
      const curCN = r.employee?.ChiNhanhHienTai?.trim() || '';
      const sameBranchColleague = (overview?.staff || []).find(
        (s) =>
          s.ChucVu === 'HLV' &&
          s.TrangThaiLamViec === 'Đang làm' &&
          s.ChiNhanhHienTai?.trim() === curCN &&
          s.MaNV.trim() !== maNV.trim()
      );
      if (sameBranchColleague) {
        setInlineReassignPt(sameBranchColleague.MaNV.trim());
      }
      const isFx = maNV.trim().toUpperCase().startsWith('NV89');
      const allowed = (cn) => cn && cn !== curCN && (isFx || !['CN91', 'CN92'].includes(cn));
      const fallback = (overview?.branches || []).find(
        (b) => b.TrangThai === 'Đang hoạt động' && allowed(b.MaCN.trim())
      );
      setTransferForm((prev) => {
        // Quay lại nhân viên fixture thì khôi phục mặc định demo (CN92 + mốc snapshot)
        const backToFx = isFx && !prev.maNV.trim().toUpperCase().startsWith('NV89');
        const want = backToFx ? 'CN92' : prev.maCNMoi;
        return {
          ...prev,
          maNV,
          useCustomTime: isFx && (backToFx || prev.useCustomTime),
          maCNMoi: allowed(want) ? want : fallback?.MaCN.trim() || '',
        };
      });
    } else {
      setStaffDetail(null);
    }
  }

  useEffect(() => {
    refreshOverview(filterBranch, filterStatus, fixtureOnly);
    refreshPackages();
  }, [mode, filterBranch, filterStatus, fixtureOnly]);

  useEffect(() => {
    if (subTab === 'hr' && selectedStaff) {
      loadStaffDetail(selectedStaff);
    }
  }, [mode, subTab]);

  const ptBranches = useMemo(
    () => (overview?.branches || []).filter((b) => b.HasPtService === 1 && b.TrangThai === 'Đang hoạt động'),
    [overview]
  );

  const activeBranches = useMemo(
    () => (overview?.branches || []).filter((b) => b.TrangThai === 'Đang hoạt động'),
    [overview]
  );

  const trainers = useMemo(
    () => (overview?.staff || []).filter((s) => s.ChucVu === 'HLV' && s.TrangThaiLamViec === 'Đang làm'),
    [overview]
  );

  const filteredStaff = useMemo(() => {
    const q = staffSearch.trim().toLowerCase();
    return (overview?.staff || []).filter((s) => {
      if (staffFixtureOnly && !s.MaNV.trim().startsWith('NV89')) return false;
      if (!q) return true;
      return (
        s.MaNV.toLowerCase().includes(q) ||
        s.HoTen.toLowerCase().includes(q) ||
        (s.ChiNhanhHienTai || '').toLowerCase().includes(q) ||
        (s.ChucVu || '').toLowerCase().includes(q)
      );
    });
  }, [overview, staffSearch, staffFixtureOnly]);

  // ---------------- Fixture Reset / Cleanup ----------------
  async function handleFixtureAction(action) {
    setBusy(true);
    setFixtureMsg(null);
    try {
      const r = await apiRequest('/api/pt/reset-fixture', {
        method: 'POST',
        body: { action, both: true },
      });
      setFixtureMsg({
        ok: r.ok,
        text: r.ok ? `✓ ${r.message}` : `✗ ${r.error?.message || 'Lỗi thao tác fixture'}`,
      });
      await Promise.all([refreshOverview(filterBranch, filterStatus, fixtureOnly), refreshPackages()]);
      if (action === 'RESET' && selectedStaff) {
        await loadStaffDetail(selectedStaff);
      }
    } finally {
      setBusy(false);
    }
  }

  // ---------------- KB3.1 Booking ----------------
  async function handleBookSubmit(e) {
    e.preventDefault();
    setBusy(true);
    try {
      const r = await apiRequest('/api/pt/dat-lich', {
        method: 'POST',
        body: {
          mode,
          maHV: bookForm.maHV,
          maPT: bookForm.maPT,
          maCN: bookForm.maCN,
          maGoiDaMua: bookForm.maGoiDaMua,
          ngayGioTap: bookForm.ngayGioTap,
          thoiDiemDat: bookForm.thoiDiemDat || null,
        },
      });
      setBookResult(r);
      if (r.ok && r.rows?.[0]) {
        const created = r.rows[0];
        setSelectedAppt(created);
        setStatusForm((prev) => ({
          ...prev,
          maLichHen: created.MaLichHen.trim(),
          thoiDiemThucHien: shiftWallTime(created.NgayGioTap, statusAction === 'complete' ? 3600 : -7200),
        }));
      }
      await Promise.all([refreshOverview(filterBranch, filterStatus, fixtureOnly), refreshPackages()]);
    } finally {
      setBusy(false);
    }
  }

  function handlePickPackage(maGoiDaMua) {
    const pkg = packages.find((p) => p.MaGoiDaMua.trim() === maGoiDaMua);
    if (!pkg) {
      setBookForm((prev) => ({ ...prev, maGoiDaMua }));
      return;
    }
    const targetCN = pkg.MaCNApDung?.trim() || bookForm.maCN;
    const matchedTrainer = trainers.find((t) => t.ChiNhanhHienTai?.trim() === targetCN);
    setBookForm((prev) => ({
      ...prev,
      maGoiDaMua: pkg.MaGoiDaMua.trim(),
      maHV: pkg.MaHV.trim(),
      maCN: targetCN,
      maPT: matchedTrainer ? matchedTrainer.MaNV.trim() : prev.maPT,
    }));
  }

  useEffect(() => {
    return () => {
      if (kb32FlashTimerRef.current) clearTimeout(kb32FlashTimerRef.current);
    };
  }, []);

  // ---------------- KB3.2 Status / KB3.3* Reassign ----------------
  function selectAppointmentForAction(appt) {
    setSelectedAppt(appt);
    const id = appt.MaLichHen.trim();
    const altTrainer = trainers.find(
      (t) => t.ChiNhanhHienTai?.trim() === appt.MaCN.trim() && t.MaNV.trim() !== appt.MaPT.trim()
    );
    setStatusForm((prev) => ({
      ...prev,
      maLichHen: id,
      thoiDiemThucHien:
        statusAction === 'complete'
          ? shiftWallTime(appt.NgayGioTap, 3600)
          : shiftWallTime(appt.NgayGioTap, -7200),
      maPTMoi: altTrainer ? altTrainer.MaNV.trim() : prev.maPTMoi,
    }));
    setStatusResult(null);
    setKb32Notice(
      `✓ Đã nạp lịch ${id} (${appt.MaHV.trim()} · ${appt.MaPT.trim()} @ ${appt.MaCN.trim()} · ${fmtTime(appt.NgayGioTap)}) vào biểu mẫu xử lý.`
    );
    setKb32Flash(true);
    if (kb32FlashTimerRef.current) clearTimeout(kb32FlashTimerRef.current);
    kb32FlashTimerRef.current = setTimeout(() => setKb32Flash(false), 1800);
    kb32CardRef.current?.scrollIntoView({ behavior: 'smooth', block: 'center' });
  }

  async function handleStatusSubmit(e) {
    e.preventDefault();
    setBusy(true);
    setKb32Notice(null);
    try {
      let r;
      if (statusAction === 'reassign') {
        r = await apiRequest('/api/pt/chuyen-giao', {
          method: 'POST',
          body: {
            mode,
            maLichHen: statusForm.maLichHen,
            maPTMoi: statusForm.maPTMoi,
          },
        });
      } else {
        r = await apiRequest('/api/pt/chuyen-tt', {
          method: 'POST',
          body: {
            mode,
            maLichHen: statusForm.maLichHen,
            trangThaiMoi: statusAction === 'complete' ? 'Đã hoàn thành' : 'Hủy',
            lyDoHuy: statusAction === 'cancel' ? statusForm.lyDoHuy : null,
            thoiDiemThucHien: statusForm.thoiDiemThucHien || null,
          },
        });
      }
      setStatusResult(r);
      await Promise.all([refreshOverview(filterBranch, filterStatus, fixtureOnly), refreshPackages()]);
    } finally {
      setBusy(false);
    }
  }

  // ---------------- FL-09 Race Test & FL-14 Boundary Demo ----------------
  async function handleRunRace(caseType) {
    setBusy(true);
    try {
      const slot = caseType === 'A' ? raceSlotA : caseType === 'B' ? raceSlotB : '2026-12-19T18:00:00';
      const r = await apiRequest('/api/pt/race-overbook', {
        method: 'POST',
        body: {
          mode,
          caseType,
          ngayGioTap: slot,
          thoiDiemDat: '2026-12-12T10:00:00',
        },
      });
      setRaceResult(r);
      await Promise.all([refreshOverview(filterBranch, filterStatus, fixtureOnly), refreshPackages()]);
    } finally {
      setBusy(false);
    }
  }

  async function handleRunBoundaryDemo() {
    setBusy(true);
    try {
      const r = await apiRequest('/api/pt/demo-cancel-boundary', {
        method: 'POST',
        body: { mode },
      });
      setBoundaryResult(r);
      await Promise.all([refreshOverview(filterBranch, filterStatus, fixtureOnly), refreshPackages()]);
    } finally {
      setBusy(false);
    }
  }

  async function runBookingEdgeCase(label, payload) {
    setBusy(true);
    try {
      const r = await apiRequest('/api/pt/dat-lich', {
        method: 'POST',
        body: { mode, ...payload },
      });
      setEdgeResult({ label, ...r });
    } finally {
      setBusy(false);
    }
  }

  // ---------------- KB4.1 Commission & KB4.3* Recon & Compare I3 ----------------
  async function handleRunCommission(overrideFilter = null) {
    const f = overrideFilter || commFilter;
    setBusy(true);
    try {
      const qs = new URLSearchParams({
        mode,
        nam: String(f.nam),
        thang: String(f.thang),
        maPT: f.maPT || '',
      });
      const r = await apiRequest(`/api/pt/hoa-hong?${qs.toString()}`);
      setCommResult(r);
    } finally {
      setBusy(false);
    }
  }

  async function handleRunReconciliation(overrideFilter = null) {
    const f = overrideFilter || commFilter;
    setBusy(true);
    try {
      const qs = new URLSearchParams({
        mode,
        nam: String(f.nam),
        thang: String(f.thang),
        maPT: f.maPT || '',
      });
      const r = await apiRequest(`/api/pt/doi-soat?${qs.toString()}`);
      setReconResult(r);
    } finally {
      setBusy(false);
    }
  }

  async function handleCompareI3() {
    setBusy(true);
    try {
      const r = await apiRequest('/api/pt/compare-i3', {
        method: 'POST',
        body: {
          nam: Number(commFilter.nam),
          thang: Number(commFilter.thang),
          maPT: commFilter.maPT || null,
        },
      });
      setCompareI3Result(r);
    } finally {
      setBusy(false);
    }
  }

  // ---------------- KB4.2 HR Transfer & Inline KB3.3* ----------------
  async function handleTransferSubmit(e) {
    if (e) e.preventDefault();
    setBusy(true);
    try {
      const isFixtureEmp = transferForm.maNV.trim().toUpperCase().startsWith('NV89');
      const r = await apiRequest('/api/pt/dieu-chuyen', {
        method: 'POST',
        body: {
          mode,
          maNV: transferForm.maNV,
          maCNMoi: transferForm.maCNMoi,
          thoiDiemChuyen: isFixtureEmp && transferForm.useCustomTime ? transferForm.thoiDiemChuyen : null,
        },
      });
      setTransferResult(r);
      await refreshOverview(filterBranch, filterStatus, fixtureOnly);
      if (transferForm.maNV) {
        await loadStaffDetail(transferForm.maNV);
      }
    } finally {
      setBusy(false);
    }
  }

  async function runTransferPreset({ maNV, maCNMoi, thoiDiemChuyen }) {
    setTransferForm({
      maNV,
      maCNMoi,
      useCustomTime: Boolean(thoiDiemChuyen),
      thoiDiemChuyen: thoiDiemChuyen || '2026-11-15T12:00:00',
    });
    setBusy(true);
    try {
      const r = await apiRequest('/api/pt/dieu-chuyen', {
        method: 'POST',
        body: {
          mode,
          maNV,
          maCNMoi,
          thoiDiemChuyen: thoiDiemChuyen || null,
        },
      });
      setTransferResult(r);
      await refreshOverview(filterBranch, filterStatus, fixtureOnly);
      await loadStaffDetail(maNV);
    } finally {
      setBusy(false);
    }
  }

  async function handleInlineReassign(maLichHen, targetPT) {
    setBusy(true);
    try {
      const r = await apiRequest('/api/pt/chuyen-giao', {
        method: 'POST',
        body: { mode, maLichHen, maPTMoi: targetPT },
      });
      setHrReassignResult(r);
      await refreshOverview(filterBranch, filterStatus, fixtureOnly);
      if (selectedStaff) await loadStaffDetail(selectedStaff);
    } finally {
      setBusy(false);
    }
  }

  const stats = overview?.stats || {};
  const appointments = overview?.appointments || [];
  const activeAppt = useMemo(() => {
    const id = statusForm.maLichHen.trim();
    const fromList = appointments.find((a) => a.MaLichHen.trim() === id);
    if (fromList) return fromList;
    if (selectedAppt && selectedAppt.MaLichHen?.trim() === id) return selectedAppt;
    return null;
  }, [appointments, selectedAppt, statusForm.maLichHen]);

  const isFixtureTransferEmp = transferForm.maNV.trim().toUpperCase().startsWith('NV89');
  const transferTargetBranches = useMemo(
    () =>
      activeBranches.filter(
        (b) => isFixtureTransferEmp || !['CN91', 'CN92'].includes(b.MaCN.trim())
      ),
    [activeBranches, isFixtureTransferEmp]
  );

  const commTotals = useMemo(() => {
    const rows = commResult?.monthlySummary || [];
    return rows.reduce(
      (acc, r) => ({
        sessions: acc.sessions + Number(r.TongBuoiThang || 0),
        commission: acc.commission + Number(r.TongHoaHong || 0),
        income: acc.income + Number(r.TongThuNhapThang || 0),
      }),
      { sessions: 0, commission: 0, income: 0 }
    );
  }, [commResult]);

  return (
    <div>
      {/* Top Bar: Sub-navigation + Fixture Controls */}
      <div className="station-bar">
        <div className="station-group">
          <div className="seg-toggle">
            <button
              className={subTab === 'booking' ? 'active' : ''}
              onClick={() => setSubTab('booking')}
            >
              1. Đặt lịch & Lịch hẹn (KB3)
            </button>
            <button
              className={subTab === 'race' ? 'active' : ''}
              onClick={() => setSubTab('race')}
            >
              2. Chống trùng & Biên 2h (FL-09/14)
            </button>
            <button
              className={subTab === 'commission' ? 'active' : ''}
              onClick={() => setSubTab('commission')}
            >
              3. Hoa hồng & Hiệu năng I3 (KB4.1/4.3*)
            </button>
            <button
              className={subTab === 'hr' ? 'active' : ''}
              onClick={() => {
                setSubTab('hr');
                if (!selectedStaff) {
                  const defaultEmp = stats.HasFixture === 1 ? 'NV89001' : overview?.staff?.[0]?.MaNV?.trim();
                  if (defaultEmp) loadStaffDetail(defaultEmp);
                }
              }}
            >
              4. Điều chuyển Nhân sự (KB4.2)
            </button>
          </div>
        </div>

        <div className="station-group">
          <button
            className="btn amber sm"
            disabled={busy}
            onClick={() => handleFixtureAction('RESET')}
            title="Khôi phục sạch bộ dữ liệu fixture cô lập CN91/CN92, NV89001..05, HV89000001..02 trên cả 2 DB"
          >
            ↻ Reset Fixture FL-14 (cả 2 DB)
          </button>
          <button
            className="btn secondary sm"
            disabled={busy}
            onClick={() => handleFixtureAction('CLEANUP')}
            title="Xóa hoàn toàn dữ liệu fixture CN91/CN92 khỏi cả 2 DB, giữ nguyên bộ benchmark/smoke"
          >
            Dọn Fixture
          </button>
          <button
            className="btn secondary sm"
            disabled={busy}
            onClick={() => {
              refreshOverview(filterBranch, filterStatus, fixtureOnly);
              refreshPackages();
            }}
          >
            ↻ Tải lại
          </button>
        </div>
      </div>

      {/* Hero Summary Banner */}
      <div className="scanner-hero">
        <div className="scanner-top" style={{ marginBottom: 0 }}>
          <div>
            <h2>Phân hệ Lịch hẹn PT & Quản lý Nhân sự</h2>
            <p>
              Demo trực tiếp 6 Stored Procedures: <code>KB3.1</code> Đặt lịch & chống double-booking ·{' '}
              <code>KB3.2</code> Hoàn thành / Hủy biên 2h · <code>KB3.3*</code> Chuyển giao PT ·{' '}
              <code>KB4.1</code> Hoa hồng tháng (<code>I3</code>) · <code>KB4.2</code> Điều chuyển ·{' '}
              <code>KB4.3*</code> Đối soát.
            </p>
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 8 }}>
              <span className="pill">
                DB hiện tại: <strong>{overview?.database || (mode === 'tuned' ? 'FitLifeHubPartitioned' : 'FitLifeHub')}</strong>
              </span>
              <span className={`pill ${overview?.hasI3 ? 'ok' : 'warn'}`}>
                Index I3 (IX_LICH_HEN_PT_HoanThanh_NgayGioTap): {overview?.hasI3 ? 'Đang bật ✓' : 'Chưa có (Baseline)'}
              </span>
              <span className={`pill ${stats.HasFixture === 1 ? 'ok' : 'warn'}`}>
                Fixture FL-14 (CN91/CN92): {stats.HasFixture === 1 ? 'Sẵn sàng ✓' : 'Chưa nạp — bấm Reset Fixture'}
              </span>
            </div>
          </div>

          <div className="mini-stats">
            <div className="mini-stat">
              <span>Lịch Đã đặt</span>
              <strong className="warn-text">{stats.BookedCount?.toLocaleString('vi-VN') ?? '—'}</strong>
            </div>
            <div className="mini-stat">
              <span>Đã hoàn thành</span>
              <strong className="ok-text">{stats.CompletedCount?.toLocaleString('vi-VN') ?? '—'}</strong>
            </div>
            <div className="mini-stat">
              <span>Tổng LICH_HEN_PT</span>
              <strong>{stats.TotalAppointments?.toLocaleString('vi-VN') ?? '—'}</strong>
            </div>
            <div className="mini-stat">
              <span>HLV đang làm</span>
              <strong className="stat-accent">{stats.ActiveTrainers ?? '—'}</strong>
            </div>
          </div>
        </div>
      </div>

      {fixtureMsg && (
        <div
          className={fixtureMsg.ok ? 'card card-notice-ok' : 'card'}
          style={
            fixtureMsg.ok
              ? { padding: '10px 14px' }
              : {
                  marginBottom: 16,
                  background: 'var(--err-bg)',
                  borderColor: 'var(--err-border)',
                  color: 'var(--err-text)',
                  fontSize: 13,
                  padding: '10px 14px',
                }
          }
        >
          {fixtureMsg.text}
        </div>
      )}

      {loadError && (
        <div className="error-banner" style={{ marginBottom: 16 }}>
          Không tải được dữ liệu ({mode}): {loadError}
        </div>
      )}

      {/* =====================================================================
          SUB-TAB 1: ĐẶT LỊCH & XỬ LÝ LỊCH HẸN (KB3.1, KB3.2, KB3.3*)
         ===================================================================== */}
      {subTab === 'booking' && (
        <div>
          <div className="workspace-grid">
            {/* Left Card: KB3.1 Đặt lịch PT */}
            <div className="card">
              <h3>KB3.1 — Đặt lịch hẹn PT mới</h3>
              <p className="sub">
                Gọi <code>dbo.usp_LichHenPT_DatLich</code> · Khóa theo thứ tự <code>NHAN_VIEN → HOI_VIEN → GOI_DA_MUA → LICH_HEN_PT</code>.
              </p>

              {/* Quick preset chips */}
              <div className="btn-row" style={{ marginBottom: 12 }}>
                <button
                  type="button"
                  className="btn secondary sm"
                  onClick={() =>
                    setBookForm({
                      maCN: 'CN91',
                      maPT: 'NV89002',
                      maHV: 'HV89000001',
                      maGoiDaMua: 'GM89000002',
                      ngayGioTap: '2026-12-18T18:00:00',
                      thoiDiemDat: '2026-12-12T10:00:00',
                    })
                  }
                >
                  Mẫu A5: Kích hoạt GM89000002 (CN91)
                </button>
                <button
                  type="button"
                  className="btn secondary sm"
                  onClick={() =>
                    setBookForm({
                      maCN: 'CN92',
                      maPT: 'NV89001',
                      maHV: 'HV89000002',
                      maGoiDaMua: 'GM89000006',
                      ngayGioTap: '2026-11-20T09:00:00',
                      thoiDiemDat: '2026-11-16T09:00:00',
                    })
                  }
                >
                  Mẫu C6: NV89001 dạy tại CN92 sau chuyển
                </button>
              </div>

              <form onSubmit={handleBookSubmit}>
                <div style={fieldStyle}>
                  <label style={labelStyle}>Chọn nhanh gói PT còn buổi (tự điền Hội viên & Chi nhánh)</label>
                  <select
                    style={{ ...inputStyle, marginBottom: 10 }}
                    value={bookForm.maGoiDaMua}
                    onChange={(e) => handlePickPackage(e.target.value)}
                  >
                    <option value="">-- Nhập thủ công bên dưới hoặc chọn gói --</option>
                    {packages.map((p) => (
                      <option key={p.MaGoiDaMua} value={p.MaGoiDaMua.trim()}>
                        {p.MaGoiDaMua.trim()} · {p.MaHV.trim()} ({p.TenHV}) · Còn {p.SoBuoiConLai}/{p.SoBuoiGoc}b ·{' '}
                        {p.MaCNApDung ? p.MaCNApDung.trim() : 'Toàn chuỗi'} [{p.TrangThai}]
                      </option>
                    ))}
                  </select>
                </div>

                <div style={formGridStyle}>
                  <div style={fieldStyle}>
                    <label style={labelStyle}>Mã hội viên (@MaHV)</label>
                    <input
                      style={inputStyle}
                      value={bookForm.maHV}
                      onChange={(e) => setBookForm({ ...bookForm, maHV: e.target.value })}
                      placeholder="VD: HV89000001"
                    />
                  </div>
                  <div style={fieldStyle}>
                    <label style={labelStyle}>Mã gói PT (@MaGoiDaMua)</label>
                    <input
                      style={inputStyle}
                      value={bookForm.maGoiDaMua}
                      onChange={(e) => setBookForm({ ...bookForm, maGoiDaMua: e.target.value })}
                      placeholder="VD: GM89000002"
                    />
                  </div>
                  <div style={fieldStyle}>
                    <label style={labelStyle}>Chi nhánh (@MaCN)</label>
                    <select
                      style={inputStyle}
                      value={bookForm.maCN}
                      onChange={(e) => setBookForm({ ...bookForm, maCN: e.target.value })}
                    >
                      {bookForm.maCN && !ptBranches.some((b) => b.MaCN.trim() === bookForm.maCN) && (
                        <option value={bookForm.maCN}>{bookForm.maCN} (chưa có — cần Reset Fixture)</option>
                      )}
                      {ptBranches.map((b) => (
                        <option key={b.MaCN} value={b.MaCN.trim()}>
                          {b.MaCN.trim()} — {b.TenCN}
                        </option>
                      ))}
                    </select>
                  </div>
                  <div style={fieldStyle}>
                    <label style={labelStyle}>HLV (@MaPT)</label>
                    <select
                      style={inputStyle}
                      value={bookForm.maPT}
                      onChange={(e) => setBookForm({ ...bookForm, maPT: e.target.value })}
                    >
                      {bookForm.maPT && !trainers.some((t) => t.MaNV.trim() === bookForm.maPT) && (
                        <option value={bookForm.maPT}>{bookForm.maPT} (chưa có — cần Reset Fixture)</option>
                      )}
                      {trainers.map((t) => (
                        <option key={t.MaNV} value={t.MaNV.trim()}>
                          {t.MaNV.trim()} — {t.HoTen} ({t.ChiNhanhHienTai?.trim()})
                        </option>
                      ))}
                    </select>
                  </div>
                  <div style={fieldStyle}>
                    <label style={labelStyle}>Ngày giờ tập (@NgayGioTap — đúng đầu giờ)</label>
                    <input
                      style={inputStyle}
                      value={bookForm.ngayGioTap}
                      onChange={(e) => setBookForm({ ...bookForm, ngayGioTap: e.target.value })}
                      placeholder="2026-12-18T18:00:00"
                    />
                  </div>
                  <div style={fieldStyle}>
                    <label style={labelStyle}>Thời điểm đặt (@ThoiDiemDat, trống = NOW)</label>
                    <input
                      style={inputStyle}
                      value={bookForm.thoiDiemDat}
                      onChange={(e) => setBookForm({ ...bookForm, thoiDiemDat: e.target.value })}
                      placeholder="2026-12-12T10:00:00"
                    />
                  </div>
                </div>

                <div className="btn-row">
                  <button className="btn emerald" type="submit" disabled={busy}>
                    ✓ Đặt lịch PT (KB3.1)
                  </button>
                </div>
              </form>

              <ResultPanel result={bookResult} />
            </div>

            {/* Right Card: KB3.2 Hoàn thành / Hủy & KB3.3* Chuyển giao PT */}
            <div
              ref={kb32CardRef}
              className="card"
              style={
                kb32Flash
                  ? {
                      borderColor: 'var(--jade)',
                      boxShadow: '0 0 0 3px var(--sage-mist)',
                      transition: 'border-color 0.25s ease, box-shadow 0.25s ease',
                    }
                  : { transition: 'border-color 0.25s ease, box-shadow 0.25s ease' }
              }
            >
              <h3>KB3.2 & KB3.3* — Hoàn thành / Hủy / Chuyển giao PT</h3>
              <p className="sub">
                Chọn 1 lịch ở bảng bên dưới hoặc nhập mã lịch. Khóa <code>GOI_DA_MUA → LICH_HEN_PT</code> chống hoàn buổi đúp (FL-10).
              </p>

              {kb32Notice && (
                <div
                  style={{
                    background: 'var(--ok-bg)',
                    border: '1px solid var(--ok-border)',
                    color: 'var(--ok-text)',
                    borderRadius: 8,
                    padding: '7px 10px',
                    fontSize: 12.5,
                    fontWeight: 600,
                    marginBottom: 10,
                  }}
                >
                  {kb32Notice}
                </div>
              )}

              <div className="seg-toggle" style={{ marginBottom: 12 }}>
                <button
                  type="button"
                  className={statusAction === 'cancel' ? 'active' : ''}
                  onClick={() => {
                    setStatusAction('cancel');
                    if (activeAppt) {
                      setStatusForm((p) => ({ ...p, thoiDiemThucHien: shiftWallTime(activeAppt.NgayGioTap, -7200) }));
                    }
                  }}
                >
                  Hủy lịch (Biên 2h)
                </button>
                <button
                  type="button"
                  className={statusAction === 'complete' ? 'active' : ''}
                  onClick={() => {
                    setStatusAction('complete');
                    if (activeAppt) {
                      setStatusForm((p) => ({ ...p, thoiDiemThucHien: shiftWallTime(activeAppt.NgayGioTap, 3600) }));
                    }
                  }}
                >
                  Hoàn thành (+60p)
                </button>
                <button
                  type="button"
                  className={statusAction === 'reassign' ? 'active' : ''}
                  onClick={() => setStatusAction('reassign')}
                >
                  Chuyển giao PT (KB3.3*)
                </button>
              </div>

              {activeAppt && (
                <div
                  style={{
                    background: 'var(--surface-2)',
                    border: '1px solid var(--border)',
                    borderRadius: 8,
                    padding: '8px 10px',
                    marginBottom: 12,
                    fontSize: 12.5,
                    color: 'var(--text)',
                    display: 'flex',
                    flexWrap: 'wrap',
                    gap: 10,
                    alignItems: 'center',
                  }}
                >
                  <span>Đang chọn: <strong>{activeAppt.MaLichHen?.trim()}</strong></span>
                  <span>Giờ tập: <strong>{fmtTime(activeAppt.NgayGioTap)}</strong></span>
                  <span>PT: <strong>{activeAppt.MaPT?.trim()}</strong> @ {activeAppt.MaCN?.trim()}</span>
                  <span className={`pill ${statusPillClass(activeAppt.TrangThai)}`}>{activeAppt.TrangThai}</span>
                </div>
              )}

              <form onSubmit={handleStatusSubmit}>
                <div style={formGridStyle}>
                  <div style={fieldStyle}>
                    <label style={labelStyle}>Mã lịch hẹn (@MaLichHen)</label>
                    <input
                      style={inputStyle}
                      value={statusForm.maLichHen}
                      onChange={(e) => setStatusForm({ ...statusForm, maLichHen: e.target.value })}
                      placeholder="VD: LH89000004"
                    />
                  </div>

                  {statusAction === 'cancel' && (
                    <div style={fieldStyle}>
                      <label style={labelStyle}>Lý do hủy (@LyDoHuy)</label>
                      <select
                        style={inputStyle}
                        value={statusForm.lyDoHuy}
                        onChange={(e) => setStatusForm({ ...statusForm, lyDoHuy: e.target.value })}
                      >
                        <option value="HOI_VIEN">HOI_VIEN (Hoàn buổi nếu ≥ 2h00m00s)</option>
                        <option value="PT">PT (Luôn hoàn buổi kể cả &lt; 2h)</option>
                        <option value="CHI_NHANH">CHI_NHANH (Luôn hoàn buổi)</option>
                      </select>
                    </div>
                  )}

                  {statusAction !== 'reassign' && (
                    <div style={fieldStyle}>
                      <label style={labelStyle}>Thời điểm thực hiện (@ThoiDiemThucHien)</label>
                      <input
                        style={inputStyle}
                        value={statusForm.thoiDiemThucHien}
                        onChange={(e) => setStatusForm({ ...statusForm, thoiDiemThucHien: e.target.value })}
                        placeholder="YYYY-MM-DDTHH:mm:ss"
                      />
                    </div>
                  )}

                  {statusAction === 'reassign' && (
                    <div style={fieldStyle}>
                      <label style={labelStyle}>HLV nhận chuyển giao (@MaPTMoi)</label>
                      <select
                        style={inputStyle}
                        value={statusForm.maPTMoi}
                        onChange={(e) => setStatusForm({ ...statusForm, maPTMoi: e.target.value })}
                      >
                        {statusForm.maPTMoi && !trainers.some((t) => t.MaNV.trim() === statusForm.maPTMoi) && (
                          <option value={statusForm.maPTMoi}>{statusForm.maPTMoi} (chưa có — cần Reset Fixture)</option>
                        )}
                        {trainers.map((t) => (
                          <option key={t.MaNV} value={t.MaNV.trim()}>
                            {t.MaNV.trim()} — {t.HoTen} ({t.ChiNhanhHienTai?.trim()})
                          </option>
                        ))}
                      </select>
                    </div>
                  )}
                </div>

                {/* Boundary quick presets computed from selected appointment */}
                {activeAppt?.NgayGioTap && statusAction === 'cancel' && (
                  <div className="btn-row" style={{ marginBottom: 10 }}>
                    <button
                      type="button"
                      className="btn secondary sm"
                      onClick={() =>
                        setStatusForm((p) => ({
                          ...p,
                          lyDoHuy: 'HOI_VIEN',
                          thoiDiemThucHien: shiftWallTime(activeAppt.NgayGioTap, -7200),
                        }))
                      }
                    >
                      Đúng 2h00m00s (HOI_VIEN → Hoàn ✓)
                    </button>
                    <button
                      type="button"
                      className="btn secondary sm"
                      onClick={() =>
                        setStatusForm((p) => ({
                          ...p,
                          lyDoHuy: 'HOI_VIEN',
                          thoiDiemThucHien: shiftWallTime(activeAppt.NgayGioTap, -7199),
                        }))
                      }
                    >
                      Trễ 1s: 1h59m59s (HOI_VIEN → Không hoàn ✗)
                    </button>
                    <button
                      type="button"
                      className="btn secondary sm"
                      onClick={() =>
                        setStatusForm((p) => ({
                          ...p,
                          lyDoHuy: 'PT',
                          thoiDiemThucHien: shiftWallTime(activeAppt.NgayGioTap, -1800),
                        }))
                      }
                    >
                      PT hủy sát giờ 30p (PT → Hoàn ✓)
                    </button>
                  </div>
                )}

                {activeAppt?.NgayGioTap && statusAction === 'complete' && (
                  <div className="btn-row" style={{ marginBottom: 10 }}>
                    <button
                      type="button"
                      className="btn secondary sm"
                      onClick={() =>
                        setStatusForm((p) => ({
                          ...p,
                          thoiDiemThucHien: shiftWallTime(activeAppt.NgayGioTap, 3600),
                        }))
                      }
                    >
                      Đủ 60 phút (+60m → Hợp lệ ✓)
                    </button>
                    <button
                      type="button"
                      className="btn secondary sm"
                      onClick={() =>
                        setStatusForm((p) => ({
                          ...p,
                          thoiDiemThucHien: shiftWallTime(activeAppt.NgayGioTap, 3599),
                        }))
                      }
                    >
                      Sớm 1 giây (+59m59s → Lỗi #52038)
                    </button>
                  </div>
                )}

                <div className="btn-row">
                  <button
                    className={`btn ${statusAction === 'complete' ? 'emerald' : statusAction === 'cancel' ? 'amber' : ''}`}
                    type="submit"
                    disabled={busy}
                  >
                    {statusAction === 'complete'
                      ? '✓ Xác nhận Hoàn thành (KB3.2)'
                      : statusAction === 'cancel'
                        ? '✕ Xác nhận Hủy lịch (KB3.2)'
                        : '⇄ Chuyển giao HLV (KB3.3*)'}
                  </button>
                </div>
              </form>

              {statusResult?.ok && statusResult.rows?.[0]?.TrangThai === 'Hủy' && (
                <div style={{ marginTop: 10 }}>
                  <span className={`pill ${statusResult.rows[0].DaHoanBuoi ? 'ok' : 'warn'}`}>
                    {statusResult.rows[0].DaHoanBuoi
                      ? `✓ ĐÃ HOÀN 1 BUỔI — Số buổi còn lại: ${statusResult.rows[0].SoBuoiConLai}`
                      : `✗ KHÔNG HOÀN BUỔI — Số buổi còn lại giữ nguyên: ${statusResult.rows[0].SoBuoiConLai}`}
                  </span>
                </div>
              )}
              {statusResult?.ok && statusResult.rows?.[0]?.TrangThai === 'Đã hoàn thành' && (
                <div style={{ marginTop: 10 }}>
                  <span className="pill ok">
                    ✓ ĐÃ HOÀN THÀNH BUỔI TẬP — Buổi tập được ghi nhận hoa hồng KB4.1 (Còn {statusResult.rows[0].SoBuoiConLai} buổi)
                  </span>
                </div>
              )}

              <ResultPanel result={statusResult} />
            </div>
          </div>

          {/* Bottom Full-width Card: Live Appointments Table */}
          <div className="card">
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: 10, marginBottom: 12 }}>
              <div>
                <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
                  <h3>Danh sách lịch hẹn PT ({appointments.length} dòng hiển thị)</h3>
                  {activeAppt && (
                    <button
                      type="button"
                      className="pill ok"
                      style={{ cursor: 'pointer' }}
                      onClick={() => kb32CardRef.current?.scrollIntoView({ behavior: 'smooth', block: 'center' })}
                      title="Cuộn lên biểu mẫu xử lý KB3.2 / KB3.3*"
                    >
                      Đang chọn: {activeAppt.MaLichHen.trim()} ↑ Lên biểu mẫu KB3.2
                    </button>
                  )}
                </div>
                <p className="sub" style={{ marginBottom: 0 }}>
                  Ưu tiên hiển thị lịch fixture <code>LH89*</code> và lịch <code>Đã đặt</code> · Bấm <em>Chọn xử lý</em> để nạp và tự cuộn lên biểu mẫu KB3.2 / KB3.3*.
                </p>
              </div>
              <div className="station-group">
                <label className="soft-text" style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 12.5, cursor: 'pointer' }}>
                  <input
                    type="checkbox"
                    checked={fixtureOnly}
                    onChange={(e) => setFixtureOnly(e.target.checked)}
                  />
                  Chỉ Fixture (CN91/92)
                </label>
                <select
                  style={{ ...inputStyle, width: 'auto', padding: '6px 10px' }}
                  value={filterBranch}
                  onChange={(e) => setFilterBranch(e.target.value)}
                >
                  <option value="">Tất cả chi nhánh</option>
                  {(overview?.branches || []).map((b) => (
                    <option key={b.MaCN} value={b.MaCN.trim()}>
                      {b.MaCN.trim()} — {b.TenCN}
                    </option>
                  ))}
                </select>
                <select
                  style={{ ...inputStyle, width: 'auto', padding: '6px 10px' }}
                  value={filterStatus}
                  onChange={(e) => setFilterStatus(e.target.value)}
                >
                  <option value="">Tất cả trạng thái</option>
                  <option value="Đã đặt">Đã đặt</option>
                  <option value="Đã hoàn thành">Đã hoàn thành</option>
                  <option value="Hủy">Hủy</option>
                </select>
              </div>
            </div>

            <div className="table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>Mã lịch</th>
                    <th>Hội viên</th>
                    <th>HLV</th>
                    <th>Chi nhánh</th>
                    <th>Gói PT (Còn)</th>
                    <th>Giờ tập</th>
                    <th>Trạng thái</th>
                    <th></th>
                  </tr>
                </thead>
                <tbody>
                  {appointments.map((a) => {
                    const apptId = a.MaLichHen.trim();
                    const isSelected = statusForm.maLichHen.trim() === apptId;
                    return (
                      <tr
                        key={a.MaLichHen}
                        style={isSelected ? { background: 'var(--ok-bg)' } : undefined}
                      >
                        <td><strong>{apptId}</strong></td>
                        <td>
                          <strong>{a.TenHV}</strong>
                          <div className="muted-text" style={{ fontSize: 11.5 }}>{a.MaHV.trim()}</div>
                        </td>
                        <td>
                          {a.TenPT}
                          <div className="muted-text" style={{ fontSize: 11.5 }}>{a.MaPT.trim()}</div>
                        </td>
                        <td>{a.MaCN.trim()}</td>
                        <td>
                          {a.MaGoiDaMua.trim()} <span className="pill">Còn {a.SoBuoiConLai}b</span>
                        </td>
                        <td>{fmtTime(a.NgayGioTap)}</td>
                        <td>
                          <span className={`pill ${statusPillClass(a.TrangThai)}`}>{a.TrangThai}</span>
                          {a.ThoiDiemHuy && (
                            <div className="muted-text" style={{ fontSize: 11, marginTop: 2 }}>
                              Hủy: {fmtTime(a.ThoiDiemHuy)}
                            </div>
                          )}
                        </td>
                        <td style={{ textAlign: 'right' }}>
                          <button
                            type="button"
                            className={`btn sm ${isSelected ? 'emerald' : 'secondary'}`}
                            onClick={() => selectAppointmentForAction(a)}
                          >
                            {isSelected ? '✓ Đang chọn ↑' : 'Chọn xử lý'}
                          </button>
                        </td>
                      </tr>
                    );
                  })}
                  {appointments.length === 0 && (
                    <tr>
                      <td colSpan={8} className="muted-text" style={{ textAlign: 'center', padding: 18 }}>
                        Không có lịch hẹn nào khớp bộ lọc.
                      </td>
                    </tr>
                  )}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {/* =====================================================================
          SUB-TAB 2: CHỐNG DOUBLE-BOOKING (FL-09) & BIÊN HỦY 2H (FL-14)
         ===================================================================== */}
      {subTab === 'race' && (
        <div>
          <div className="workspace-grid">
            {/* Card 1: FL-09 Concurrent Overbooking Race Test */}
            <div className="card">
              <h3>1. Race Test chống Double-booking đồng thời (FL-09 / Vấn đề 2)</h3>
              <p className="sub">
                Bắn 2 request song song (<code>Promise.all</code>) trên DB <strong>{mode}</strong>. Mỗi lần chạy tự reset fixture
                trên DB này (các thao tác demo trước đó trên fixture sẽ mất).
              </p>

              <div style={formGridStyle}>
                <div style={fieldStyle}>
                  <label style={labelStyle}>Khung giờ Case A (2 HV → 1 HLV)</label>
                  <input style={inputStyle} value={raceSlotA} onChange={(e) => setRaceSlotA(e.target.value)} />
                </div>
                <div style={fieldStyle}>
                  <label style={labelStyle}>Khung giờ Case B (1 HV → 2 HLV)</label>
                  <input style={inputStyle} value={raceSlotB} onChange={(e) => setRaceSlotB(e.target.value)} />
                </div>
              </div>

              <div className="btn-row">
                <button className="btn amber" disabled={busy} onClick={() => handleRunRace('A')}>
                  ⚡ Case A: 2 HV tranh NV89001 (#52023)
                </button>
                <button className="btn amber" disabled={busy} onClick={() => handleRunRace('B')}>
                  ⚡ Case B: 1 HV dùng 2 gói đặt 2 HLV (#52024)
                </button>
                <button className="btn secondary" disabled={busy} onClick={() => handleRunRace('C')}>
                  ⚡ Case C: Direct INSERT đụng Filtered Index (#2601)
                </button>
              </div>

              {raceResult && !raceResult.ok && <ResultPanel result={raceResult} />}

              {raceResult?.ok && (
                <div className="result-box">
                  <div className="metrics">
                    <span
                      className={`pill ${
                        raceResult.invariantPassed
                          ? 'ok'
                          : raceResult.successCount === 0
                            ? 'warn'
                            : 'err'
                      }`}
                    >
                      {raceResult.invariantPassed
                        ? '✓ PASS: Đúng 1/2 phiên thành công — Chống đặt trùng chuẩn'
                        : raceResult.successCount === 0
                          ? '⚠ 0/2 phiên thành công (khung giờ đã có lịch hoặc chưa nạp Fixture — bấm Reset Fixture FL-14 rồi chạy lại)'
                          : `✗ FAIL: ${raceResult.successCount}/2 phiên thành công`}
                    </span>
                    <span className={`pill ${raceResult.hasDeadlock ? 'err' : 'ok'}`}>
                      {raceResult.hasDeadlock ? '✗ Deadlock #1205' : '0 Deadlock ✓'}
                    </span>
                    <span className="pill">Case {raceResult.caseType} · Ca {raceResult.slot}</span>
                    <span className="pill">Tổng song song: {raceResult.totalElapsedMs} ms</span>
                  </div>

                  {raceResult.note && (
                    <div style={{ fontSize: 12, color: 'var(--info-text)', marginBottom: 8 }}>{raceResult.note}</div>
                  )}

                  {raceResult.balancesBefore?.length > 0 && raceResult.balancesAfter?.length > 0 && (
                    <div style={{ marginBottom: 10 }}>
                      <div className="muted-text" style={{ fontSize: 12, marginBottom: 4 }}>
                        Đối chiếu số buổi gói PT (chứng minh gói thua không bị trừ buổi):
                      </div>
                      <div className="btn-row">
                        {raceResult.balancesAfter.map((after) => {
                          const before = raceResult.balancesBefore.find(
                            (b) => b.MaGoiDaMua.trim() === after.MaGoiDaMua.trim()
                          );
                          const diff = (after.SoBuoiConLai ?? 0) - (before?.SoBuoiConLai ?? 0);
                          return (
                            <span key={after.MaGoiDaMua} className={`pill ${diff === 0 ? 'ok' : 'warn'}`}>
                              {after.MaGoiDaMua.trim()}: {before?.SoBuoiConLai} → <strong>{after.SoBuoiConLai}</strong>{' '}
                              ({diff === 0 ? 'giữ nguyên ✓' : `${diff} buổi`})
                            </span>
                          );
                        })}
                      </div>
                    </div>
                  )}

                  <div className="compare-grid">
                    <div className="compare-card" style={{ background: 'var(--surface)' }}>
                      <strong style={{ fontSize: 12.5 }}>{raceResult.labelA}</strong>
                      <ResultPanel result={raceResult.sessionA} />
                    </div>
                    <div className="compare-card" style={{ background: 'var(--surface)' }}>
                      <strong style={{ fontSize: 12.5 }}>{raceResult.labelB}</strong>
                      <ResultPanel result={raceResult.sessionB} />
                    </div>
                  </div>
                </div>
              )}
            </div>

            {/* Card 2: KB3.2 Automated 2h00m00s vs 1h59m59s Boundary Demo */}
            <div className="card">
              <h3>2. Demo biên hoàn buổi KB3.2: Đúng 2h00m00s vs 1h59m59s</h3>
              <p className="sub">
                Tự động reset fixture trên DB <strong>{mode}</strong> và chạy trực tiếp 4 bước <code>FL-14 (B3–B6)</code> qua Stored Procedure thật.
              </p>

              <button className="btn emerald" disabled={busy} onClick={handleRunBoundaryDemo}>
                ▶ Chạy chuỗi demo biên hủy 2h00 vs 1h59m59s
              </button>

              {boundaryResult && !boundaryResult.ok && <ResultPanel result={boundaryResult} />}

              {boundaryResult?.ok && (
                <div className="result-box">
                  <div className="metrics">
                    <span className={`pill ${boundaryResult.allPassed ? 'ok' : 'err'}`}>
                      {boundaryResult.allPassed ? '✓ PASS 4/4 bước biên hủy KB3.2' : '✗ Có bước chưa đạt kỳ vọng'}
                    </span>
                    <span className="pill">DB mode: {boundaryResult.mode}</span>
                  </div>

                  <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                    {(boundaryResult.steps || []).map((st) => (
                      <div key={st.id} className="compare-card" style={{ background: 'var(--surface)' }}>
                        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
                          <strong style={{ fontSize: 13, color: 'var(--forest)' }}>{st.title}</strong>
                          <div style={{ display: 'flex', gap: 6 }}>
                            <span className={`pill ${st.passed ? 'ok' : 'err'}`}>
                              {st.passed ? '✓ PASS' : '✗ FAIL'}
                            </span>
                            {typeof st.result?.elapsedMs === 'number' && (
                              <span className="pill">SQL: {st.result.elapsedMs} ms</span>
                            )}
                          </div>
                        </div>
                        <div className="muted-text" style={{ fontSize: 12, marginTop: 4 }}>
                          Kỳ vọng: {st.expected}
                        </div>
                        {st.result?.ok && st.result.rows?.[0] ? (
                          <div className="soft-text" style={{ fontSize: 12.5, marginTop: 6 }}>
                            Trạng thái: <strong>{st.result.rows[0].TrangThai}</strong> ·{' '}
                            Hoàn buổi: <strong className={st.result.rows[0].DaHoanBuoi ? 'ok-text' : 'warn-text'}>{st.result.rows[0].DaHoanBuoi ? 'CÓ (+1 buổi)' : 'KHÔNG (0)'}</strong> ·{' '}
                            Số buổi còn lại: <strong>{st.result.rows[0].SoBuoiConLai}</strong>
                          </div>
                        ) : (
                          <div className="error-banner" style={{ marginTop: 6 }}>
                            <strong>Error #{st.result?.error?.number}: </strong>
                            {st.result?.error?.message}
                          </div>
                        )}
                      </div>
                    ))}
                  </div>
                </div>
              )}
            </div>
          </div>

          {/* Card 3: 1-click KB3.1 Validation Edge Cases */}
          <div className="card">
            <h3>3. Kiểm thử nhanh các ca biên ràng buộc KB3.1 (FL-14 A1–A4, C4 trên DB {mode})</h3>
            <p className="sub">
              Kiểm chứng mã lỗi nghiệp vụ SQL Server (<code>52002</code>, <code>52003</code>, <code>52012</code>, <code>52018</code>, <code>52022</code>) sau khi nạp Fixture FL-14.
            </p>
            <div className="btn-row">
              <button
                className="btn secondary"
                disabled={busy}
                onClick={() =>
                  runBookingEdgeCase('A1. Ca 18:30 không đúng đầu giờ (kỳ vọng #52002)', {
                    maHV: 'HV89000001',
                    maPT: 'NV89002',
                    maCN: 'CN91',
                    maGoiDaMua: 'GM89000001',
                    ngayGioTap: '2026-12-18T18:30:00',
                    thoiDiemDat: '2026-12-12T10:00:00',
                  })
                }
              >
                A1 — Lệch đầu giờ 18:30 (52002)
              </button>
              <button
                className="btn secondary"
                disabled={busy}
                onClick={() =>
                  runBookingEdgeCase('A2. NgayGioTap <= ThoiDiemDat (kỳ vọng #52003)', {
                    maHV: 'HV89000001',
                    maPT: 'NV89002',
                    maCN: 'CN91',
                    maGoiDaMua: 'GM89000001',
                    ngayGioTap: '2026-12-12T10:00:00',
                    thoiDiemDat: '2026-12-12T10:00:00',
                  })
                }
              >
                A2 — Giờ tập ≤ giờ đặt (52003)
              </button>
              <button
                className="btn secondary"
                disabled={busy}
                onClick={() =>
                  runBookingEdgeCase('A3. Ca 22:00 vượt giờ đóng cửa 22:00 (kỳ vọng #52012)', {
                    maHV: 'HV89000001',
                    maPT: 'NV89002',
                    maCN: 'CN91',
                    maGoiDaMua: 'GM89000001',
                    ngayGioTap: '2026-12-18T22:00:00',
                    thoiDiemDat: '2026-12-12T10:00:00',
                  })
                }
              >
                A3 — Ngoài giờ mở cửa 22:00 (52012)
              </button>
              <button
                className="btn secondary"
                disabled={busy}
                onClick={() =>
                  runBookingEdgeCase('A4. Gói GM89000001 chỉ áp dụng CN91 nhưng đặt tại CN92 (kỳ vọng #52018)', {
                    maHV: 'HV89000001',
                    maPT: 'NV89004',
                    maCN: 'CN92',
                    maGoiDaMua: 'GM89000001',
                    ngayGioTap: '2026-12-18T10:00:00',
                    thoiDiemDat: '2026-12-12T10:00:00',
                  })
                }
              >
                A4 — Sai phạm vi MaCNApDung (52018)
              </button>
              <button
                className="btn secondary"
                disabled={busy}
                onClick={() =>
                  runBookingEdgeCase('NV89004 thuộc biên chế CN92 nhưng đặt tại CN91 (kỳ vọng #52022)', {
                    maHV: 'HV89000001',
                    maPT: 'NV89004',
                    maCN: 'CN91',
                    maGoiDaMua: 'GM89000001',
                    ngayGioTap: '2026-12-18T10:00:00',
                    thoiDiemDat: '2026-12-12T10:00:00',
                  })
                }
              >
                BR 52 — HLV sai chi nhánh biên chế (52022)
              </button>
            </div>

            {edgeResult && (
              <div style={{ marginTop: 10 }}>
                <div className="soft-text" style={{ fontSize: 12.5, marginBottom: 4 }}>
                  Kịch bản: <strong>{edgeResult.label}</strong>
                </div>
                <ResultPanel result={edgeResult} />
              </div>
            )}
          </div>
        </div>
      )}

      {/* =====================================================================
          SUB-TAB 3: HOA HỒNG THÁNG (KB4.1), ĐỐI SOÁT (KB4.3*) & SO SÁNH I3
         ===================================================================== */}
      {subTab === 'commission' && (
        <div>
          <div className="card" style={{ marginBottom: 16 }}>
            <h3>KB4.1 & KB4.3* — Hoa hồng tháng PT, Đối soát & So sánh hiệu năng I3</h3>
            <p className="sub">
              Gọi <code>dbo.usp_PT_TinhHoaHongThang</code> (2 tầng kết quả: tách theo chi nhánh buổi tập + tổng thu nhập không cộng lặp <code>LuongCoBan</code>) và <code>dbo.usp_PT_DoiSoatLichSuCongTac</code>.
            </p>

            <div style={formGridStyle}>
              <div style={fieldStyle}>
                <label style={labelStyle}>Năm (@Nam)</label>
                <input
                  type="number"
                  style={inputStyle}
                  value={commFilter.nam}
                  onChange={(e) => setCommFilter({ ...commFilter, nam: Number(e.target.value) })}
                />
              </div>
              <div style={fieldStyle}>
                <label style={labelStyle}>Tháng (@Thang)</label>
                <select
                  style={inputStyle}
                  value={commFilter.thang}
                  onChange={(e) => setCommFilter({ ...commFilter, thang: Number(e.target.value) })}
                >
                  {Array.from({ length: 12 }, (_, i) => i + 1).map((m) => (
                    <option key={m} value={m}>
                      Tháng {m}
                    </option>
                  ))}
                </select>
              </div>
              <div style={fieldStyle}>
                <label style={labelStyle}>Lọc theo HLV (@MaPT — để trống = toàn chuỗi)</label>
                <input
                  style={inputStyle}
                  value={commFilter.maPT}
                  onChange={(e) => setCommFilter({ ...commFilter, maPT: e.target.value })}
                  placeholder="Để trống hoặc VD: NV89001, NV89004, NV89005"
                />
              </div>
            </div>

            <div className="btn-row" style={{ marginBottom: 10 }}>
              <button
                type="button"
                className="btn secondary sm"
                onClick={() => setCommFilter({ nam: 2026, thang: 11, maPT: '' })}
              >
                Toàn chuỗi (11/2026)
              </button>
              <button
                type="button"
                className="btn secondary sm"
                onClick={() => setCommFilter({ nam: 2026, thang: 11, maPT: 'NV89001' })}
              >
                NV89001 (Chuyển CN91→CN92)
              </button>
              <button
                type="button"
                className="btn secondary sm"
                onClick={() => setCommFilter({ nam: 2026, thang: 11, maPT: 'NV89004' })}
              >
                NV89004 (HLV 0 buổi dạy)
              </button>
              <button
                type="button"
                className="btn secondary sm"
                onClick={() => setCommFilter({ nam: 2026, thang: 11, maPT: 'NV89005' })}
              >
                NV89005 (Đổi chức vụ vẫn giữ HH)
              </button>
            </div>

            <div className="btn-row">
              <button className="btn emerald" disabled={busy} onClick={() => handleRunCommission()}>
                Tính hoa hồng tháng (KB4.1 — DB {mode})
              </button>
              <button className="btn secondary" disabled={busy} onClick={() => handleRunReconciliation()}>
                Chạy đối soát công tác (KB4.3* — DB {mode})
              </button>
              <button className="btn" disabled={busy} onClick={handleCompareI3}>
                ⚡ So sánh trực tiếp Baseline vs Tuned (I3 + Logical Reads)
              </button>
            </div>
          </div>

          {/* Side-by-side Baseline vs Tuned (I3) Panel */}
          {compareI3Result && !compareI3Result.ok && (
            <div className="card" style={{ marginBottom: 16 }}>
              <h3>Lỗi đo so sánh Baseline vs Tuned (I3)</h3>
              <ResultPanel result={compareI3Result} />
            </div>
          )}

          {compareI3Result?.ok && (
            <div className="card" style={{ marginBottom: 16, borderColor: 'var(--jade)' }}>
              <h3>Kết quả đo trực tiếp Baseline vs Tuned — Filtered Covering Index I3</h3>
              <p className="sub">
                Kỳ đo: <strong>Tháng {compareI3Result.thang}/{compareI3Result.nam}</strong>
                {compareI3Result.maPT ? ` · HLV: ${compareI3Result.maPT}` : ' · Toàn chuỗi'} · Số đo thực từ SQL Server (<code>hrtime</code> + <code>SET STATISTICS IO ON</code>).
              </p>

              <div className="metrics" style={{ marginBottom: 12 }}>
                {compareI3Result.summary?.kb41PtReadsReductionPct != null && (
                  <span className="pill ok">
                    KB4.1 reads LICH_HEN_PT: giảm <strong>{compareI3Result.summary.kb41PtReadsReductionPct}%</strong>
                  </span>
                )}
                {compareI3Result.summary?.kb43PtReadsReductionPct != null && (
                  <span className="pill ok">
                    KB4.3* reads LICH_HEN_PT: giảm <strong>{compareI3Result.summary.kb43PtReadsReductionPct}%</strong>
                  </span>
                )}
                {compareI3Result.summary?.kb43TotalReadsReductionPct != null && (
                  <span className="pill plat">
                    KB4.3* tổng logical reads: giảm <strong>{compareI3Result.summary.kb43TotalReadsReductionPct}%</strong>
                  </span>
                )}
              </div>

              <div className="compare-grid">
                {['baseline', 'tuned'].map((k) => {
                  const item = compareI3Result[k];
                  return (
                    <div className="compare-card" key={k}>
                      <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 8 }}>
                        <strong style={{ textTransform: 'uppercase', fontSize: 12.5, color: 'var(--forest)' }}>
                          {k} ({item?.database})
                        </strong>
                        <span className={`pill ${item?.hasI3 ? 'ok' : 'warn'}`}>
                          {item?.hasI3 ? 'Có I3 (Covering Seek)' : '0 I3 (Clustered Scan)'}
                        </span>
                      </div>

                      {!item?.ok ? (
                        <div className="error-banner">
                          {item?.error?.message ||
                            item?.kb41?.error?.message ||
                            item?.kb43?.error?.message ||
                            'Không đo được trên DB này.'}
                        </div>
                      ) : (
                        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 10 }}>
                          <div style={subCardBoxStyle}>
                            <div className="muted-text" style={{ fontSize: 11 }}>KB4.1 Hoa hồng tháng</div>
                            <div className={`big-ms ${k === 'tuned' ? 'ok-text' : 'warn-text'}`}>
                              {item.kb41.elapsedMs} ms
                            </div>
                            <div className="soft-text" style={{ fontSize: 12 }}>
                              <code>LICH_HEN_PT</code>: <strong>{item.kb41.lichHenPtReads.toLocaleString('vi-VN')}</strong> reads
                            </div>
                            <div className="muted-text" style={{ fontSize: 11.5 }}>
                              Tổng reads: {item.kb41.totalLogicalReads.toLocaleString('vi-VN')} · {item.kb41.summaryRows} HLV
                            </div>
                          </div>

                          <div style={subCardBoxStyle}>
                            <div className="muted-text" style={{ fontSize: 11 }}>KB4.3* Đối soát công tác</div>
                            <div className={`big-ms ${k === 'tuned' ? 'ok-text' : 'warn-text'}`}>
                              {item.kb43.elapsedMs} ms
                            </div>
                            <div className="soft-text" style={{ fontSize: 12 }}>
                              <code>LICH_HEN_PT</code>: <strong>{item.kb43.lichHenPtReads.toLocaleString('vi-VN')}</strong> reads
                            </div>
                            <div className="muted-text" style={{ fontSize: 11.5 }}>
                              Tổng reads: {item.kb43.totalLogicalReads.toLocaleString('vi-VN')} · {item.kb43.mismatchCount} sai lệch
                            </div>
                          </div>
                        </div>
                      )}
                    </div>
                  );
                })}
              </div>
            </div>
          )}

          {/* KB4.3* Reconciliation Result */}
          {reconResult && (
            <div className="card" style={{ marginBottom: 16 }}>
              <h3>
                Kết quả đối soát lịch sử công tác (KB4.3* — Tháng {reconResult.thang ?? commFilter.thang}/{reconResult.nam ?? commFilter.nam})
              </h3>
              <div className="metrics">
                <span className={`pill ${reconResult.ok && reconResult.mismatchCount === 0 ? 'ok' : 'err'}`}>
                  {reconResult.ok && reconResult.mismatchCount === 0
                    ? '✓ PASS: 0 dòng sai lệch — Mọi buổi hoàn thành khớp 100% LICH_SU_CONG_TAC'
                    : reconResult.ok
                      ? `✗ Phát hiện ${reconResult.mismatchCount} buổi lệch chi nhánh công tác`
                      : `✗ Lỗi SQL #${reconResult.error?.number}`}
                </span>
                <span className="pill">DB: {reconResult.database}</span>
                <span className="pill">SQL: <strong>{reconResult.elapsedMs} ms</strong></span>
                <span className="pill">API RTT: {reconResult.clientMs} ms</span>
              </div>
              {(!reconResult.ok || reconResult.mismatchCount > 0) && <ResultPanel result={reconResult} />}
            </div>
          )}

          {/* KB4.1 Two-Tier Commission Results */}
          {commResult && (
            <div className="card">
              <h3>
                Kết quả KB4.1 — Hoa hồng & Thu nhập tháng {commResult.thang ?? commFilter.thang}/{commResult.nam ?? commFilter.nam}
              </h3>
              <div className="metrics" style={{ marginBottom: 12 }}>
                <span className={`pill ${commResult.ok ? 'ok' : 'err'}`}>
                  {commResult.ok ? '✓ Thành công' : `✗ Lỗi #${commResult.error?.number}`}
                </span>
                <span className="pill">DB: {commResult.database}</span>
                <span className="pill">SQL: <strong>{commResult.elapsedMs} ms</strong></span>
                <span className="pill">API RTT: {commResult.clientMs} ms</span>
                {commResult.ok && (
                  <>
                    <span className="pill plat">Tổng buổi: <strong>{commTotals.sessions.toLocaleString('vi-VN')}</strong></span>
                    <span className="pill gold">Tổng hoa hồng: <strong>{fmtMoney(commTotals.commission)}</strong></span>
                    <span className="pill ok">Tổng thu nhập: <strong>{fmtMoney(commTotals.income)}</strong></span>
                  </>
                )}
              </div>

              {!commResult.ok ? (
                <div className="error-banner">{commResult.error?.message}</div>
              ) : (
                <div style={{ display: 'flex', flexDirection: 'column', gap: 18 }}>
                  {/* Tier 1: Branch Breakdown */}
                  <div>
                    <h4 style={{ margin: '0 0 6px', fontSize: 14, color: 'var(--forest)' }}>
                      Tầng 1 — Chi tiết hoa hồng theo (HLV, Chi nhánh tổ chức buổi tập) ({commResult.branchBreakdown?.length || 0} dòng)
                    </h4>
                    <div className="table-wrap" style={{ maxHeight: 300, overflowY: 'auto' }}>
                      <table>
                        <thead>
                          <tr>
                            <th>Mã PT</th>
                            <th>Họ tên HLV</th>
                            <th>Chi nhánh buổi tập</th>
                            <th>Số buổi</th>
                            <th>Hoa hồng tại CN</th>
                          </tr>
                        </thead>
                        <tbody>
                          {(commResult.branchBreakdown || []).map((row, idx) => (
                            <tr key={`${row.MaPT}-${row.MaCN}-${idx}`}>
                              <td><strong>{row.MaPT.trim()}</strong></td>
                              <td>{row.HoTen}</td>
                              <td>{row.MaCN.trim()} — {row.TenCN}</td>
                              <td><strong>{row.SoBuoiCN}</strong></td>
                              <td className="ok-text" style={{ fontWeight: 600 }}>{fmtMoney(row.HoaHongCN)}</td>
                            </tr>
                          ))}
                          {(!commResult.branchBreakdown || commResult.branchBreakdown.length === 0) && (
                            <tr>
                              <td colSpan={5} className="muted-text" style={{ textAlign: 'center', padding: 14 }}>
                                Không có buổi hoàn thành nào trong tháng này (HLV 0 buổi vẫn xuất hiện ở Tầng 2).
                              </td>
                            </tr>
                          )}
                        </tbody>
                      </table>
                    </div>
                  </div>

                  {/* Tier 2: Total Monthly Income */}
                  <div>
                    <h4 style={{ margin: '0 0 6px', fontSize: 14, color: 'var(--forest)' }}>
                      Tầng 2 — Tổng thu nhập tháng = Lương cơ bản + Tổng hoa hồng ({commResult.monthlySummary?.length || 0} nhân sự)
                    </h4>
                    <div className="table-wrap" style={{ maxHeight: 360, overflowY: 'auto' }}>
                      <table>
                        <thead>
                          <tr>
                            <th>Mã NV</th>
                            <th>Họ tên</th>
                            <th>Chức vụ</th>
                            <th>CN hiện tại</th>
                            <th>Lương cơ bản</th>
                            <th>Tổng buổi</th>
                            <th>Tổng hoa hồng</th>
                            <th>Tổng thu nhập</th>
                          </tr>
                        </thead>
                        <tbody>
                          {(commResult.monthlySummary || []).map((row) => (
                            <tr key={row.MaNV}>
                              <td><strong>{row.MaNV.trim()}</strong></td>
                              <td>
                                {row.HoTen}
                                {row.TongBuoiThang === 0 && (
                                  <span className="pill warn" style={{ marginLeft: 6 }}>0 buổi</span>
                                )}
                                {row.ChucVu !== 'HLV' && row.TongBuoiThang > 0 && (
                                  <span className="pill plat" style={{ marginLeft: 6 }}>Đổi chức vụ (BR 66)</span>
                                )}
                              </td>
                              <td>{row.ChucVu}</td>
                              <td>{row.ChiNhanhHienTai?.trim() || '—'}</td>
                              <td>{fmtMoney(row.LuongCoBan)}</td>
                              <td><strong>{row.TongBuoiThang}</strong></td>
                              <td className="warn-text" style={{ fontWeight: 600 }}>{fmtMoney(row.TongHoaHong)}</td>
                              <td className="ok-text" style={{ fontWeight: 700 }}>{fmtMoney(row.TongThuNhapThang)}</td>
                            </tr>
                          ))}
                        </tbody>
                      </table>
                    </div>
                  </div>
                </div>
              )}
            </div>
          )}
        </div>
      )}

      {/* =====================================================================
          SUB-TAB 4: ĐIỀU CHUYỂN NHÂN SỰ (KB4.2) & LỊCH SỬ CÔNG TÁC
         ===================================================================== */}
      {subTab === 'hr' && (
        <div className="ops-grid">
          {/* Left: Staff Directory */}
          <div className="card">
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: 8, marginBottom: 10 }}>
              <div>
                <h3>Danh sách nhân sự ({Math.min(filteredStaff.length, 50)}/{filteredStaff.length})</h3>
                <p className="sub" style={{ marginBottom: 0 }}>Bấm vào nhân viên để xem <code>LICH_SU_CONG_TAC</code> và lịch PT tồn đọng</p>
              </div>
              <label className="soft-text" style={{ display: 'flex', alignItems: 'center', gap: 6, fontSize: 12.5, cursor: 'pointer' }}>
                <input
                  type="checkbox"
                  checked={staffFixtureOnly}
                  onChange={(e) => setStaffFixtureOnly(e.target.checked)}
                />
                Chỉ Fixture (NV89*)
              </label>
            </div>

            <div className="search-row">
              <input
                value={staffSearch}
                onChange={(e) => setStaffSearch(e.target.value)}
                placeholder="Tìm theo Mã NV, Họ tên, Chi nhánh, Chức vụ..."
              />
            </div>

            <div className="table-wrap" style={{ maxHeight: 540, overflowY: 'auto' }}>
              <table>
                <thead>
                  <tr>
                    <th>Nhân viên</th>
                    <th>Chức vụ</th>
                    <th>CN hiện tại</th>
                    <th>Lịch Đã đặt</th>
                    <th></th>
                  </tr>
                </thead>
                <tbody>
                  {filteredStaff.slice(0, 50).map((s) => {
                    const id = s.MaNV.trim();
                    const isSel = selectedStaff === id;
                    return (
                      <tr
                        key={id}
                        style={isSel ? { background: 'var(--ok-bg)' } : undefined}
                      >
                        <td>
                          <button type="button" className="link-btn" onClick={() => loadStaffDetail(id)}>
                            <strong>{s.HoTen}</strong>
                          </button>
                          <div className="muted-text" style={{ fontSize: 11.5 }}>
                            {id} · {s.SDT}
                            {s.LaQuanLyCN === 1 && <span className="pill gold" style={{ marginLeft: 6 }}>QL CN</span>}
                          </div>
                        </td>
                        <td>{s.ChucVu}</td>
                        <td>
                          <strong>{s.ChiNhanhHienTai?.trim() || '—'}</strong>
                        </td>
                        <td>
                          {s.SoLichDaDat > 0 ? (
                            <span className="pill warn">{s.SoLichDaDat} lịch</span>
                          ) : (
                            <span className="pill">0</span>
                          )}
                        </td>
                        <td style={{ textAlign: 'right' }}>
                          <button
                            type="button"
                            className={`btn sm ${isSel ? 'emerald' : 'secondary'}`}
                            onClick={() => loadStaffDetail(id)}
                          >
                            {isSel ? '✓ Đang xem' : 'Chi tiết'}
                          </button>
                        </td>
                      </tr>
                    );
                  })}
                </tbody>
              </table>
            </div>
          </div>

          {/* Right: Transfer Form + FL-14 Walkthrough + Staff Timeline */}
          <div style={{ display: 'flex', flexDirection: 'column', gap: 16 }}>
            <div className="card">
              <h3>KB4.2 — Điều chuyển chi nhánh nhân sự</h3>
              <p className="sub">
                Gọi <code>dbo.usp_NhanVien_DieuChuyenChiNhanh</code> · Đóng đợt cũ, mở đợt mới, cập nhật <code>ChiNhanhHienTai</code> và gỡ <code>MaNVQuanLy</code> trong 1 giao dịch nguyên tử.
              </p>

              {/* FL-14 C1-C9 Quick Walkthrough Buttons */}
              <div style={{ marginBottom: 12 }}>
                <div className="muted-text" style={{ fontSize: 11.5, fontWeight: 600, marginBottom: 6 }}>
                  Chuỗi demo FL-14 (C1 → C2 → C3 → C5 → C9):
                </div>
                <div className="btn-row">
                  <button
                    type="button"
                    className="btn secondary sm"
                    disabled={busy}
                    onClick={() =>
                      runTransferPreset({
                        maNV: 'NV89001',
                        maCNMoi: 'CN92',
                        thoiDiemChuyen: '2026-11-15T12:00:00',
                      })
                    }
                  >
                    C1: Thử chuyển NV89001 (Chặn #52086)
                  </button>
                  <button
                    type="button"
                    className="btn secondary sm"
                    disabled={busy}
                    onClick={() => handleInlineReassign('LH89000003', 'NV89002')}
                  >
                    C2: Chuyển giao LH89000003 → NV89002
                  </button>
                  <button
                    type="button"
                    className="btn emerald sm"
                    disabled={busy}
                    onClick={() =>
                      runTransferPreset({
                        maNV: 'NV89001',
                        maCNMoi: 'CN92',
                        thoiDiemChuyen: '2026-11-15T12:00:00',
                      })
                    }
                  >
                    C3: Chuyển NV89001 → CN92 (OK ✓)
                  </button>
                  <button
                    type="button"
                    className="btn secondary sm"
                    disabled={busy}
                    onClick={() =>
                      runTransferPreset({
                        maNV: 'NV89001',
                        maCNMoi: 'CN91',
                        thoiDiemChuyen: '2026-11-10T00:00:00',
                      })
                    }
                  >
                    C5: Lùi ngày 10/11 (Chặn #52087)
                  </button>
                  <button
                    type="button"
                    className="btn amber sm"
                    disabled={busy}
                    onClick={() =>
                      runTransferPreset({
                        maNV: 'NV89003',
                        maCNMoi: 'CN92',
                        thoiDiemChuyen: '2026-12-12T11:00:00',
                      })
                    }
                  >
                    C9: Chuyển QL NV89003 (Gỡ MaNVQuanLy)
                  </button>
                </div>
              </div>

              <form onSubmit={handleTransferSubmit}>
                <div style={formGridStyle}>
                  <div style={fieldStyle}>
                    <label style={labelStyle}>Mã nhân viên (@MaNV)</label>
                    <input
                      style={inputStyle}
                      value={transferForm.maNV}
                      onChange={(e) => {
                        const nextMaNV = e.target.value;
                        const nextIsFx = nextMaNV.trim().toUpperCase().startsWith('NV89');
                        setTransferForm((prev) => {
                          const backToFx = nextIsFx && !prev.maNV.trim().toUpperCase().startsWith('NV89');
                          let nextCN = backToFx ? 'CN92' : prev.maCNMoi;
                          if (!nextIsFx && ['CN91', 'CN92'].includes(nextCN.trim().toUpperCase())) {
                            const safeBranch = activeBranches.find(
                              (b) => !['CN91', 'CN92'].includes(b.MaCN.trim())
                            );
                            nextCN = safeBranch?.MaCN.trim() || '';
                          }
                          return {
                            ...prev,
                            maNV: nextMaNV,
                            maCNMoi: nextCN,
                            useCustomTime: nextIsFx && (backToFx || prev.useCustomTime),
                          };
                        });
                      }}
                    />
                  </div>
                  <div style={fieldStyle}>
                    <label style={labelStyle}>Chi nhánh đích (@MaCNMoi)</label>
                    <select
                      style={inputStyle}
                      value={transferForm.maCNMoi}
                      onChange={(e) => setTransferForm({ ...transferForm, maCNMoi: e.target.value })}
                    >
                      {transferForm.maCNMoi &&
                        !transferTargetBranches.some((b) => b.MaCN.trim() === transferForm.maCNMoi) && (
                          <option value={transferForm.maCNMoi}>
                            {transferForm.maCNMoi} (chưa có — cần Reset Fixture)
                          </option>
                        )}
                      {transferTargetBranches.map((b) => (
                        <option key={b.MaCN} value={b.MaCN.trim()}>
                          {b.MaCN.trim()} — {b.TenCN}
                        </option>
                      ))}
                    </select>
                  </div>
                </div>

                <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 10, marginBottom: 12 }}>
                  <label
                    className="soft-text"
                    style={{
                      display: 'flex',
                      alignItems: 'center',
                      gap: 6,
                      fontSize: 12.5,
                      cursor: isFixtureTransferEmp ? 'pointer' : 'not-allowed',
                      opacity: isFixtureTransferEmp ? 1 : 0.75,
                    }}
                  >
                    <input
                      type="checkbox"
                      disabled={!isFixtureTransferEmp}
                      checked={isFixtureTransferEmp && transferForm.useCustomTime}
                      onChange={(e) => setTransferForm({ ...transferForm, useCustomTime: e.target.checked })}
                    />
                    {isFixtureTransferEmp ? (
                      <>
                        Chỉ định mốc snapshot (@ThoiDiemChuyen; bỏ chọn = <code>SYSDATETIME()</code>)
                      </>
                    ) : (
                      <>
                        Nhân viên vận hành luôn dùng <code>SYSDATETIME()</code> (mốc snapshot chỉ bật cho <code>NV89*</code>)
                      </>
                    )}
                  </label>
                  {isFixtureTransferEmp && transferForm.useCustomTime && (
                    <input
                      style={{ ...inputStyle, width: 205 }}
                      value={transferForm.thoiDiemChuyen}
                      onChange={(e) => setTransferForm({ ...transferForm, thoiDiemChuyen: e.target.value })}
                      placeholder="2026-11-15T12:00:00"
                    />
                  )}
                </div>

                <div className="btn-row">
                  <button className="btn" type="submit" disabled={busy}>
                    ⇄ Thực hiện điều chuyển (KB4.2)
                  </button>
                  <button
                    type="button"
                    className="btn secondary"
                    disabled={busy}
                    onClick={() => {
                      const nextFilter = { nam: 2026, thang: 11, maPT: transferForm.maNV };
                      setCommFilter(nextFilter);
                      setSubTab('commission');
                      handleRunReconciliation(nextFilter);
                    }}
                  >
                    Đối soát KB4.3* cho {transferForm.maNV}
                  </button>
                </div>
              </form>

              <ResultPanel result={transferResult} />
              {hrReassignResult && (
                <div style={{ marginTop: 10 }}>
                  <div style={{ fontSize: 12, color: 'var(--info-text)', marginBottom: 4 }}>Kết quả chuyển giao PT (KB3.3*):</div>
                  <ResultPanel result={hrReassignResult} />
                </div>
              )}
            </div>

            {/* Staff History & Pending Appointments Card */}
            {staffDetail?.employee && (
              <div className="card">
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: 8, marginBottom: 10 }}>
                  <div>
                    <h3>{staffDetail.employee.HoTen} ({staffDetail.employee.MaNV.trim()})</h3>
                    <p className="sub" style={{ marginBottom: 0 }}>
                      {staffDetail.employee.ChucVu} · CN hiện tại: <strong>{staffDetail.employee.ChiNhanhHienTai?.trim()}</strong> ({staffDetail.employee.TenCN}) · Lương CB: {fmtMoney(staffDetail.employee.LuongCoBan)}
                    </p>
                  </div>
                  <div style={{ display: 'flex', gap: 6 }}>
                    <span className={`pill ${statusPillClass(staffDetail.employee.TrangThaiLamViec)}`}>
                      {staffDetail.employee.TrangThaiLamViec}
                    </span>
                    {(staffDetail.managedBranches || []).map((mb) => (
                      <span key={mb.MaCN} className="pill gold">
                        Quản lý {mb.MaCN.trim()}
                      </span>
                    ))}
                  </div>
                </div>

                {/* Work History Timeline */}
                <h4 style={{ margin: '0 0 6px', fontSize: 13, color: 'var(--forest)' }}>Lịch sử công tác (<code>LICH_SU_CONG_TAC</code>)</h4>
                <div className="table-wrap" style={{ marginBottom: 14 }}>
                  <table>
                    <thead>
                      <tr>
                        <th>Mã đợt</th>
                        <th>Chi nhánh</th>
                        <th>Từ lúc</th>
                        <th>Đến lúc</th>
                      </tr>
                    </thead>
                    <tbody>
                      {(staffDetail.history || []).map((h) => (
                        <tr key={h.MaDot}>
                          <td><strong>{h.MaDot.trim()}</strong></td>
                          <td>{h.MaCN.trim()} — {h.TenCN}</td>
                          <td>{fmtTime(h.TuLuc)}</td>
                          <td>
                            {h.DenLuc ? fmtTime(h.DenLuc) : <span className="pill ok">Đang mở (NULL)</span>}
                          </td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>

                {/* Pending PT Appointments blocking transfer */}
                <h4 style={{ margin: '0 0 6px', fontSize: 13, color: 'var(--forest)' }}>
                  Lịch PT <code>Đã đặt</code> đang phụ trách ({staffDetail.pendingAppointments?.length || 0})
                </h4>
                {(!staffDetail.pendingAppointments || staffDetail.pendingAppointments.length === 0) ? (
                  <div className="ok-text" style={{ fontSize: 12.5, fontWeight: 600 }}>
                    ✓ Không còn lịch Đã đặt nào chặn điều chuyển.
                  </div>
                ) : (
                  <div>
                    <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginBottom: 8, flexWrap: 'wrap' }}>
                      <span className="muted-text" style={{ fontSize: 12 }}>HLV nhận chuyển giao nhanh:</span>
                      <select
                        style={{ ...inputStyle, width: 'auto', padding: '5px 8px', fontSize: 12 }}
                        value={inlineReassignPt}
                        onChange={(e) => setInlineReassignPt(e.target.value)}
                      >
                        {inlineReassignPt &&
                          !trainers.some(
                            (t) =>
                              t.MaNV.trim() !== staffDetail.employee.MaNV.trim() &&
                              t.MaNV.trim() === inlineReassignPt
                          ) && (
                            <option value={inlineReassignPt}>{inlineReassignPt} (chưa có — cần Reset Fixture)</option>
                          )}
                        {trainers
                          .filter((t) => t.MaNV.trim() !== staffDetail.employee.MaNV.trim())
                          .map((t) => (
                            <option key={t.MaNV} value={t.MaNV.trim()}>
                              {t.MaNV.trim()} — {t.HoTen} ({t.ChiNhanhHienTai?.trim()})
                            </option>
                          ))}
                      </select>
                    </div>
                    <div className="table-wrap">
                      <table>
                        <thead>
                          <tr>
                            <th>Mã lịch</th>
                            <th>Hội viên</th>
                            <th>CN</th>
                            <th>Giờ tập</th>
                            <th></th>
                          </tr>
                        </thead>
                        <tbody>
                          {staffDetail.pendingAppointments.map((p) => (
                            <tr key={p.MaLichHen}>
                              <td><strong>{p.MaLichHen.trim()}</strong></td>
                              <td>{p.TenHV} ({p.MaHV.trim()})</td>
                              <td>{p.MaCN.trim()}</td>
                              <td>{fmtTime(p.NgayGioTap)}</td>
                              <td style={{ textAlign: 'right' }}>
                                <button
                                  type="button"
                                  className="btn secondary sm"
                                  disabled={busy}
                                  onClick={() => handleInlineReassign(p.MaLichHen.trim(), inlineReassignPt)}
                                >
                                  Chuyển giao → {inlineReassignPt}
                                </button>
                              </td>
                            </tr>
                          ))}
                        </tbody>
                      </table>
                    </div>
                  </div>
                )}
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
