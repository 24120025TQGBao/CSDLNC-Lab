import React, { useCallback, useEffect, useRef, useState } from 'react';
import { apiRequest } from '../api';
import './BillingTab.css';

const VIEWS = [
  { id: 'kb7', label: 'Thanh toán', ma: 'KB7' },
  { id: 'kb8', label: 'Hủy hóa đơn', ma: 'KB8' },
  { id: 'kb9', label: 'Xét hạng đêm', ma: 'KB9' },
  { id: 'tracuu', label: 'Tra cứu', ma: 'BL-TV1, BL-TV5' },
];
// Việc người dùng nên làm tiếp khi thủ tục trả lỗi.
const CACH_XU_LY = {
  51006: 'Nhập số điểm nhỏ hơn hoặc bằng số điểm hiện có.',
  51007: 'Giảm số điểm dùng, hoặc bấm "Dùng tối đa".',
  51008: 'Nhập thêm hàng cho chi nhánh, hoặc lập hóa đơn khác với số lượng ít hơn.',
  51011: 'Đợi xét hạng chạy xong rồi bấm lại.',
  51012: 'Mở khóa hội viên trước, rồi thu tiền lại.',
  51022: 'Chọn hóa đơn đã thanh toán.',
  51023: 'Chọn quản lý đang làm ở chi nhánh của hóa đơn.',
  51024: 'Hóa đơn này giữ nguyên. Chọn hóa đơn thanh toán trong vòng 7 ngày.',
  51026: 'Hóa đơn này giữ nguyên. Chọn hóa đơn có gói chưa dùng.',
};
const HINH_THUC = ['Tiền mặt', 'VNPay', 'Thẻ'];
const PHAN_TRAM_HANG = { Gold: 5, Platinum: 10 };
const MOC_GOLD = 20000000;
const MOC_PLATINUM = 50000000;

const tien = (v) => (v == null ? '—' : `${Number(v).toLocaleString('vi-VN')} đ`);
const so = (v) => (v == null ? '—' : Number(v).toLocaleString('vi-VN'));
const ms = (v) => (v == null ? '—' : `${Number(v).toLocaleString('vi-VN', { maximumFractionDigits: 2 })} ms`);
const gio = (v) => (v ? String(v).replace('T', ' ').slice(0, 19) : '—');
const gon = (v) => (v ? String(v).trim() : '');
const post = (path, body) => apiRequest(path, { method: 'POST', body });

function Nut({ dangChay, className = '', children, ...rest }) {
  return (
    <button type="button" className={`btn ${className}`} aria-busy={dangChay || undefined} {...rest}>
      {dangChay && <span className="bl-quayvong" aria-hidden="true" />}
      {children}
    </button>
  );
}

function HangPill({ hang }) {
  if (!hang) return null;
  return <span className={`pill ${hang === 'Platinum' ? 'plat' : hang === 'Gold' ? 'gold' : ''}`}>{hang}</span>;
}

function Loi({ r }) {
  if (!r || r.ok) return null;
  return (
    <div className="error-banner" role="alert">
      {r.error?.number ? <strong>Lỗi {r.error.number}: </strong> : null}
      {r.error?.message || 'Không gọi được API. Kiểm tra API đang chạy ở cổng 4000 rồi thử lại.'}
      {CACH_XU_LY[r.error?.number] ? ` ${CACH_XU_LY[r.error.number]}` : ''}
    </div>
  );
}

function Bar({ ten, kq, max, fast }) {
  return (
    <div className={`bl-bar ${fast ? 'fast' : ''}`}>
      <span>{ten}</span>
      <div className="track"><div className="fill" style={{ width: `${(kq.trungVi / max) * 100}%` }} /></div>
      <div>
        <strong>{ms(kq.trungVi)}</strong>
        <small>{Number(kq.min).toLocaleString('vi-VN', { maximumFractionDigits: 2 })} đến {ms(kq.max)}</small>
      </div>
    </div>
  );
}

function SoSanh({ cham, nhanh, tenCham, tenNhanh }) {
  const max = Math.max(cham.trungVi, nhanh.trungVi);
  const hon = cham.trungVi > nhanh.trungVi;
  return (
    <div>
      <p className={`bl-lan ${hon ? '' : 'kem'}`}>
        {hon
          ? `${tenNhanh} nhanh hơn ${(cham.trungVi / nhanh.trungVi).toLocaleString('vi-VN', { maximumFractionDigits: 1 })} lần`
          : 'Lần đo này chưa thấy nhanh hơn. Bộ dữ liệu nhỏ (smoke) hoặc máy đang bận sẽ cho kết quả như vậy.'}
      </p>
      <Bar ten={tenCham} kq={cham} max={max} />
      <Bar ten={tenNhanh} kq={nhanh} max={max} fast />
    </div>
  );
}

