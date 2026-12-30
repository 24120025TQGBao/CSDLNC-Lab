#!/usr/bin/env bash
set -euo pipefail

SQLCMD="/opt/mssql-tools18/bin/sqlcmd"
HOST="${MSSQL_HOST:-127.0.0.1}"
PORT="${MSSQL_PORT:-1433}"
DB_NAME="${FITLIFE_DB:-FitLifeHub}"
PART_DB_NAME="${FITLIFE_PARTITIONED_DB:-FitLifeHubPartitioned}"
INIT_PARTITIONED="${FITLIFE_INIT_PARTITIONED:-true}"
SEED_SUBDIR="${FITLIFE_SEED_SUBDIR:-}"
AS_OF="${FITLIFE_AS_OF:-2026-12-12}"

if [[ -z "${MSSQL_SA_PASSWORD:-}" ]]; then
  echo "ERROR: MSSQL_SA_PASSWORD is not set." >&2
  exit 1
fi

export SQLCMDPASSWORD="${MSSQL_SA_PASSWORD}"
cd /workspace

run_sql() {
  "${SQLCMD}" -S "tcp:${HOST},${PORT}" -U sa -C -b -I -f 65001 "$@"
}

echo "Waiting for SQL Server at ${HOST}:${PORT}..."
for attempt in $(seq 1 30); do
  if run_sql -Q "SELECT 1" >/dev/null 2>&1; then
    break
  fi
  if [[ "${attempt}" -eq 30 ]]; then
    echo "ERROR: SQL Server did not become ready in time." >&2
    exit 1
  fi
  sleep 2
done

init_database() {
  local target_db="$1"
  local apply_partition="$2"

  echo "Ensuring database [${target_db}] exists..."
  run_sql -Q "IF DB_ID(N'${target_db}') IS NULL CREATE DATABASE [${target_db}] COLLATE Vietnamese_100_CI_AS;"

  local has_schema
  has_schema="$(run_sql -d "${target_db}" -h -1 -W -Q "SET NOCOUNT ON; SELECT CASE WHEN OBJECT_ID(N'dbo.HOI_VIEN', N'U') IS NULL THEN 0 ELSE 1 END;")"
  if [[ "${has_schema//[$'\r\n ']}" == "0" ]]; then
    echo "Applying baseline schema (db/01_schema.sql) to [${target_db}]..."
    run_sql -d "${target_db}" -i /workspace/db/01_schema.sql
  else
    echo "Schema already present in [${target_db}]; skipping 01_schema.sql."
  fi

  if [[ "${apply_partition}" == "true" ]]; then
    local has_part
    has_part="$(run_sql -d "${target_db}" -h -1 -W -Q "SET NOCOUNT ON; SELECT CASE WHEN EXISTS (SELECT 1 FROM sys.partition_functions WHERE name = N'pf_CheckIn_Thang') THEN 1 ELSE 0 END;")"
    if [[ "${has_part//[$'\r\n ']}" == "0" ]]; then
      echo "Applying CHECK_IN partitioning (db/05_partition.sql) to [${target_db}]..."
      run_sql -d "${target_db}" -i /workspace/db/05_partition.sql
    else
      echo "Partitioning already present in [${target_db}]; skipping 05_partition.sql."
    fi
  fi

  if [[ -f /workspace/db/02_procs.sql ]]; then
    echo "Applying stored procedures (db/02_procs.sql) to [${target_db}]..."
    run_sql -d "${target_db}" -i /workspace/db/02_procs.sql
  fi

  if [[ -f /workspace/db/03_functions.sql ]]; then
    echo "Applying user-defined functions (db/03_functions.sql) to [${target_db}]..."
    run_sql -d "${target_db}" -i /workspace/db/03_functions.sql
  fi

  if [[ -n "${SEED_SUBDIR}" ]]; then
    local seed_path="/seed/${SEED_SUBDIR}"
    local has_rows
    has_rows="$(run_sql -d "${target_db}" -h -1 -W -Q "SET NOCOUNT ON; SELECT CASE WHEN EXISTS (SELECT 1 FROM dbo.HOI_VIEN) THEN 1 ELSE 0 END;")"
    if [[ "${has_rows//[$'\r\n ']}" == "0" ]]; then
      echo "Bulk-loading seed data from ${seed_path} into [${target_db}]..."
      run_sql -d "${target_db}" -v SeedDir="${seed_path}" -i /workspace/data-gen/load.sql
      echo "Syncing retail sequences (usp_DongBoMaBanLe) in [${target_db}]..."
      run_sql -d "${target_db}" -Q "IF OBJECT_ID(N'dbo.usp_DongBoMaBanLe', N'P') IS NOT NULL EXEC dbo.usp_DongBoMaBanLe;"
      echo "Verifying seed data in [${target_db}] (AsOf=${AS_OF})..."
      run_sql -d "${target_db}" -v AsOf="${AS_OF}" -i /workspace/data-gen/verify.sql
    else
      echo "Database [${target_db}] already contains data; skipping bulk load."
    fi
  fi
}

init_database "${DB_NAME}" "false"

if [[ "${INIT_PARTITIONED}" == "true" ]]; then
  init_database "${PART_DB_NAME}" "true"
fi

echo "FitLife Hub database initialization complete."
