#!/usr/bin/env bash
# Đo bổ sung: review clustered index, chi phí ghi từng dòng, ứng viên index bị loại, cache lạnh.
#   D0_Baseline   : chỉ index của db/01_schema.sql
#   D1_DeXuat     : 3 index trong db/04_indexes_banle.sql
#   D2_UngVienLoai: thay IX_HOI_VIEN_SDT bằng bản INCLUDE 3 cột, thay IX_LICH_SU_DIEM_MaHD bằng bản không lọc,
#                   thêm TH_CHI_TIEU_NGAY(Ngay) và HOA_DON(NgayThanhToan)
# Kết thúc: trả DB về D1_DeXuat. Chạy từ thư mục gốc repo:  bash bench/banle/run_bo_sung.sh
set -euo pipefail
export MSYS_NO_PATHCONV=1
DB="${DB:-FitLifeHub_Bench}"
SO_LAN="${SO_LAN:-5}"
C=fitlife-sql
OUT=bench/banle/results
mkdir -p "$OUT/raw" "$OUT/plans"
docker exec -u 0 "$C" rm -rf /tmp/bench_banle
docker cp bench/banle "$C":/tmp/bench_banle
docker exec -u 0 "$C" sh -c "printf \"SET STATISTICS XML ON;\nEXEC sys.sp_set_session_context N'bench_lap', 1;\nGO\n\" > /tmp/bench_banle/xml_on.sql"
sq() { docker exec -i -w /workspace "$C" sh -c "SQLCMDPASSWORD=\"\$MSSQL_SA_PASSWORD\" /opt/mssql-tools18/bin/sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -I -f 65001 -y 0 -d $DB $*"; }

do_cau_hinh() {
  local cfg="$1"
  echo "== $cfg"
  sq -i /tmp/bench_banle/kich_thuoc_index.sql > "$OUT/raw/${cfg}_kich_thuoc.txt"
  sq -i /tmp/bench_banle/banle_do_bo_sung.sql > /dev/null
  for k in $(seq 1 "$SO_LAN"); do
    sq -i /tmp/bench_banle/banle_do_bo_sung.sql > "$OUT/raw/${cfg}_bosung${k}.txt"
  done
  sq -i /tmp/bench_banle/xml_on.sql,/tmp/bench_banle/banle_do_bo_sung.sql > "$OUT/raw/${cfg}_plan.txt"
  sq -i /tmp/bench_banle/cache_lanh.sql > "$OUT/raw/${cfg}_cache_lanh.txt"
}

sq -i /tmp/bench_banle/xoa_index_ung_vien.sql,/tmp/bench_banle/xoa_ung_vien_loai.sql
sq -i /tmp/bench_banle/clustered_review.sql > "$OUT/raw/clustered_review.txt"
do_cau_hinh D0_Baseline
sq -i /tmp/bench_banle/ung_vien_nhom1.sql > /dev/null
do_cau_hinh D1_DeXuat
sq -i /tmp/bench_banle/ung_vien_loai.sql | tee "$OUT/raw/tao_ung_vien_loai.txt"
do_cau_hinh D2_UngVienLoai
echo "== Trả DB về cấu hình đề xuất"
sq -i /tmp/bench_banle/xoa_ung_vien_loai.sql,/tmp/bench_banle/ung_vien_nhom1.sql > /dev/null
python -I bench/banle/tong_hop_ket_qua.py "$OUT" D0_Baseline,D1_DeXuat,D2_UngVienLoai tong_hop_bo_sung.md "bosung*"