// So ảnh chụp trước/sau thành từng dòng để hiện đủ những gì giao dịch đã đổi.
function dongSoSanh(truoc, sau) {
  if (!truoc?.hoaDon || !sau?.hoaDon) return [];
  const dong = [['Trạng thái hóa đơn', truoc.hoaDon.TrangThai, sau.hoaDon.TrangThai]];
  truoc.tonKho.forEach((t, i) => {
    dong.push([`Tồn kho ${t.TenSP}`, so(t.SoLuongTon), so(sau.tonKho[i]?.SoLuongTon)]);
  });
  const goi = (a) => a.goi.map((g) => `${gon(g.TenGoi)}: ${g.TrangThai}`).join('; ') || 'Chưa có gói';
  if (truoc.goi.length || sau.goi.length) dong.push(['Gói đã mua', goi(truoc), goi(sau)]);
  if (truoc.hoaDon.MaHV) {
    dong.push(['Điểm hiện có', so(truoc.hoaDon.DiemHienCo), so(sau.hoaDon.DiemHienCo)]);
    const but = (a) => a.diem.map((d) => `${d.Loai} ${d.SoDiem > 0 ? '+' : ''}${d.SoDiem}`).join('; ') || 'Chưa có';
    dong.push(['Bút toán điểm của hóa đơn', but(truoc), but(sau)]);
    dong.push(['Chi tiêu 12 tháng', tien(truoc.hoaDon.ChiTieu12Thang), tien(sau.hoaDon.ChiTieu12Thang)]);
    dong.push(['Hạng hội viên', truoc.hoaDon.HangHoiVien, sau.hoaDon.HangHoiVien]);
  }
  dong.push(['Doanh thu ngày của chi nhánh', tien(truoc.doanhThu?.DoanhThu || 0), tien(sau.doanhThu?.DoanhThu || 0)]);
  return dong;
}

function TacDong({ truoc, sau }) {
  const dong = dongSoSanh(truoc, sau);
  const doi = dong.filter(([, a, b]) => a !== b);
  const giu = dong.filter(([, a, b]) => a === b);
  return (
    <>
      {doi.length > 0 && (
        <ul className="bl-doi">
          {doi.map(([ten, a, b]) => (
            <li key={ten}>
              <span className="ten">{ten}</span>
              <span className="gt">
                <span>{a}</span>
                <svg width="14" height="9" viewBox="0 0 16 10" role="img" aria-label="thành"><path d="M0 5h13M9 1l5 4-5 4" fill="none" stroke="currentColor" strokeWidth="1.8" /></svg>
                <b>{b}</b>
              </span>
            </li>
          ))}
        </ul>
      )}
      {giu.length > 0 && (
        <details className="bl-giu" open={doi.length === 0}>
          <summary>{doi.length ? `${giu.length} mục giữ nguyên` : 'Không có gì thay đổi'}</summary>
          <ul className="bl-doi" style={{ marginTop: 0 }}>
            {giu.map(([ten, a]) => <li key={ten}><span className="ten">{ten}</span><span className="gt">{a}</span></li>)}
          </ul>
        </details>
      )}
    </>
  );
}

function ThoiGian({ r }) {
  return (
    <div className="bl-pills">
      <span className="pill">SQL: <strong>{ms(r.elapsedMs)}</strong></span>
      <span className="pill">{r.database}</span>
    </div>
  );
}

function TheHoiVien({ hoaDon: h, hangCu }) {
  if (!h.MaHV) {
    return (
      <div className="bl-the vang-lai">
        <strong>Khách vãng lai</strong>
        <span>Mua sản phẩm, không tích điểm</span>
      </div>
    );
  }
  const hang = h.HangHoiVien;
  const tong = Number(h.ChiTieu12Thang) || 0;
  // Nửa đầu thanh là đường lên Gold, nửa sau là đường lên Platinum.
  const phan = tong < MOC_GOLD ? (tong / MOC_GOLD) / 2 : Math.min(1, 0.5 + (tong - MOC_GOLD) / (MOC_PLATINUM - MOC_GOLD) / 2);
  const duoi = (hang === 'Gold' && tong < MOC_GOLD) || (hang === 'Platinum' && tong < MOC_PLATINUM);
  let loi = 'đang ở hạng cao nhất.';
  if (duoi) loi = `đã xuống dưới mức ${hang}. Hạng sẽ được xét lại đêm nay.`;
  else if (hang === 'Silver') loi = tong >= MOC_GOLD ? 'đã đủ lên Gold, chờ xét hạng.' : `còn ${tien(MOC_GOLD - tong)} nữa lên Gold.`;
  else if (hang === 'Gold') loi = tong >= MOC_PLATINUM ? 'đã đủ lên Platinum, chờ xét hạng.' : `còn ${tien(MOC_PLATINUM - tong)} nữa lên Platinum.`;
  return (
    <>
      <div className={`bl-the h-${hang.toLowerCase()} ${hangCu && hangCu !== hang ? 'len-hang' : ''}`}>
        {['Silver', 'Gold', 'Platinum'].map((x) => <span key={x} className={`bl-the-nen ${x.toLowerCase()} ${x === hang ? 'hien' : ''}`} />)}
        <div className="bl-the-dau">
          <span>FitLife Hub</span>
          <strong>{hang}</strong>
        </div>
        <div className="bl-the-ten">{h.HoTen}</div>
        <div className="bl-the-so"><span>{gon(h.MaHV)}</span><span>{so(h.DiemHienCo)} điểm</span></div>
        <div className="bl-moc" aria-hidden="true"><i style={{ transform: `scaleX(${phan})` }} /></div>
      </div>
      <p className="bl-moc-loi">
        {h.TrangThaiHV !== 'Đang hoạt động' && <><span className="pill err">{h.TrangThaiHV}</span>{' '}</>}
        Chi tiêu 12 tháng <strong>{tien(tong)}</strong>, {loi}
      </p>
    </>
  );
}

