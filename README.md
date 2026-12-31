# FitLife Hub — Gym Chain Management Database

Course project for **CSC12002 - Advanced Databases (Cơ sở dữ liệu nâng cao)**, project code `2627.ADB.01`.
VNUHCM - University of Science, Faculty of Information Technology — Class CQ2024/1, Group 3.
Lab instructor: ThS. Tiết Gia Hồng.

---

## Prerequisites

- **Docker** (`docker compose` v2, at least 4 GB RAM allocated for SQL Server 2022)
- **Node.js 20+** and **npm** (for Express API `api/` and React + Vite `web/`)
- **Python 3.10+** (only needed to generate CSV seed datasets via `data-gen/generate.py`)

---

## Quick Start (Zero → Running Demo App)

### Step 1 — Configure `.env`
```bash
cp .env.example .env
```
Default values in `.env`:
- `MSSQL_SA_PASSWORD=FitLife_StrongPass!2026`
- `MSSQL_PORT=1433`
- `FITLIFE_DB=FitLifeHub` (**Baseline**: unpartitioned, `0` performance `IX_*`)
- `FITLIFE_PARTITIONED_DB=FitLifeHubPartitioned` (**Tuned**: `CHECK_IN` partitioned monthly + `6` performance `IX_*`)

### Step 2 — Generate Seed Data
Choose **one** profile:
```bash
# Profile A — Smoke (~7.5k rows, < 1 sec — fast for building UI tabs)
python3 data-gen/generate.py --profile smoke --output ./seed-data/smoke

# Profile B — Benchmark (7.53M rows / 6.42M CHECK_IN, ~1 min — for real Baseline vs Tuned demos)
python3 data-gen/generate.py --profile benchmark --output ./seed-data/benchmark
```
Open `.env` and set `FITLIFE_SEED_SUBDIR=smoke` (or `benchmark`).

### Step 3 — Start SQL Server & Auto-Initialize Both Databases
```bash
docker compose up -d --build
docker compose logs -f db-init
```
Wait for **`FitLife Hub database initialization complete.`**.
`docker/init-db.sh` automatically runs in order on both `FitLifeHub` and `FitLifeHubPartitioned`:
1. `db/01_schema.sql` (18 tables, PKs, CHECKs, 5 business-rule filtered unique indexes, RCSI `ON`)
2. `db/05_partition.sql` *(on `FitLifeHubPartitioned` only — 15 monthly partitions on `CHECK_IN.ThoiGianVao`)*
3. `db/02_procs.sql` (all 4 subsystem stored procedure files — 21 SPs + inline TVF `fn_FL06_NguonDoanhThuNgay`)
4. `db/03_functions.sql` (User-Defined Functions: `fn_TinhHangHoiVien`, `fn_GoiHopLeVaoCong`)
5. `data-gen/load.sql` → `EXEC dbo.usp_DongBoMaBanLe` → `data-gen/verify.sql`

### Step 4 — Apply Tuned Indexes to `FitLifeHubPartitioned` Only
Apply the 6 consolidated performance indexes ([db/04_indexes.sql](db/04_indexes.sql)) **only to `FitLifeHubPartitioned`** so `FitLifeHub` stays a clean Baseline for side-by-side comparison:

**Linux / macOS (Bash):**
```bash
docker compose exec -T -w /workspace db sh -c \
  'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" /opt/mssql-tools18/bin/sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHubPartitioned -i /workspace/db/04_indexes.sql'
```

**Windows (PowerShell):**
```powershell
docker compose exec -T -w /workspace db sh -c 'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" /opt/mssql-tools18/bin/sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHubPartitioned -i /workspace/db/04_indexes.sql'
```

*Optional SQL scripts (not auto-applied by `init-db.sh`):*
- `db/06_jobs_banle.sql` — registers the 02:00 SQL Server Agent nightly job (`usp_XetHangHangDem` → `usp_CapNhatGoiHetHan`).
- `db/03_triggers.sql` — opt-in cross-table guard triggers (`#54001`–`#54003`; see [docs/trigger-design.md](docs/trigger-design.md), left off by default so demo fixture resets can delete paid fixture lines).

### Step 5 — Run Express API & React Demo App
Open **two terminals**:

**Terminal 1 — Express API (`http://localhost:4000`):**
```bash
cp api/.env.example api/.env
# Verify DB_PASSWORD in api/.env matches MSSQL_SA_PASSWORD in .env (default: FitLife_StrongPass!2026)
npm --prefix api install
npm --prefix api run dev
```

**Terminal 2 — React + Vite Frontend (`http://localhost:5173`):**
```bash
npm --prefix web install
npm --prefix web run dev
```

