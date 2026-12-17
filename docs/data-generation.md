# FitLife Hub Data Generation & Verification

This document explains how synthetic datasets are configured, generated, bulk-loaded into SQL Server, and reconciled using the scripts in [data-gen/](../data-gen/).

## 1. Files

| File | Role |
|---|---|
| [data-gen/volume.json](../data-gen/volume.json) | Shared scale, date, and distribution config for `smoke` and `benchmark` profiles |
| [data-gen/generate.py](../data-gen/generate.py) | Deterministic Python 3.10+ generator emitting UTF-16 CSVs + `manifest.json` |
| [data-gen/load.sql](../data-gen/load.sql) | SQLCMD `BULK INSERT` script loading all 18 tables in FK order with constraints enabled |
| [data-gen/verify.sql](../data-gen/verify.sql) | SQLCMD reconciliation script validating totals, balances, history windows, and business rules |

## 2. Profiles & Row Counts

Shared parameters in [data-gen/volume.json](../data-gen/volume.json):
- **Snapshot (`as_of`):** `2026-12-12` (`00:00:00` Vietnam local time)
- **Historical window:** `2025-12-12` through `2026-12-11` (365 days)
- **Future PT slots:** `2026-12-12` through `2026-12-25` (`future_pt_days = 14`)
- **Branches:** 12 (`CN01`–`CN12`), open `06:00:00–22:00:00`
- **Default seed:** `262701`

### Exact Row Counts (default seed `262701`)

| Table | `smoke` | `benchmark` | Meets >= 70k Demo Target |
|---|---:|---:|:---:|
| `CHECK_IN` | 495 | 6,423,103 | Yes |
| `CHI_TIET_HOA_DON` | 2,311 | 226,690 | Yes |
| `LICH_SU_DIEM` | 263 | 174,086 | Yes |
| `HOA_DON` | 2,191 | 163,872 | Yes |
| `LICH_HEN_PT` | 247 | 160,061 | Yes |
| `TH_CHI_TIEU_NGAY` | 248 | 159,964 | Yes |
| `GOI_DA_MUA` | 228 | 141,369 | Yes |
| `HOI_VIEN` | 120 | 80,000 | Yes |
| `TH_DOANH_THU_NGAY` | 845 | 4,380 | N/A (`12 x 365`) |
| `LICH_SU_CONG_TAC` | 148 | 148 | N/A (staff history) |
| `NHAN_VIEN` | 135 | 135 | N/A (staff) |
| `TON_KHO` | 72 | 72 | N/A (`12 x 6`) |
| `CHI_NHANH_DICH_VU` | 60 | 60 | N/A (`12 x 5`) |
| `CONG_QUET` | 48 | 48 | N/A (`12 x 4`) |
| `CHI_NHANH` | 12 | 12 | N/A (branches) |
| `GOI_DICH_VU` | 8 | 8 | N/A (catalog) |
| `SAN_PHAM` | 6 | 6 | N/A (catalog) |
| `DICH_VU` | 5 | 5 | N/A (catalog) |

Additional benchmark metrics (`manifest.json`):
- **Purchased PT packages:** `40,061` (requirement: `>= 5,300`)
- **Branch `SucChua`:** `460–500` (computed from peak simultaneous occupancy + rounded buffer, within the `450–520` contract target)

## 3. Scenario & Edge-Case Coverage

Beyond baseline event volumes, [generate.py](../data-gen/generate.py) deterministically includes edge cases required by the Phase 2 scenarios:

- **Catalog & Inventory (BR 2, BR 79, BR 85, D2):**
  - Unlimited Spa package (`SPA3`) alongside single-use Spa ticket (`SPA1`) left unused (`Chưa kích hoạt`, `SoBuoiConLai = 1`) for BR 85 priority testing.
  - Discontinued package (`GYM6_OLD`, `Ngừng bán`) and discontinued product (`SP00006`, `Ngừng kinh doanh`, stock `0`).
  - Low-stock product (`SP00005`, `1–3` units/branch) for concurrent KB7 stock contention tests.
- **Members & Loyalty (BR 75, HV-TVP1, D4):**
  - All 3 member statuses (`Đang hoạt động`, `Bị khóa`, `Ngừng sử dụng`) and all 3 tiers (`Silver`, `Gold`, `Platinum`).
  - Nullable `CCCD`, `Email`, `GioiTinh`, plus duplicate `SDT` and `Email` records for multi-row contact lookup.
  - Standalone point adjustments (`Loai = N'Điều chỉnh'`, `MaHD = NULL`, `+5,000` pts) producing members with `DiemHienCo >= 5,000`.
- **Check-in & Occupancy (BR 48, KB1, KB2, KB5):**
  - 62% of Gym arrivals concentrated in `17:00–20:00` with `60–80` minute visits.
  - 12 open check-ins (`ThoiGianRa IS NULL`, 1 per branch on `as_of - 1` at `21:00`) for KB2 and HV-TVP6.
