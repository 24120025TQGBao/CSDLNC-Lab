# FitLife Hub — Gym Chain Management Database

Course project for **CSC12002 - Advanced Databases (Cơ sở dữ liệu nâng cao)**, project code `2627.ADB.01`.
VNUHCM - University of Science, Faculty of Information Technology — Class CQ2024/1, Group 3.
Lab instructor: ThS. Tiết Gia Hồng.

---

## Quick Start (Zero → Running Demo App)

### 1. Configure `.env`
```bash
cp .env.example .env
```
By default, `.env` uses `MSSQL_SA_PASSWORD=FitLife_StrongPass!2026` on port `1433`.

### 2. Generate Seed Data
Pick **one** profile:
```bash
# Option A — Smoke (~7.5k rows, < 1 sec, fast for frontend dev)
python3 data-gen/generate.py --profile smoke --output ./seed-data/smoke

# Option B — Benchmark (7.53M rows / 6.42M CHECK_IN, ~1 min, for real Baseline vs Tuned demo)
python3 data-gen/generate.py --profile benchmark --output ./seed-data/benchmark
```
Then set `FITLIFE_SEED_SUBDIR=smoke` (or `benchmark`) in `.env`.

### 3. Start SQL Server & Auto-Initialize Both Databases
```bash
docker compose up -d --build
docker compose logs -f db-init
```
Wait until you see **`FitLife Hub database initialization complete.`**.
`db-init` automatically creates and verifies two databases with identical data:
- **`FitLifeHub`** — **Baseline** (unpartitioned, schema + SPs + 5 business-rule filtered unique indexes)
- **`FitLifeHubPartitioned`** — **Partitioned** (`CHECK_IN` partitioned monthly via `db/05_partition.sql`)

### 4. Apply Tuned Indexes to `FitLifeHubPartitioned`
Run `db/04_indexes.sql` **only on `FitLifeHubPartitioned`** so you can compare **Baseline vs. Tuned** live in the app:
```bash
docker compose exec -T -w /workspace db sh -c \
  'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" /opt/mssql-tools18/bin/sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHubPartitioned -i /workspace/db/04_indexes.sql'
```

### 5. Run the Demo App (Node.js + Express + React)
Open two terminals:

**Terminal 1 — Express API (`http://localhost:4000`):**
```bash
cp api/.env.example api/.env
# Make sure DB_PASSWORD in api/.env matches MSSQL_SA_PASSWORD in .env (default: FitLife_StrongPass!2026)
npm --prefix api install
npm --prefix api run dev
```

**Terminal 2 — React + Vite Frontend (`http://localhost:5173`):**
```bash
npm --prefix web install
npm --prefix web run dev
```

Open **`http://localhost:5173`**, switch between **Baseline** and **Tuned** in the bottom-left sidebar, and test live SP execution with real server-side SQL latency (`ms`).

---

## Switching Between `smoke` and `benchmark` (or Full Reset)

```bash
# Wipe DB volume and re-initialize from scratch using FITLIFE_SEED_SUBDIR in .env
docker compose down -v
docker compose up -d
docker compose logs -f db-init
```
Then re-run Step 4 (`db/04_indexes.sql` on `FitLifeHubPartitioned`).

---

## Team Module Guide (Mốc 3 — Adding Your Tab Without Merge Conflicts)

Each member owns **1 Express route file** and **1 React tab file**. Reuse `execProc(mode, procName, inputs, outputs)` in [api/src/db.js](api/src/db.js) and `<ResultPanel />` in [web/src/components/ResultPanel.jsx](web/src/components/ResultPanel.jsx):