Open **`http://localhost:5173`**:
- Check the bottom-left **Cấu hình SQL Server** card:
  - **Baseline** → `FitLifeHub` · `Unpartitioned` · `0 IX_*`
  - **Tuned** → `FitLifeHubPartitioned` · `Partitioned` · `6 IX_*`
- **Operational tabs** (`Quầy Check-in / Ra vào`, `Lịch hẹn PT & Nhân sự`, `Bán lẻ, Hóa đơn & Hạng`, `Chi nhánh & Báo cáo`) simulate real gym workflows.
- **Phòng Đo Hiệu Năng (Lab)** separates benchmark comparisons (`Baseline vs Tuned`), live CRUD write-penalty vs. read-gain probes (`POST /api/system/compare-crud-overhead`), concurrent race tests (`Promise.all`), and 1-click fixture resets (`Reset Fixture FL-08`) from the operational UI.

---

## Switching `smoke` ↔ `benchmark` (or Full DB Reset)

```bash
# 1. Update FITLIFE_SEED_SUBDIR in .env (smoke or benchmark)
# 2. Wipe volume and re-initialize
docker compose down -v
docker compose up -d
docker compose logs -f db-init
# 3. Re-apply Step 4 (db/04_indexes.sql on FitLifeHubPartitioned)
```

---

## Team Module Guide (Mốc 3 — Plugging In Your Subsystem Without Conflicts)

Each member edits **only their 1 Express route file** and **1 React tab file** (no edits to `App.jsx` or `index.js` needed).

### Shared Helpers
- **Backend ([api/src/db.js](api/src/db.js)):**
  - `execProc(mode, procName, inputs, outputs)` — routes to `FitLifeHub` (`mode='baseline'`) or `FitLifeHubPartitioned` (`mode='tuned'`), measures exact SQL latency (`elapsedMs` via `process.hrtime.bigint()`), and returns `{ ok, mode, database, elapsedMs, rows, recordsets, output, error: { number, message } }`.
  - `execQuery(mode, sqlText, inputs)` — for helper dropdowns/lookups.
- **Frontend:**
  - `apiRequest(path, { method, body })` in [web/src/api.js](web/src/api.js) — adds `clientMs` round-trip timing.
  - `<ResultPanel result={res} slaMs={50} />` in [web/src/components/ResultPanel.jsx](web/src/components/ResultPanel.jsx) — renders SQL ms, API RTT, DB badge, error `#number`, and data table.

### Module Ownership & Endpoint Map

| Module | Owner | Backend File | Frontend File | Stored Procedures Wired |
|---|---|---|---|---|
| **Check-in & Members** | Bảo (`FL-20` ✅) | [api/src/routes/checkin.js](api/src/routes/checkin.js) | [web/src/tabs/CheckInTab.jsx](web/src/tabs/CheckInTab.jsx) + [BenchmarkLabTab.jsx](web/src/tabs/BenchmarkLabTab.jsx) | `usp_CheckIn_VaoCong`, `usp_CheckIn_TraLuotMo`, `usp_CheckIn_CheckOut` |
| **PT & HR** | Thư (`FL-21` ✅) | [api/src/routes/pt.js](api/src/routes/pt.js) | [web/src/tabs/PtTab.jsx](web/src/tabs/PtTab.jsx) | `usp_LichHenPT_DatLich`, `usp_LichHenPT_ChuyenTrangThai`, `usp_LichHenPT_ChuyenGiaoPT`, `usp_PT_TinhHoaHongThang`, `usp_NhanVien_DieuChuyenChiNhanh`, `usp_PT_DoiSoatLichSuCongTac` |
| **Retail, Billing & Tier** | Dung (`FL-22` ✅) | [api/src/routes/billing.js](api/src/routes/billing.js) | [web/src/tabs/BillingTab.jsx](web/src/tabs/BillingTab.jsx) | `usp_ThanhToanHoaDon`, `usp_HuyHoaDonDaThanhToan`, `usp_XetHangHangDem`, `usp_DoiSoatHangTuHoaDon` |
| **Branch & Reporting** | Đăng (`FL-23` ✅) | [api/src/routes/reporting.js](api/src/routes/reporting.js) | [web/src/tabs/ReportingTab.jsx](web/src/tabs/ReportingTab.jsx) | `usp_BaoCao_LapDayTheoGio`, `usp_BaoCao_DoanhThuNgay`, `usp_DoiSoat_DoanhThuNgay`, `usp_ChiNhanh_TaoMoi`, `usp_ChiNhanh_CapNhatThongTinVaDichVu` |

---

## Troubleshooting