- **Invoices & Cancellations (KB6, KB7, KB8, D1, D6):**
  - Multi-line `Chờ thanh toán` invoices on `as_of - 2` / `as_of - 1` (24 in `smoke`, 2,000 in `benchmark`) covering duplicate `MaSP` lines, mixed `SP`+`GOI`, walk-ins (`MaHV IS NULL`), and low-stock `SP00005`.
  - Paid invoices within the 7-day KB8 window (`as_of - 3`) covering unused `GYM12`, checked-in `GYM12`, `PT6` with completed session, `PT6` with future `Đã đặt` session, unused `SPA1`, and retail.
  - Cross-day paid retail reversals generating negative net rows in `TH_DOANH_THU_NGAY`.
  - A canceled paid `PT6` invoice (`as_of - 4` canceled on `as_of - 3`) setting `GOI_DA_MUA.TrangThai = N'Đã hủy'` and refunding its canceled PT appointment.
- **PT & HR (KB3, KB4, BR 50, BR 56, BR 61):**
  - 12 mid-year PT branch transfers (`as_of - 180 days`) plus 1 mid-November transfer (`as_of - 27 days`, `2026-11-15`).
  - 2 resigned employees (`Đã nghỉ`, `ChiNhanhHienTai = NULL`, closed `LICH_SU_CONG_TAC`) and 1 active 0-session PT for KB4.1 `LEFT JOIN`.
  - PT cancellation boundary cases at exactly `2h00m00s` (refunded) and `1h59m59s` (not refunded), and full `1–5` (plus `NULL`) ratings.

## 4. Usage

### Generate CSVs
```bash
# Smoke snapshot (~7.5k rows, < 1 second)
python3 data-gen/generate.py --profile smoke --output ./seed-data/smoke

# Benchmark snapshot (~7.5M rows, ~1 minute)
python3 data-gen/generate.py --profile benchmark --output ./seed-data/benchmark
```

Options:
- `--profile {smoke,benchmark}` (default: `smoke`)
- `--seed <int>` (default: `262701`)
- `--as-of YYYY-MM-DD` (default: `2026-12-12`)
- `--output <path>` (must be new or empty)

CSVs are written in UTF-16LE (`encoding="utf-16"`, `lineterminator="\n"`) to preserve Vietnamese diacritics in SQL Server `BULK INSERT` (`DATAFILETYPE = 'widechar'`, `ROWTERMINATOR = '0x0a00'`, `KEEPNULLS`, `CHECK_CONSTRAINTS`).

### Load & Verify
Run [data-gen/load.sql](../data-gen/load.sql) against an empty database, then reconcile with [data-gen/verify.sql](../data-gen/verify.sql):

```bash
# Using the Docker Compose container (see README.md)
docker compose exec -T db /opt/mssql-tools18/bin/sqlcmd \
  -S tcp:127.0.0.1,1433 -U sa -P "$MSSQL_SA_PASSWORD" -C -b -I -f 65001 \
  -d FitLifeHub -v SeedDir=/seed/smoke -i /workspace/data-gen/load.sql

docker compose exec -T -w /workspace db /opt/mssql-tools18/bin/sqlcmd \
  -S tcp:127.0.0.1,1433 -U sa -P "$MSSQL_SA_PASSWORD" -C -b -I -f 65001 \
  -d FitLifeHub -v AsOf=2026-12-12 -i /workspace/data-gen/verify.sql
```

## 5. Verification Checks (`data-gen/verify.sql`)

[verify.sql](../data-gen/verify.sql) throws error codes `50100`–`50113` if any invariant fails:
- `50111`: All historical events lie within `[@AsOf - 12 months, @AsOf)`.
- `50100`: Required tables (`HOI_VIEN`, `HOA_DON`, `CHECK_IN`, `LICH_HEN_PT`) are non-empty.
- `50101`: `HOA_DON.TongTien` and `GiamGia` equal the sums of `CHI_TIET_HOA_DON`.
- `50102`–`50104`: `HOI_VIEN` points, 12-month spend, tier, `LICH_SU_DIEM`, and `TH_CHI_TIEU_NGAY` reconcile with paid uncanceled invoices.
- `50105`: `TH_DOANH_THU_NGAY` reconciles with signed payment/cancellation postings.
- `50106`: `LICH_SU_CONG_TAC` has no overlaps and matches `NHAN_VIEN` status/current branch, `CHI_NHANH.MaNVQuanLy`, and `HOA_DON.MaNVLap`.
- `50107`, `50113`: Every paid `GOI` line maps to a `GOI_DA_MUA` with valid branch scope (`MaCNApDung` set for `PT`/`SPA`, `NULL` for others).
- `50108`, `50112`: `CHECK_IN` rows match owner, gate service, branch scope, non-canceled package validity, opening hours, non-overlapping member intervals, and `SucChua`.
- `50109`, `50110`: `LICH_HEN_PT` rows match owner, trainer role/work history, package validity, non-canceled package rules, and reconcile `GOI_DA_MUA.SoBuoiConLai`.