| Module | Owner | Scenarios | Express Route | React Tab |
|---|---|---|---|---|
| Check-in & Members | Bảo (`FL-20`) | KB1, KB2, FL-08 | [api/src/routes/checkin.js](api/src/routes/checkin.js) | [web/src/tabs/CheckInTab.jsx](web/src/tabs/CheckInTab.jsx) |
| PT & HR | Thư (`FL-21`) | KB3.1–3.2, KB4.1–4.3 | [api/src/routes/pt.js](api/src/routes/pt.js) | [web/src/tabs/PtTab.jsx](web/src/tabs/PtTab.jsx) |
| Retail, Billing & Tier | Dung (`FL-22`) | KB7, KB8, KB9 | [api/src/routes/billing.js](api/src/routes/billing.js) | [web/src/tabs/BillingTab.jsx](web/src/tabs/BillingTab.jsx) |
| Branch & Reporting | Đăng (`FL-23`) | KB5, KB6, FL-07 | [api/src/routes/reporting.js](api/src/routes/reporting.js) | [web/src/tabs/ReportingTab.jsx](web/src/tabs/ReportingTab.jsx) |

---

## Phase 2 Scenarios & Measured Impact (`benchmark`: 6.42M `CHECK_IN`)

| ID | Scenario | Main Technique | Before → After (Actual Time) |
|---|---|---|---|
| **KB1–KB2** | Gate check-in (`< 50 ms`) & check-out | `UX_CHECK_IN_LuotMo` + `IX_HOA_DON_MaHV_TrangThai` | `66–69 ms` → **`10 ms`** (`-56 ms`) |
| **KB3** | PT booking, cancel & double-booking guard | 2 filtered unique indexes (`Đã đặt`), ordered locking | 0 double-bookings, 0 deadlocks (`FL-09`/`FL-10`) |
| **KB4** | PT monthly commission & branch transfer | Work-history join + `IX_LICH_HEN_PT_HoanThanh_NgayGioTap` | `LICH_HEN_PT` reads `2.140` → **`73`** (`+0` write penalty KB3.1) |
| **KB5** | Hourly branch occupancy (`CN01`, month boundary) | `IX_CHECK_IN_MaCN_ThoiGianVao` (aligned) + `CHECK_IN` partition | `16.089 ms` → **`200 ms`** (`-15,9 s`) |
| **KB6** | Daily revenue (12-month chain) & repair | Denormalized `TH_DOANH_THU_NGAY` + protected repair | `2.796 ms` → **`19 ms`** (`-2,78 s`) |
| **KB7** | Atomic invoice payment | Shared lock order + `IX_LICH_SU_DIEM_MaHD` | `26–28 ms` → **`2–5 ms`** (`-21 ms`) |
| **KB8** | Paid-invoice cancellation (7-day rule) | Bound `CHECK_IN` by `@KichHoatSomNhat` + `IX_LICH_SU_DIEM_MaHD` | `1.589 ms` → **`85 ms`** (`-1,50 s`) |
| **KB9** | Nightly tier review (80k members) | `TH_CHI_TIEU_NGAY` Stream Aggregate + SQL Agent job `02:00` | `178–240 ms` → **`63 ms`** (`-115 ms`) |

---

## Repository Structure

```text
db/
  constants.sql              Shared SQLCMD literals
  01_schema.sql              18 tables, PKs, CHECKs, 5 filtered unique indexes, RCSI
  02_procs.sql               Master SP loader (:r all 4 subsystem SP files)
  04_indexes.sql             Final consolidated 6 performance indexes (Tuned)
  05_partition.sql           Monthly RANGE RIGHT partitioning on CHECK_IN(ThoiGianVao)
  06_jobs_banle.sql          SQL Server Agent nightly tier review job (KB9)
data-gen/                    Deterministic Python CSV generator, BULK INSERT loader & verifier
docker/                      Container auto-initialization script (init-db.sh)
api/                         Node.js + Express REST API (calls SPs & measures SQL ms)
web/                         React + Vite Demo App (Baseline vs Tuned toggle + 4 tabs)
tests/                       Concurrency race tests & resettable fixtures (checkin, pt_qlns, banle)
bench/                       SSMS benchmark scripts, logs, and actual .sqlplan files
docs/                        Schema, demo contract, index/trigger design, Query-Relation Matrix, reports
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