function ChonHoaDon({ kb, overview, dangChon, onChon }) {
  const [ma, setMa] = useState('');
  const kichBan = overview?.coFixture ? overview.kichBan.filter((k) => k.kb === kb) : [];
  const khac = (kb === 'KB7' ? overview?.cho : overview?.coTheHuy) || [];
  const dau = kichBan[0];

  // Mở sẵn tình huống đầu tiên để màn hình không trống.
  useEffect(() => {
    if (!dangChon && dau) onChon(dau.maHD, dau);
  }, [dau?.maHD]); // eslint-disable-line react-hooks/exhaustive-deps

  return (
    <div className="bl-chonhd">
      <div className="bl-tinhhuong" role="group" aria-label="Tình huống demo">
        {overview && !overview.coFixture && <p className="bl-muted">Chưa có dữ liệu demo. Bấm "Tạo lại dữ liệu demo" ở góc trên.</p>}
        {kichBan.map((k) => (
          <button key={k.maHD} type="button" aria-pressed={dangChon === k.maHD} className={`bl-item ${dangChon === k.maHD ? 'active' : ''}`} onClick={() => onChon(k.maHD, k)}>{k.nhan}</button>
        ))}
      </div>
      <form className="bl-khac" onSubmit={(e) => { e.preventDefault(); if (ma.trim()) onChon(ma.trim().toUpperCase()); }}>
        <input aria-label="Mã hóa đơn khác" list={`bl-ds-${kb}`} value={ma} placeholder="Mã hóa đơn khác" maxLength={10} onChange={(e) => setMa(e.target.value)} />
        <datalist id={`bl-ds-${kb}`}>
          {khac.map((h) => <option key={h.MaHD} value={gon(h.MaHD)}>{`${h.HoTen || 'Khách vãng lai'}, ${tien(h.TongTien)}`}</option>)}
        </datalist>
        <button className="btn secondary" type="submit">Mở</button>
      </form>
    </div>
  );
}

function tinhTien(ct, diemDung) {
  const h = ct.hoaDon;
  const cho = h.TrangThai === 'Chờ thanh toán';
  const tyLe = cho ? PHAN_TRAM_HANG[h.HangHoiVien] || 0 : 0;
  const tong = ct.dong.reduce((s, d) => s + d.SoLuong * d.DonGiaChot, 0);
  const giamHang = ct.dong.reduce((s, d) => s + (d.LoaiDong === 'SP' ? Math.floor((d.SoLuong * d.DonGiaChot * tyLe) / 100) : 0), 0);
  const diemToiDa = h.MaHV ? Math.min(h.DiemHienCo, Math.floor(tong / 2000), Math.floor((tong - giamHang) / 1000)) : 0;
  // Số điểm nhập sai thì chưa trừ vào tiền; ô nhập và thủ tục sẽ báo lỗi.
  const diem = Number(diemDung) || 0;
  const giamDiem = cho && diem > 0 && diem <= diemToiDa ? diem * 1000 : 0;
  return { cho, tyLe, tong, giamHang, giamDiem, diemToiDa, thu: cho ? tong - giamHang - giamDiem : tong - h.GiamGia };
}

function PhieuHoaDon({ ct, diemDung = 0, children }) {
  const h = ct.hoaDon;
  const t = tinhTien(ct, diemDung);
  const ton = new Map(ct.tonKho.map((x) => [gon(x.MaSP), x.SoLuongTon]));
  return (
    <div className="bl-phieu">
      <div className="bl-phieu-dau">
        <div>
          <h3>Hóa đơn {gon(h.MaHD)}</h3>
          <p className="bl-muted">Chi nhánh {gon(h.MaCN)}, {h.NgayThanhToan ? 'thu' : 'lập'} lúc {gio(h.NgayThanhToan || h.NgayLap)}</p>
        </div>
        <span className={`pill ${t.cho ? 'warn' : h.TrangThai === 'Đã hủy' ? 'err' : 'ok'}`}>{h.TrangThai}</span>
      </div>
      {ct.dong.map((d) => {
        const con = ton.get(gon(d.Ma));
        const thieu = t.cho && con != null && con < d.SoLuong;
        return (
          <div className="bl-dong" key={d.MaDong}>
            <b>{d.Ten}</b><span>{tien(d.SoLuong * d.DonGiaChot)}</span>
            <small className={thieu ? 'thieu' : ''}>
              {d.LoaiDong === 'SP' ? `${so(d.SoLuong)} x ${tien(d.DonGiaChot)}, kho còn ${so(con)}` : 'Gói dịch vụ'}
            </small>
          </div>
        );
      })}
      <div className="bl-tong">
        {t.tong !== t.thu && <div><span>Tổng tiền</span><span>{tien(t.tong)}</span></div>}
        {t.cho && t.giamHang > 0 && <div><span>Hạng {h.HangHoiVien} giảm {t.tyLe}% sản phẩm</span><span>−{tien(t.giamHang)}</span></div>}
        {t.cho && t.giamDiem > 0 && <div><span>Dùng {so(diemDung)} điểm</span><span>−{tien(t.giamDiem)}</span></div>}
        {!t.cho && Number(h.GiamGia) > 0 && <div><span>Giảm giá</span><span>−{tien(h.GiamGia)}</span></div>}
        <div className="due"><span>{t.cho ? 'Khách cần trả' : 'Đã thu'}</span><span>{tien(t.thu)}</span></div>
      </div>
      {children}
    </div>
  );
}

