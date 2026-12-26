#!/usr/bin/env bash
# Đo hiệu năng phân hệ Bán lẻ trên FitLifeHub_Bench qua 4 cấu hình, lưu log vào bench/banle/results.
#   C0_Baseline      : chỉ index của db/01_schema.sql, thủ tục KB8 gốc (bản trên master)
#   C1_Nhom1         : + 3 index nhóm 1 (LICH_SU_DIEM x2, HOI_VIEN.SDT), thủ tục KB8 gốc
#   C2_Nhom1_KB8moi  : nhóm 1 + thủ tục KB8 đã thêm điều kiện ThoiGianVao >= NgayThanhToan
#   C3_Nhom1_Nhom2   : nhóm 1 + 2 index nhóm 2 (CHECK_IN, LICH_HEN_PT theo MaGoiDaMua), thủ tục KB8 gốc
# Kết thúc: gỡ nhóm 2, giữ nhóm 1 và thủ tục KB8 mới (đúng cấu hình đề xuất trong db/04_indexes_banle.sql).
# Chạy từ thư mục gốc repo bằng Git Bash:  bash bench/banle/run_banle_benchmark.sh
set -euo pipefail
export MSYS_NO_PATHCONV=1
DB="${DB:-FitLifeHub_Bench}"
SO_LAN="${SO_LAN:-5}"
C=fitlife-sql
OUT=bench/banle/results
mkdir -p "$OUT/raw" "$OUT/plans"
docker exec -u 0 "$C" rm -rf /tmp/bench_banle
docker cp bench/banle "$C":/tmp/bench_banle
git show origin/master:db/02_procs_banle.sql > "$OUT/raw/02_procs_banle_goc.sql"
docker cp "$OUT/raw/02_procs_banle_goc.sql" "$C":/tmp/bench_banle/02_procs_banle_goc.sql
docker exec -u 0 "$C" sh -c "printf \"SET STATISTICS XML ON;\nEXEC sys.sp_set_session_context N'bench_lap', 1;\nGO\n\" > /tmp/bench_banle/xml_on.sql"

sq() { docker exec -i -w /workspace "$C" sh -c "SQLCMDPASSWORD=\"\$MSSQL_SA_PASSWORD\" /opt/mssql-tools18/bin/sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -I -f 65001 -y 0 -d $DB $*"; }
cai_proc() { sq -b -i "$1" > /dev/null; echo "   đã cài thủ tục từ $1"; }

cau_hinh() {
  local cfg="$1"
  echo "== $cfg: kích thước index"
  sq -i /tmp/bench_banle/kich_thuoc_index.sql > "$OUT/raw/${cfg}_kich_thuoc.txt"
  echo "== $cfg: chạy khởi động (bỏ kết quả)"
  sq -i /tmp/bench_banle/banle_index_benchmark.sql > "$OUT/raw/${cfg}_khoi_dong.txt"
  for k in $(seq 1 "$SO_LAN"); do
    echo "== $cfg: lần đo $k/$SO_LAN"
    sq -i /tmp/bench_banle/banle_index_benchmark.sql > "$OUT/raw/${cfg}_lan${k}.txt"
  done
  echo "== $cfg: lấy actual execution plan (mỗi ca chạy 1 lần)"
  sq -i /tmp/bench_banle/xml_on.sql,/tmp/bench_banle/banle_index_benchmark.sql > "$OUT/raw/${cfg}_plan.txt"
}

sq -i /tmp/bench_banle/xoa_index_ung_vien.sql
cai_proc /tmp/bench_banle/02_procs_banle_goc.sql
cau_hinh C0_Baseline

sq -i /tmp/bench_banle/ung_vien_nhom1.sql | tee "$OUT/raw/tao_index_nhom1.txt"
cau_hinh C1_Nhom1

cai_proc db/02_procs_banle.sql
cau_hinh C2_Nhom1_KB8moi

cai_proc /tmp/bench_banle/02_procs_banle_goc.sql
sq -i /tmp/bench_banle/ung_vien_nhom2.sql | tee "$OUT/raw/tao_index_nhom2.txt"
cau_hinh C3_Nhom1_Nhom2

echo "== Đưa DB về cấu hình đề xuất: gỡ nhóm 2, cài thủ tục KB8 mới"
sq -Q "\"DROP INDEX IF EXISTS IX_CHECK_IN_MaGoiDaMua ON dbo.CHECK_IN; DROP INDEX IF EXISTS IX_LICH_HEN_PT_MaGoiDaMua ON dbo.LICH_HEN_PT;\""
cai_proc db/02_procs_banle.sql
python -I bench/banle/tong_hop_ket_qua.py "$OUT"