- **`Login failed for user 'sa'` in the web app:** `DB_PASSWORD` in `api/.env` does not match `MSSQL_SA_PASSWORD` in `.env` (or you have another SQL Server container running on port `1433`). Sync the password and restart `npm --prefix api run dev`.
- **`port 1433 already allocated`:** Stop any other local SQL Server container (`docker ps` → `docker stop <name>`) before running `docker compose up -d`.
- **`--output must be empty` from `generate.py`:** `./seed-data/smoke` or `./seed-data/benchmark` already exists — reuse it or delete the folder before regenerating.

---

## Phase 2 Scenarios & Measured Results (`benchmark`: 6.42M `CHECK_IN`)

| ID | Scenario | Main Technique | Before → After (Actual Time) |
|---|---|---|---|
| **KB1–KB2** | Gate check-in (`< 50 ms`) & check-out | `UX_CHECK_IN_LuotMo` + `IX_HOA_DON_MaHV_TrangThai` | `~28–30 ms` → **`~3 ms`** *(warm KB1)* / `66–69 ms` → **`10 ms`** *(KB1+KB2)* |
| **KB3** | PT booking, cancel & double-booking guard | 2 filtered unique indexes (`Đã đặt`), ordered locking | 0 double-bookings, 0 deadlocks (`FL-09`/`FL-10`) |
| **KB4** | PT monthly commission & branch transfer | Work-history join + `IX_LICH_HEN_PT_HoanThanh_NgayGioTap` | `LICH_HEN_PT` reads `2.140` → **`73`** (`+0` write penalty KB3.1) |
| **KB5** | Hourly branch occupancy (`CN01`, month boundary) | `IX_CHECK_IN_MaCN_ThoiGianVao` (aligned) + `CHECK_IN` partition | `16.089 ms` → **`200 ms`** *(C3 Unpart)* / **`216 ms`** *(C4 Part)*; bounded 1–2d elim: `4–8 ms` → **`1–2 ms`** |
| **KB6** | Daily revenue (12-month chain) & repair | Denormalized `TH_DOANH_THU_NGAY` + protected repair | `2.796 ms` → **`19 ms`** (`-2,78 s`) |
| **KB7** | Atomic invoice payment | Shared lock order + `IX_LICH_SU_DIEM_MaHD` | `26–28 ms` → **`2–5 ms`** (`-21 ms`) |
| **KB8** | Paid-invoice cancellation (7-day rule) | Bound `CHECK_IN` by `@KichHoatSomNhat` + `IX_LICH_SU_DIEM_MaHD` | `1.589 ms` → **`85 ms`** (`-1,50 s`) |
| **KB9** | Nightly tier review (80k members) | `TH_CHI_TIEU_NGAY` Stream Aggregate + SQL Agent job `02:00` | Spend agg (`HOA_DON` → `TH_CHI_TIEU_NGAY`): `143 ms` → **`60 ms`** (`2.731` → `904` LR); full SP `~484–544 ms` |

---

## Repository Structure

```text
db/
  constants.sql              Shared SQLCMD literals
  01_schema.sql              18 tables, PKs, CHECKs, 5 filtered unique indexes, RCSI
  02_procs.sql               Master SP loader (:r all 4 subsystem SP files — 21 SPs + fn_FL06_NguonDoanhThuNgay)
  03_functions.sql           User-Defined Functions (fn_TinhHangHoiVien, fn_GoiHopLeVaoCong)
  03_triggers.sql            Opt-in cross-table guard triggers (54001-54003)
  04_indexes.sql             Final consolidated 6 performance indexes (Tuned)
  05_partition.sql           Monthly RANGE RIGHT partitioning on CHECK_IN(ThoiGianVao)
  06_jobs_banle.sql          SQL Server Agent 02:00 job (KB9 tier review + package expiry sweep)
data-gen/                    Deterministic Python CSV generator, BULK INSERT loader & verifier
docker/                      Container auto-initialization script (init-db.sh)
api/                         Node.js + Express REST API (calls SPs & measures SQL ms)
web/                         React + Vite Demo App (Operational tabs + Performance Lab)
tests/                       Concurrency race tests & resettable fixtures (checkin, pt_qlns, banle)
bench/                       SSMS benchmark scripts, logs, and actual .sqlplan files
report/                      Combined Phase 1 & 2 Typst report (main.typ, Report2.pdf, ER/RM & plan figures)
docs/                        Schema, demo contract, index/trigger design, Query-Relation Matrix, Phase 1 Report1.pdf
```

---

## Useful `sqlcmd` Helper

```bash
fitlife_sql() {
  docker compose exec -T -w /workspace db sh -c \
    'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" exec /opt/mssql-tools18/bin/sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 "$@"' sh "$@"
}

# Example: run FL-08 edge-case test suite
fitlife_sql -d FitLifeHub -i tests/checkin/test_FL08_checkin_edge_cases.sql
```