function KetQuaKB7({ r }) {
  const tieuDe = !r.ok ? `Bị từ chối, lỗi ${r.error?.number || ''}` : r.daXuLyTruoc ? 'Trả lại kết quả cũ' : 'Đã thanh toán';
  return (
    <>
      <div className={`bl-ketqua ${!r.ok ? 'err' : r.daXuLyTruoc ? 'repeat' : ''}`} >
        <div><h3>{tieuDe}</h3><strong>{ms(r.elapsedMs)}</strong></div>
        {!r.ok && <p>{r.error?.message} Giao dịch đã quay lui. {CACH_XU_LY[r.error?.number]}</p>}
        {r.ok && r.daXuLyTruoc && <p>Hóa đơn này đã thu tiền từ trước nên không trừ kho hay cộng điểm thêm.</p>}
      </div>
      {r.lanGoi?.length === 2 && (
        <div className="bl-hailan">
          {r.lanGoi.map((x, i) => (
            <p key={i}>
              <strong>Yêu cầu {i + 1}</strong>{' '}
              {!x.ok ? `bị lỗi ${x.error?.number}: ${x.error?.message}` : x.returnValue === 1 ? 'nhận lại kết quả cũ, không ghi gì' : 'xử lý thanh toán'}, {ms(x.elapsedMs)}
            </p>
          ))}
        </div>
      )}
      <TacDong truoc={r.truoc} sau={r.sau} />
    </>
  );
}

function DoKB7({ clock }) {
  const [busy, setBusy] = useState(false);
  const [r, setR] = useState(null);
  async function chay() {
    setBusy(true);
    try { setR(await post('/api/billing/compare-kb7', { thoiDiem: clock })); } finally { setBusy(false); }
  }
  return (
    <div className="card">
      <div className="bl-head">
        <h3>So sánh tốc độ KB7: Baseline và Tuned</h3>
        <Nut dangChay={busy} disabled={busy} onClick={chay}>{busy ? 'Đang đo' : 'Đo 5 lần trên cả 2 DB'}</Nut>
      </div>
      <Loi r={r} />
      {r?.ok && <SoSanh cham={r.baseline} nhanh={r.tuned} tenCham="Baseline" tenNhanh="Tuned" />}
      <p className="bl-note">
        Cùng một hóa đơn (hội viên mua sản phẩm và gói), chạy xen kẽ hai DB rồi ROLLBACK nên đo bao nhiêu lần cũng được.
        Số hiện là trung vị, tính cả đường truyền từ API tới SQL Server. Phần giảm đến từ index IX_LICH_SU_DIEM_MaHD.
      </p>
    </div>
  );
}

function KB7({ mode, clock, overview, reload }) {
  const [chon, setChon] = useState(null);
  const [ct, setCt] = useState(null);
  const [diem, setDiem] = useState(0);
  const [hinhThuc, setHinhThuc] = useState('Tiền mặt');
  const [kq, setKq] = useState(null);
  const [busy, setBusy] = useState('');
  const [loiDiem, setLoiDiem] = useState('');
  const luot = useRef(0);

  async function mo(maHD, kichBan) {
    const id = (luot.current += 1);
    setChon(maHD);
    setKq(null);
    setLoiDiem('');
    setDiem(kichBan?.diemDung || 0);
    const r = await apiRequest(`/api/billing/hoa-don/${encodeURIComponent(maHD)}?mode=${mode}&clock=${encodeURIComponent(clock)}`);
    if (id === luot.current) setCt(r);
  }

  async function thanhToan(dongThoi) {
    setBusy(dongThoi ? 'hai' : 'mot');
    try {
      const r = await post('/api/billing/thanh-toan', { mode, maHD: chon, hinhThuc, diemDung: Number(diem), thoiDiem: clock, dongThoi });
      setKq(r);
      if (r.sau?.hoaDon) setCt({ ok: true, ...r.sau });
      reload();
    } finally {
      setBusy('');
    }
  }

  const daTra = ct?.hoaDon?.TrangThai === 'Đã thanh toán';
  const t = ct?.ok ? tinhTien(ct, diem) : null;
  const kiemDiem = (v, max) => {
    const n = Number(v);
    if (!Number.isInteger(n) || n < 0) return 'Nhập số điểm nguyên, từ 0 trở lên.';
    return n > max ? `Hóa đơn này chỉ dùng được tối đa ${so(max)} điểm.` : '';
  };
  return (
    <>
      <p className="bl-an" role="status">
        {kq && (kq.ok ? `${kq.daXuLyTruoc ? 'Trả lại kết quả cũ' : 'Đã thanh toán'} hóa đơn ${chon}, ${ms(kq.elapsedMs)}` : `Thanh toán bị từ chối. ${kq.error?.message || ''}`)}
      </p>
      <ChonHoaDon kb="KB7" overview={overview} dangChon={chon} onChon={mo} />
      <div className="bl-quay">
        <div className="bl-stack">
          <Loi r={ct} />
          {ct?.ok && (
            <PhieuHoaDon ct={ct} diemDung={diem}>
              <div className="bl-form">
                <div className="bl-hai">
                <fieldset className="bl-chon">
                  <legend>Hình thức thanh toán</legend>
                  <div>
                  {HINH_THUC.map((h) => (
                    <label key={h}><input type="radio" name="hinhthuc" checked={hinhThuc === h} onChange={() => setHinhThuc(h)} />{h}</label>
                  ))}
                  </div>
                </fieldset>
                {t.cho && ct.hoaDon.MaHV && (
                  <div>
                    <label className="bl-nhan" htmlFor="bl-diem">Dùng điểm, mỗi điểm trừ 1.000 đ</label>
                    <div className="bl-hang">
                      <input id="bl-diem" type="number" min="0" step="1" value={diem} aria-invalid={!!loiDiem} aria-describedby={loiDiem ? 'bl-diem-loi' : undefined}
                        onChange={(e) => { setDiem(e.target.value); if (loiDiem) setLoiDiem(kiemDiem(e.target.value, t.diemToiDa)); }}
                        onBlur={(e) => setLoiDiem(kiemDiem(e.target.value, t.diemToiDa))} />
                      <button className="btn secondary" type="button" onClick={() => { setDiem(t.diemToiDa); setLoiDiem(''); }}>Dùng tối đa {so(t.diemToiDa)}</button>
                    </div>
                    {loiDiem && <p className="bl-loi" id="bl-diem-loi" role="alert">{loiDiem}</p>}
                  </div>
                )}
                </div>
                <div className="bl-nut">
                  <Nut className="emerald bl-chinh" dangChay={busy === 'mot'} disabled={!!busy} onClick={() => thanhToan(false)}>
                    {daTra ? 'Bấm thanh toán lần nữa' : `Thanh toán ${tien(t.thu)}`}
                  </Nut>
                  <Nut className="secondary" dangChay={busy === 'hai'} disabled={!!busy} onClick={() => thanhToan(true)}>
                    Gửi 2 yêu cầu cùng lúc
                  </Nut>
                </div>
                <p className="bl-muted">"Gửi 2 yêu cầu cùng lúc" giả lập VNPay gọi lại hai lần cho cùng một hóa đơn.</p>
              </div>
            </PhieuHoaDon>
          )}
        </div>
        <div className="bl-tacdong">
          {ct?.ok && <TheHoiVien key={ct.hoaDon.MaHD} hoaDon={ct.hoaDon} hangCu={kq?.truoc?.hoaDon?.HangHoiVien} />}
          {ct?.ok && !kq && <p className="bl-cho">Thanh toán xong, phần này cho thấy kho, điểm, hạng và doanh thu đã đổi thế nào.</p>}
          {kq && (kq.lanGoi ? <KetQuaKB7 r={kq} /> : <Loi r={kq} />)}
        </div>
      </div>
      <DoKB7 clock={clock} />
    </>
  );
}

