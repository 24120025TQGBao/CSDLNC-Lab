# FitLife Hub: Gym Chain Management Database

Course project for **CSC12002 - Advanced Databases (Cơ sở dữ liệu nâng cao)**, project code `2627.ADB.01`.
VNUHCM - University of Science, Faculty of Information Technology. Class CQ2024/1, Group 3.
Lab instructor: ThS. Tiết Gia Hồng.

## Overview

FitLife Hub is a chain of 12 branches sharing one central database. Each branch offers gym / yoga / group classes, 1-on-1 personal training (PT), spa / sauna, and a retail shop.

The project designs a relational database (18 relations) and then tunes it for the five problems in the brief:

1. Check-in congestion at peak hours (access check in under 50 ms)
2. PT double-booking under concurrent requests
3. Log growth and slow reports (partitioning and summary tables)
4. Expensive membership tier and points recalculation
5. Accurate PT commission across branch transfers (work history)

## Phases

| Phase | Scope | Status |
|---|---|---|
| 1 | Business process, frequency table, ERD, logical schema, constraints, normal forms | Done (report, Nov 2026) |
| 2 | Physical design, 8 scenarios, indexes and partitions, before/after measurements, demo app | In progress (deadline: 31/12/2026) |

## Architecture

See `docs/diagrams/FitLife_C1_C2_merged.drawio` (C1 system context and C2 containers).

- **Web app**: React SPA (or WinForms), role-based UI
- **Backend API**: ASP.NET Core Web API, calls stored procedures
- **Check-in Service**: ASP.NET Core Minimal API for gate scanners
- **Database**: Microsoft SQL Server, with stored procedures, triggers, indexes and partitions
- **Nightly job**: SQL Server Agent job (tier review, reconciliation, package expiry)
- **External (mocked)**: VNPay / card gateway, gate scanner devices

## Tech stack

| Layer | Choice |
|---|---|
| Database | SQL Server 2022 Developer edition (SQL Server Agent enabled) |
| DB tools | SSMS or Azure Data Studio, Query Store, actual execution plans |
| Backend | .NET 8, ASP.NET Core, Microsoft.Data.SqlClient (Dapper or ADO.NET) |
| Frontend | React + Vite (or WinForms) |
| Data generation | Python 3.10+, CSV, `BULK INSERT` |
| Load testing | k6 or a parallel-session script |
| Tracking | Jira |
| Docs | Typst (report), draw.io (diagrams) |

## Repository structure

```
docs/
	schema.md            physical schema, constraints, indexes, and partitioning guide
	data-generation.md   data generator, profiles, bulk load, and verification guide
	demo-contract.md     shared scenario contract, lock order, and measurement plan
	diagrams/            C1/C2 diagrams
	report/              report PDFs, Typst sources, figures
	references/          project brief and submission requirements
db/
	constants.sql        shared SQLCMD literals
	01_schema.sql        tables, keys, CHECK constraints, business-rule indexes
	02_procs.sql         stored procedures
	03_triggers.sql      triggers
	04_indexes.sql       indexes
	05_partition.sql     partition function and scheme (CHECK_IN)
	06_jobs.sql          SQL Server Agent jobs
data-gen/              data generator scripts (70,000+ rows per demo table in benchmark)
docker/                container initialization script (init-db.sh)
Dockerfile             SQL Server 2022 image with db/ and data-gen/ scripts
docker-compose.yml     SQL Server 2022 + automatic schema initialization
.env.example           sample environment variables for Docker Compose
api/                   ASP.NET Core Web API and Check-in Service
web/                   frontend
bench/                 before/after scripts, execution plans, timing results
```

Folders are created as work lands, so some may not exist yet.

## Getting started

See [docs/schema.md](docs/schema.md) for the full 18-table physical schema, [docs/data-generation.md](docs/data-generation.md) for data generation profiles and verification rules, and [docs/demo-contract.md](docs/demo-contract.md) for the transaction order, report definitions, and measurement plan.

### Option A: Run with Docker Compose (recommended)

1. **Configure environment variables:**
   ```bash
   cp .env.example .env
   # Edit .env and set a strong MSSQL_SA_PASSWORD
   ```

2. **Start SQL Server and initialize both databases (`FitLifeHub` and `FitLifeHubPartitioned`):**
   ```bash
   mkdir -p seed-data
   docker compose up -d --build
   ```
   The `db` service starts SQL Server 2022 Developer edition on port `1433` with a persistent volume (`mssql_data`). Once healthy, `db-init` runs [docker/init-db.sh](docker/init-db.sh) to create `FitLifeHub` (baseline) and `FitLifeHubPartitioned` (baseline + `CHECK_IN` monthly partitioning) with `COLLATE Vietnamese_100_CI_AS`. Check initialization logs with:
   ```bash
   docker compose logs db-init
   ```

