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
| 2 | Physical design, 8 scenarios, indexes and partitions, before/after measurements, demo app | In progress (deadline: 27/12/2026) |
 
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
| Data generation | Python + Faker, CSV, `BULK INSERT` |
| Load testing | k6 or a parallel-session script |
| Tracking | Jira |
| Docs | Typst (report), draw.io (diagrams) |
 
## Repository structure
 
```
docs/
	diagrams/        C1/C2 diagrams
	report/          Typst sources, figures
db/
	01_schema.sql    tables, keys, CHECK constraints
	02_procs.sql     stored procedures
	03_triggers.sql  triggers
	04_indexes.sql   indexes
	05_partition.sql partition function and scheme
	06_jobs.sql      SQL Server Agent jobs
	seed/            master data
data-gen/          data generator scripts (70,000+ rows per demo table)
api/               ASP.NET Core Web API and Check-in Service
web/               frontend
bench/             before/after scripts, execution plans, timing results
```
 
Folders are created as work lands, so some may not exist yet.
 
## Getting started
 
### 1. Run SQL Server (Docker)
 
```bash
docker run --name fitlife-sql \
	-e ACCEPT_EULA=Y \
	-e MSSQL_PID=Developer \
	-e MSSQL_AGENT_ENABLED=true \
	-e MSSQL_SA_PASSWORD='<your-strong-password>' \
	-p 1433:1433 -d mcr.microsoft.com/mssql/server:2022-latest
```
 
Everyone should use the same SQL Server version so execution plans are comparable.
 
### 2. Create the database
 
Run the scripts in `db/` in numeric order (`01_schema.sql` first).
 
### 3. Generate data
 
TODO: document the generator command and row counts.
 
### 4. Run the API and web app
 
TODO: add commands once `api/` and `web/` exist.
 
## Phase 2 scenarios
 
| # | Scenario | Type | Main technique |
|---|---|---|---|
| 1 | Gate check-in | read + write | covering index, one-transaction proc |
| 2 | Check-out and open-visit lookup | read + write | filtered index |
| 3 | PT booking and cancel | read + write | filtered unique index, locking |
| 4 | Payment | read + write | atomic transaction, summary tables |
| 5 | Paid-invoice cancel | read + write | atomic reversal |
| 6 | Occupancy and revenue reports | read | partitioning, daily summaries |
| 7 | Nightly tier review | read + write | incremental spend table |
| 8 | PT commission | read | work-history interval join |
 