function KB8({ mode, clock, overview, reload }) {
  const [chon, setChon] = useState(null);
  const [ct, setCt] = useState(null);
  const [quanLy, setQuanLy] = useState('');
  const [kq, setKq] = useState(null);
  const [busy, setBusy] = useState(false);
  const [loiQL, setLoiQL] = useState('');
  const luot = useRef(0);
  const hop = useRef(null);

  async function mo(maHD) {
    const id = (luot.current += 1);
    setChon(maHD);
    setKq(null);
    setLoiQL('');
    const r = await apiRequest(`/api/billing/hoa-don/${encodeURIComponent(maHD)}?mode=${mode}&clock=${encodeURIComponent(clock)}`);
    if (id !== luot.current) return;
    setCt(r);
    if (r.ok) {
      const ql = overview?.quanLy?.find((q) => q.MaCN === r.hoaDon.MaCN);
      if (ql) setQuanLy(gon(ql.MaNV));
    }
  }

  function hoiHuy() {
    if (!quanLy) { setLoiQL('Chọn quản lý duyệt hủy trước.'); document.getElementById('bl-quanly')?.focus(); return; }
    hop.current?.showModal();
  }

  async function huy() {
    hop.current?.close();
    setBusy(true);
    try {
      const r = await post('/api/billing/huy-hd', { mode, maHD: chon, maNVQuanLy: quanLy, thoiDiem: clock });
      setKq(r);
      if (r.sau?.hoaDon) setCt({ ok: true, ...r.sau });
      reload();
    } finally {
      setBusy(false);
    }
  }

  const k = kq?.rows?.[0];
  return (
    <>
      <p className="bl-an" role="status">
        {kq && (kq.ok ? `Đã hủy hóa đơn ${chon}, ${ms(kq.elapsedMs)}` : `Không được hủy. ${kq.error?.message || ''}`)}
      </p>
      <ChonHoaDon kb="KB8" overview={overview} dangChon={chon} onChon={mo} />
      <div className="bl-quay">
      <div className="bl-stack">
        <Loi r={ct} />
        {ct?.ok && (
          <PhieuHoaDon ct={ct}>
            {ct.goi.length > 0 && (
              <p className="bl-note">Gói đã cấp: {ct.goi.map((g) => `${g.TenGoi} (${g.TrangThai}${g.NgayKichHoat ? `, kích hoạt ${gio(g.NgayKichHoat)}` : ''})`).join('; ')}</p>
            )}
            <div className="bl-form">
              <div>
                <label className="bl-nhan" htmlFor="bl-quanly">Quản lý duyệt hủy</label>
                <select id="bl-quanly" value={quanLy} aria-invalid={!!loiQL} aria-describedby={loiQL ? 'bl-quanly-loi' : undefined} onChange={(e) => { setQuanLy(e.target.value); setLoiQL(''); }}>
                  <option value="">Chọn quản lý</option>
                  {(overview?.quanLy || []).map((q) => <option key={q.MaNV} value={gon(q.MaNV)}>{q.HoTen}, {gon(q.MaCN)}</option>)}
                </select>
                {loiQL && <p className="bl-loi" id="bl-quanly-loi" role="alert">{loiQL}</p>}
              </div>
              <div className="bl-nut"><Nut className="bl-do bl-chinh" dangChay={busy} disabled={busy} onClick={hoiHuy}>Hủy hóa đơn</Nut></div>
            </div>
            <dialog className="bl-hop" ref={hop} aria-labelledby="bl-hop-ten">
              <h3 id="bl-hop-ten">Hủy hóa đơn {gon(ct.hoaDon.MaHD)}?</h3>
              <p>Khách được hoàn {tien(ct.hoaDon.TongTien - ct.hoaDon.GiamGia)}. Hàng trả về kho, gói và điểm của hóa đơn bị thu lại. Hủy rồi thì không khôi phục được.</p>
              <div className="btn-row">
                <button className="btn secondary" type="button" onClick={() => hop.current?.close()}>Giữ hóa đơn</button>
                <button className="btn bl-do" type="button" onClick={huy}>Hủy hóa đơn</button>
              </div>
            </dialog>
          </PhieuHoaDon>
        )}
      </div>
      <div className="bl-tacdong">
          {ct?.ok && <TheHoiVien key={ct.hoaDon.MaHD} hoaDon={ct.hoaDon} hangCu={kq?.truoc?.hoaDon?.HangHoiVien} />}
        {ct?.ok && !kq && <p className="bl-cho">Hủy xong, phần này cho thấy kho, gói, điểm và doanh thu được trả về thế nào.</p>}
        {kq && !kq.truoc && <Loi r={kq} />}
        {kq?.truoc && (
          <>
            <div className={`bl-ketqua ${kq.ok ? '' : 'err'}`} >
              <div>
                <h3>{kq.ok ? 'Đã hủy và hoàn toàn bộ' : `Không được hủy, lỗi ${kq.error?.number || ''}`}</h3>
                <strong>{ms(kq.elapsedMs)}</strong>
              </div>
              {!kq.ok && <p>{kq.error?.message} Giao dịch đã quay lui. {CACH_XU_LY[kq.error?.number]}</p>}
              {k && <p>Hoàn {tien(k.GiaTriHoan)}, trả {so(k.DiemHoan)} điểm đã dùng, thu hồi {so(k.DiemThuHoi)} điểm đã tích.</p>}
            </div>
            <TacDong truoc={kq.truoc} sau={kq.sau} />
          </>
        )}
      </div>
      </div>
    </>
  );
}