3. **Generate, load, and verify seed data:**
   ```bash
   # Generate a small smoke snapshot into ./seed-data/smoke (mounted at /seed/smoke)
   python3 data-gen/generate.py --profile smoke --output ./seed-data/smoke

   # Load into FitLifeHub and verify
   docker compose exec -T db sh -c \
     'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" /opt/mssql-tools18/bin/sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHub -v SeedDir=/seed/smoke -i /workspace/data-gen/load.sql'
   docker compose exec -T -w /workspace db sh -c \
     'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" /opt/mssql-tools18/bin/sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHub -v AsOf=2026-12-12 -i /workspace/data-gen/verify.sql'
   ```
   *(Tip: to load automatically on startup, generate `./seed-data/smoke` first and set `FITLIFE_SEED_SUBDIR=smoke` in `.env` before running `docker compose up -d`.)*

4. **Stop or reset the database:**
   ```bash
   docker compose down        # stop containers, keep database volume
   docker compose down -v     # stop containers and wipe database volume
   ```

### Option B: Run with standalone Docker

Build and start the container from [Dockerfile](Dockerfile), then run the bundled initializer:

```bash
docker build -t fitlife-sql .
docker run --name fitlife-sql \
  -e MSSQL_SA_PASSWORD='<your-strong-password>' \
  -p 1433:1433 \
  -v "$(pwd)/seed-data:/seed:ro" \
  -d fitlife-sql

# Initialize FitLifeHub and FitLifeHubPartitioned
docker exec -e MSSQL_SA_PASSWORD='<your-strong-password>' fitlife-sql /workspace/docker/init-db.sh
```

For manual `sqlcmd` execution from the host, define a helper:

```bash
fitlife_sql() {
  docker exec -i -w /workspace fitlife-sql sh -c \
    'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" exec /opt/mssql-tools18/bin/sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 "$@"' sh "$@"
}
```

Everyone should use the same SQL Server 2022 image so execution plans are comparable.

### Benchmark dataset

For performance measurements (all 8 large demo tables >= 70,000 rows), generate `--profile benchmark` and load the same CSVs into both `FitLifeHub` and `FitLifeHubPartitioned`:

```bash
python3 data-gen/generate.py --profile benchmark --output ./seed-data/benchmark
```

The shared [volume config](data-gen/volume.json) sets the 80,000-member benchmark across 12 branches (~6.42M check-ins, 160,061 PT appointments, 40,061 purchased PT packages). Historical events run from 12 December 2025 through 11 December 2026, with future PT slots extending 14 days. `manifest.json` records exact counts, branch capacities, seed, and dates. If you pass a different `--as-of YYYY-MM-DD`, use the same date for `AsOf` when verifying and adjust partition boundaries in [db/05_partition.sql](db/05_partition.sql) if needed.

### Run the API and web app (Node.js + Express + React)

1. **Configure and start the Express API (`api/`, port `4000`):**
   ```bash
   cp api/.env.example api/.env
   # Edit api/.env and set DB_PASSWORD (matching your SQL Server SA password)
   npm --prefix api install
   npm --prefix api run dev
   ```

2. **Start the React + Vite demo app (`web/`, port `5173`):**
   ```bash
   npm --prefix web install
   npm --prefix web run dev
   ```
   Open `http://localhost:5173` to toggle **Baseline (`FitLifeHub`)** vs. **Tuned (`FitLifeHubPartitioned`)**, run stored procedures, and compare response times (`ms`).

3. **Subsystem integration points (zero-conflict split):**
   - **Check-in (FL-20 — Bảo):** `api/src/routes/checkin.js` + `web/src/tabs/CheckInTab.jsx`
   - **PT & HR (FL-21 — Thư):** `api/src/routes/pt.js` + `web/src/tabs/PtTab.jsx`
   - **Billing & Tier (FL-22 — Dung):** `api/src/routes/billing.js` + `web/src/tabs/BillingTab.jsx`
   - **Branch & Reporting (FL-23 — Đăng):** `api/src/routes/reporting.js` + `web/src/tabs/ReportingTab.jsx`

## Phase 2 scenarios

| ID | Scenario | Type | Main technique |
|---|---|---|---|
| KB1 | Gate check-in | read + write | member-keyed lookup, one transaction |
| KB2 | Check-out and open-visit lookup | read + write | filtered index |
| KB3 | PT booking and cancellation | read + write | two filtered unique indexes, ordered locking |
| KB4 | PT commission and staff transfers | read + write | work-history interval join |
| KB5 | Hourly occupancy | read | top-of-hour snapshot |
| KB6 | Daily revenue and reconciliation | read + write | signed postings and daily summary |
| KB7 | Payment | read + write | atomic transaction, summary tables |
| KB8 | Paid-invoice cancellation | read + write | atomic reversal on cancellation date |
| KB9 | Nightly tier review | read + write | daily eligible-spend summary |