function KB9({ mode, clock }) {
  const [busy, setBusy] = useState('');
  const [xet, setXet] = useState(null);
  const [doiSoat, setDoiSoat] = useState(null);
  const [soSanh, setSoSanh] = useState(null);
  const body = { mode, thoiDiem: clock };

  async function chay(ten, path, set) {
    setBusy(ten);
    try { set(await post(path, body)); } finally { setBusy(''); }
  }

  const x = xet?.rows?.[0];
  return (
    <div className="bl-stack">
      <div className="workspace-grid" style={{ marginBottom: 0 }}>
        <div className="card">
          <h3>Xét hạng từ bảng tổng hợp</h3>
          <p className="sub"><code>usp_XetHangHangDem</code> cộng <code>TH_CHI_TIEU_NGAY</code> 12 tháng rồi cập nhật hạng. Kết quả được lưu thật.</p>
          <Nut className="emerald" dangChay={busy === 'xet'} disabled={!!busy} onClick={() => chay('xet', '/api/billing/xet-hang', setXet)}>
            {busy === 'xet' ? 'Đang xét hạng' : `Xét hạng ngày ${clock.slice(0, 10)}`}
          </Nut>
          <div style={{ marginTop: 12 }}>
            <Loi r={xet} />
            {x && (
              <>
                <ThoiGian r={xet} />
                <div className="table-wrap" style={{ marginTop: 8 }}>
                  <table>
                    <tbody>
                      <tr><td>Hội viên đã xét</td><td className="num">{so(x.SoHoiVien)}</td></tr>
                      <tr><td>Đổi chi tiêu 12 tháng</td><td className="num">{so(x.SoDoiChiTieu)}</td></tr>
                      <tr><td>Nâng hạng</td><td className="num">{so(x.SoNangHang)}</td></tr>
                      <tr><td>Hạ hạng</td><td className="num">{so(x.SoHaHang)}</td></tr>
                    </tbody>
                  </table>
                </div>
              </>
            )}
          </div>
        </div>
        <div className="card">
          <h3>Đối soát với hóa đơn gốc</h3>
          <p className="sub"><code>usp_DoiSoatHangTuHoaDon</code> cộng lại từ <code>HOA_DON</code> và đếm hội viên đang lệch. Chỉ đọc.</p>
          <Nut className="secondary" dangChay={busy === 'ds'} disabled={!!busy} onClick={() => chay('ds', '/api/billing/doi-soat-hang', setDoiSoat)}>
            {busy === 'ds' ? 'Đang đối soát' : 'Đối soát'}
          </Nut>
          <div style={{ marginTop: 12 }}>
            <Loi r={doiSoat} />
            {doiSoat?.ok && (
              <>
                <ThoiGian r={doiSoat} />
                <p className={`bl-verdict ${doiSoat.soLech ? 'bad' : ''}`}>
                  <strong>{doiSoat.soLech ? `${so(doiSoat.soLech)} hội viên lệch.` : 'Khớp hoàn toàn, 0 hội viên lệch.'}</strong>
                  {doiSoat.soLech ? ' Chạy xét hạng cho ngày này rồi đối soát lại.' : ''}
                </p>
                {doiSoat.lech.some((l) => gon(l.MaHV).startsWith('HV9999')) && (
                  <p className="bl-note">HV9999* là dữ liệu thử check-in (FL-08), nạp thẳng không qua KB7 nên luôn bị báo lệch.</p>
                )}
                {doiSoat.lech.length > 0 && (
                  <div className="table-wrap bl-scroll" style={{ marginTop: 8 }}>
                    <table>
                      <thead><tr><th>Hội viên</th><th className="num">Đang lưu</th><th className="num">Từ hóa đơn</th><th>Hạng</th></tr></thead>
                      <tbody>
                        {doiSoat.lech.map((l) => (
                          <tr key={l.MaHV}>
                            <td>{gon(l.MaHV)}</td><td className="num">{tien(l.ChiTieu12Thang)}</td><td className="num">{tien(l.ChiTieuTuHoaDon)}</td>
                            <td>{l.HangHoiVien === l.HangTuHoaDon ? l.HangHoiVien : `${l.HangHoiVien}, đúng là ${l.HangTuHoaDon}`}</td>
                          </tr>
                        ))}
                      </tbody>
                    </table>
                  </div>
                )}
              </>
            )}
          </div>
        </div>
      </div>

      {xet?.hoiVienDemo?.length > 0 && (
        <div className="card">
          <h3>Hội viên demo sau khi xét hạng</h3>
          <div className="table-wrap" style={{ marginTop: 8 }}>
            <table>
              <thead><tr><th>Hội viên</th><th className="num">Chi tiêu 12 tháng</th><th>Hạng trước</th><th>Hạng sau</th></tr></thead>
              <tbody>
                {xet.hoiVienDemo.map((h) => (
                  <tr key={h.MaHV}>
                    <td>{h.HoTen} <span className="bl-muted">{gon(h.MaHV)}</span></td><td className="num">{tien(h.ChiTieu)}</td>
                    <td><HangPill hang={h.HangCu} /></td><td><HangPill hang={h.HangMoi} /> {h.HangCu !== h.HangMoi && <strong>Đổi hạng</strong>}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}

      <div className="card">
        <div className="bl-head">
          <h3>So sánh tốc độ: bảng tổng hợp và hóa đơn gốc</h3>
          <Nut dangChay={busy === 'ss'} disabled={!!busy} onClick={() => chay('ss', '/api/billing/compare-kb9', setSoSanh)}>
            {busy === 'ss' ? 'Đang đo' : `Đo 5 lần trên ${mode === 'tuned' ? 'Tuned' : 'Baseline'}`}
          </Nut>
        </div>
        <Loi r={soSanh} />
        {soSanh?.ok && (
          <>
            <SoSanh cham={soSanh.congHoaDon} nhanh={soSanh.congTongHop} tenCham="Từ HOA_DON" tenNhanh="Từ TH_CHI_TIEU_NGAY" />
            <p className="bl-note">
              Cùng một việc: cộng chi tiêu 12 tháng theo hội viên.{' '}
              {soSanh.khop
                ? `Hai cách ra cùng kết quả cho ${so(soSanh.soHoiVien)} hội viên có chi tiêu.`
                : 'Hai cách đang ra kết quả khác nhau, cần đối soát.'}
            </p>
            <div className="bl-group">Thời gian cả thủ tục (không so trực tiếp với nhau)</div>
            <div className="table-wrap">
              <table>
                <tbody>
                  <tr><td>usp_XetHangHangDem</td><td className="num">{ms(soSanh.thuTucTongHop.trungVi)}</td><td>Cộng bảng tổng hợp, rồi so và ghi hạng theo từng lô 5.000 hội viên. Khi đo thì ROLLBACK.</td></tr>
                  <tr><td>usp_DoiSoatHangTuHoaDon</td><td className="num">{ms(soSanh.thuTucHoaDon.trungVi)}</td><td>Chỉ đọc hóa đơn và đếm số hội viên lệch.</td></tr>
                </tbody>
              </table>
            </div>
            <p className="bl-note">Đo trên {soSanh.database}, số hiện là trung vị của {soSanh.congTongHop.soLan} lần.</p>
          </>
        )}
      </div>
    </div>
  );
}

function TraCuu({ mode }) {
  const [sdt, setSdt] = useState('0909922002');
  const [maHV, setMaHV] = useState('');
  const [tv1, setTv1] = useState(null);
  const [tv5, setTv5] = useState(null);
  const [busy, setBusy] = useState(false);

  async function xemDiem(ma) {
    if (!ma.trim()) return;
    setMaHV(ma.trim());
    setBusy(true);
    try { setTv5(await apiRequest(`/api/billing/lich-su-diem?maHV=${encodeURIComponent(ma.trim())}`)); } finally { setBusy(false); }
  }
  async function timSdt() {
    setBusy(true);
    try { setTv1(await apiRequest(`/api/billing/tra-sdt?sdt=${encodeURIComponent(sdt)}`)); } finally { setBusy(false); }
  }

  const hv = tv1?.[mode]?.rows || [];
  const ls = tv5?.[mode]?.rows || [];
  return (
    <div className="workspace-grid bl-gon">
      <div className="card">
        <h3>BL-TV1: tìm hội viên theo SĐT</h3>
        <form className="search-row" style={{ marginTop: 10 }} onSubmit={(e) => { e.preventDefault(); timSdt(); }}>
          <input aria-label="Số điện thoại" inputMode="tel" value={sdt} onChange={(e) => setSdt(e.target.value)} />
          <button className="btn" type="submit" disabled={busy}>Tìm</button>
        </form>
        <Loi r={tv1} />
        {tv1?.ok && (
          <>
            {hv.length === 0 && <p className="bl-muted">Không có hội viên nào dùng số này.</p>}
            {hv.map((h) => (
              <button key={h.MaHV} type="button" className="bl-nguoi" disabled={busy} onClick={() => xemDiem(gon(h.MaHV))}>
                <span><strong>{h.HoTen}</strong>{gon(h.MaHV)}, {h.HangHoiVien}, {so(h.DiemHienCo)} điểm</span>
                <span>Xem lịch sử điểm</span>
              </button>
            ))}
            <SoSanh cham={tv1.baseline} nhanh={tv1.tuned} tenCham="Baseline" tenNhanh="Tuned" />
            <p className="bl-note">Tuned dùng index IX_HOI_VIEN_SDT.</p>
          </>
        )}
      </div>
      <div className="card">
        <h3>BL-TV5: 20 giao dịch điểm gần nhất</h3>
        <form className="search-row" style={{ marginTop: 10 }} onSubmit={(e) => { e.preventDefault(); xemDiem(maHV); }}>
          <input aria-label="Mã hội viên" placeholder="Mã hội viên" maxLength={10} value={maHV} onChange={(e) => setMaHV(e.target.value)} />
          <button className="btn" type="submit" disabled={busy || !maHV.trim()}>Xem</button>
        </form>
        <Loi r={tv5} />
        {tv5?.ok && (
          <>
            {ls.length === 0 ? <p className="bl-muted">Hội viên {tv5.maHV} chưa có giao dịch điểm.</p> : (
              <div className="table-wrap bl-scroll">
                <table>
                  <thead><tr><th>Thời điểm</th><th>Loại</th><th className="num">Điểm</th><th>Hóa đơn</th></tr></thead>
                  <tbody>
                    {ls.map((l, i) => (
                      <tr key={i}><td>{gio(l.ThoiDiem)}</td><td>{l.Loai}</td><td className="num">{l.SoDiem > 0 ? '+' : ''}{so(l.SoDiem)}</td><td>{gon(l.MaHD) || '—'}</td></tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
            <SoSanh cham={tv5.baseline} nhanh={tv5.tuned} tenCham="Baseline" tenNhanh="Tuned" />
            <p className="bl-note">Tuned dùng index IX_LICH_SU_DIEM_MaHV_ThoiDiem, đã sắp sẵn theo thời điểm.</p>
          </>
        )}
      </div>
    </div>
  );
}

export default function BillingTab({ mode }) {
  const [view, setView] = useState('kb7');
  const [clock, setClock] = useState('2026-12-12T10:00:00');
  const [overview, setOverview] = useState(null);
  const [phien, setPhien] = useState(0);
  const [busy, setBusy] = useState(false);
  const [reset, setReset] = useState(null);

  const reload = useCallback(async () => {
    setOverview(await apiRequest(`/api/billing/overview?mode=${mode}&clock=${encodeURIComponent(clock)}`));
  }, [mode, clock]);

  useEffect(() => {
    let huy = false;
    const t = setTimeout(async () => {
      const r = await apiRequest(`/api/billing/overview?mode=${mode}&clock=${encodeURIComponent(clock)}`);
      if (!huy) setOverview(r);
    }, 250);
    return () => { huy = true; clearTimeout(t); };
  }, [mode, clock]);

  async function taoLai() {
    setBusy(true);
    try {
      setReset(await post('/api/billing/reset-fixture', {}));
      await reload();
      setPhien((n) => n + 1);
    } finally {
      setBusy(false);
    }
  }

  const chung = { mode, clock, overview: overview?.ok ? overview : null, reload };
  const khoa = `${mode}-${phien}`;
  return (
    <div className="bl-tab">
      <div className="page-header">
        <div>
          <h2>Bán lẻ, hóa đơn và hạng hội viên</h2>
          <p role="status">{reset?.ok ? reset.message : `Đang chạy trên ${mode === 'tuned' ? 'Tuned' : 'Baseline'}, đổi ở góc dưới bên trái`}</p>
        </div>
        <div className="station-group">
          <label className="station-label" htmlFor="bl-clock">Thời điểm giao dịch</label>
          <input id="bl-clock" className="clock-input" style={{ color: 'var(--text)' }} value={clock} onChange={(e) => setClock(e.target.value)} />
          <Nut className="secondary" dangChay={busy} disabled={busy} onClick={taoLai}>{busy ? 'Đang tạo lại' : 'Tạo lại dữ liệu demo'}</Nut>
        </div>
      </div>
      <Loi r={reset} />
      <Loi r={overview} />
      <div className="bl-views">
        {VIEWS.map((v) => (
          <button key={v.id} type="button" aria-pressed={view === v.id} className={view === v.id ? 'active' : ''} onClick={() => setView(v.id)}>{v.label}<small>{v.ma}</small></button>
        ))}
      </div>
      {view === 'kb7' && <KB7 key={khoa} {...chung} />}
      {view === 'kb8' && <KB8 key={khoa} {...chung} />}
      {view === 'kb9' && <KB9 key={khoa} mode={mode} clock={clock} />}
      {view === 'tracuu' && <TraCuu key={phien} mode={mode} />}
    </div>
  );
}
