Trường Đại học Khoa học Tự nhiên, ĐHQG-HCM \
Khoa Công nghệ Thông tin \
Đồ án thực hành môn **CSC12002 - Cơ sở dữ liệu nâng cao** \
Lớp **CQ2024/1**, **Nhóm 3** \
# FitLife Hub - Hệ thống CSDL Quản lý Chuỗi Phòng tập
Giảng viên thực hành: **ThS. Tiết Gia Hồng**. \
Thành viên thực hiện:
- 24120025 - Thiều Quới Gia Bảo 
- 24120143 - Đỗ Quỳnh Anh Thư 
- 24120171 - Nguyễn Khánh Đăng 
- 24120175 - Nguyễn Hoàng Như Dung
---

## Yêu cầu môi trường

- **Docker** (`docker compose` v2, cấp tối thiểu 4 GB RAM cho SQL Server 2022)
- **Node.js 20+** và **npm** (chạy Express API `api/` và giao diện React + Vite `web/`)
- **Python 3.10+** (chỉ cần khi sinh dữ liệu CSV mẫu bằng `data-gen/generate.py`)

---

## Hướng dẫn chạy nhanh (Từ đầu → Ứng dụng Demo)

### Bước 1 - Cấu hình `.env`
```bash
cp .env.example .env
```
Các giá trị mặc định trong `.env`:
- `MSSQL_SA_PASSWORD=FitLife_StrongPass!2026`
- `MSSQL_PORT=1433`
- `FITLIFE_DB=FitLifeHub` (**Baseline**: chưa phân vùng, `0` chỉ mục hiệu năng `IX_*`)
- `FITLIFE_PARTITIONED_DB=FitLifeHubPartitioned` (**Tuned**: phân vùng `CHECK_IN` theo tháng + `6` chỉ mục hiệu năng `IX_*`)

### Bước 2 - Sinh dữ liệu mẫu
Chọn **một** bộ dữ liệu:
```bash
# Bộ A - Smoke (~7.500 dòng, < 1 giây - nhanh gọn để kiểm thử chức năng UI)
python3 data-gen/generate.py --profile smoke --output ./seed-data/smoke

# Bộ B - Benchmark (7,53 triệu dòng / 6,42 triệu dòng CHECK_IN, ~1 phút - dùng cho demo so sánh Baseline vs Tuned)
python3 data-gen/generate.py --profile benchmark --output ./seed-data/benchmark
```
Mở `.env` và đặt `FITLIFE_SEED_SUBDIR=smoke` (hoặc `benchmark`).

### Bước 3 - Khởi chạy SQL Server & tự động khởi tạo cả 2 CSDL
```bash
docker compose up -d --build
docker compose logs -f db-init
```
Chờ đến khi hiện **`FitLife Hub database initialization complete.`**.  
Script `docker/init-db.sh` tự động chạy lần lượt trên cả `FitLifeHub` và `FitLifeHubPartitioned`:
1. `db/01_schema.sql` (18 bảng, khóa chính, ràng buộc `CHECK`, 5 Filtered Unique Index nghiệp vụ, bật `RCSI`)
2. `db/05_partition.sql` *(chỉ chạy trên `FitLifeHubPartitioned` - 15 phân vùng theo tháng trên `CHECK_IN.ThoiGianVao`)*
3. `db/02_procs.sql` (nạp toàn bộ 4 file thủ tục của 4 phân hệ - 21 Stored Procedures + inline TVF `fn_FL06_NguonDoanhThuNgay`)
4. `db/03_functions.sql` (các hàm người dùng UDF: `fn_TinhHangHoiVien`, `fn_GoiHopLeVaoCong`)
5. `data-gen/load.sql` → `EXEC dbo.usp_DongBoMaBanLe` → `data-gen/verify.sql`

### Bước 4 - Cài đặt 6 chỉ mục hiệu năng lên riêng `FitLifeHubPartitioned`
Chỉ áp dụng [db/04_indexes.sql](db/04_indexes.sql) lên **`FitLifeHubPartitioned`** để giữ `FitLifeHub` làm CSDL Baseline đối chứng:

**Linux / macOS (Bash):**
```bash
docker compose exec -T -w /workspace db sh -c \
  'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" /opt/mssql-tools18/bin/sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHubPartitioned -i /workspace/db/04_indexes.sql'
```

**Windows (PowerShell):**
```powershell
docker compose exec -T -w /workspace db sh -c 'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" /opt/mssql-tools18/bin/sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 -d FitLifeHubPartitioned -i /workspace/db/04_indexes.sql'
```

*Các script SQL tùy chọn (không tự nạp bởi `init-db.sh`):*
- `db/06_jobs_banle.sql` - đăng ký SQL Server Agent job chạy lúc 02:00 hằng đêm (`usp_XetHangHangDem` → `usp_CapNhatGoiHetHan`).
- `db/03_triggers.sql` - 3 guard trigger bảo vệ tùy chọn (`#54001`–`#54003`; xem [docs/trigger-design.md](docs/trigger-design.md), mặc định tắt để nút đặt lại fixture demo có thể xóa dòng hóa đơn mẫu).

### Bước 5 - Chạy Express API & Ứng dụng Demo React
Mở **hai cửa sổ terminal**:

**Terminal 1 - Express API (`http://localhost:4000`):**
```bash
cp api/.env.example api/.env
# Đảm bảo DB_PASSWORD trong api/.env khớp MSSQL_SA_PASSWORD trong .env (mặc định: FitLife_StrongPass!2026)
npm --prefix api install
npm --prefix api run dev
```

**Terminal 2 - Giao diện React + Vite (`http://localhost:5173`):**
```bash
npm --prefix web install
npm --prefix web run dev
```

Mở trình duyệt tại **`http://localhost:5173`**:
- Kiểm tra thẻ **Cấu hình SQL Server** ở góc dưới bên trái:
  - **Baseline** → `FitLifeHub` · `Unpartitioned` · `0 IX_*`
  - **Tuned** → `FitLifeHubPartitioned` · `Partitioned` · `6 IX_*`
- **4 tab vận hành** (`Quầy Check-in / Ra vào`, `Lịch hẹn PT & Nhân sự`, `Bán lẻ, Hóa đơn & Hạng`, `Chi nhánh & Báo cáo`) mô phỏng quy trình nghiệp vụ thực tế.
- **Phòng Đo Hiệu Năng (Lab)** tách riêng các bài đo đối chiếu (`Baseline vs Tuned`), đo tổn thất ghi CRUD (`POST /api/system/compare-crud-overhead`), kiểm thử tranh chấp đồng thời (`Promise.all`) và đặt lại fixture 1 chạm (`Reset Fixture FL-08`).

---

## Chuyển đổi `smoke` ↔ `benchmark` (hoặc Reset toàn bộ CSDL)

```bash
# 1. Cập nhật FITLIFE_SEED_SUBDIR trong .env (smoke hoặc benchmark)
# 2. Xóa volume và khởi tạo lại
docker compose down -v
docker compose up -d
docker compose logs -f db-init
# 3. Chạy lại Bước 4 (cài db/04_indexes.sql lên FitLifeHubPartitioned)
```

---

## Cấu trúc phân hệ ứng dụng Demo

Mỗi thành viên phụ trách **1 file route Express** và **1 file tab React** riêng biệt (không xung đột khi hợp nhất).

### Thành phần dùng chung
- **Backend ([api/src/db.js](api/src/db.js)):**
  - `execProc(mode, procName, inputs, outputs)` - định tuyến tới `FitLifeHub` (`mode='baseline'`) hoặc `FitLifeHubPartitioned` (`mode='tuned'`), đo độ trễ SQL bằng `process.hrtime.bigint()`, trả về `{ ok, mode, database, elapsedMs, rows, recordsets, output, error: { number, message } }`.
  - `execQuery(mode, sqlText, inputs)` - phục vụ truy vấn danh mục/dropdown.
- **Frontend:**
  - `apiRequest(path, { method, body })` trong [web/src/api.js](web/src/api.js) - đo thêm thời gian khứ hồi `clientMs`.
  - `<ResultPanel result={res} slaMs={50} />` trong [web/src/components/ResultPanel.jsx](web/src/components/ResultPanel.jsx) - hiển thị thời gian SQL (`ms`), API RTT, nhãn CSDL, mã lỗi `#number` và bảng dữ liệu.

### Phân công phân hệ & Ánh xạ thủ tục

| Phân hệ | Phụ trách | Backend | Frontend | Stored Procedures ánh xạ |
|---|---|---|---|---|
| **Hội viên, Check-in & Lab** | Bảo (`FL-20` ✅) | [api/src/routes/checkin.js](api/src/routes/checkin.js) | [web/src/tabs/CheckInTab.jsx](web/src/tabs/CheckInTab.jsx) + [BenchmarkLabTab.jsx](web/src/tabs/BenchmarkLabTab.jsx) | `usp_CheckIn_VaoCong`, `usp_CheckIn_TraLuotMo`, `usp_CheckIn_CheckOut` |
| **Lịch hẹn PT & Nhân sự** | Thư (`FL-21` ✅) | [api/src/routes/pt.js](api/src/routes/pt.js) | [web/src/tabs/PtTab.jsx](web/src/tabs/PtTab.jsx) | `usp_LichHenPT_DatLich`, `usp_LichHenPT_ChuyenTrangThai`, `usp_LichHenPT_ChuyenGiaoPT`, `usp_PT_TinhHoaHongThang`, `usp_NhanVien_DieuChuyenChiNhanh`, `usp_PT_DoiSoatLichSuCongTac` |
| **Bán lẻ, Hóa đơn & Hạng** | Dung (`FL-22` ✅) | [api/src/routes/billing.js](api/src/routes/billing.js) | [web/src/tabs/BillingTab.jsx](web/src/tabs/BillingTab.jsx) | `usp_ThanhToanHoaDon`, `usp_HuyHoaDonDaThanhToan`, `usp_XetHangHangDem`, `usp_DoiSoatHangTuHoaDon` |
| **Chi nhánh & Báo cáo** | Đăng (`FL-23` ✅) | [api/src/routes/reporting.js](api/src/routes/reporting.js) | [web/src/tabs/ReportingTab.jsx](web/src/tabs/ReportingTab.jsx) | `usp_BaoCao_LapDayTheoGio`, `usp_BaoCao_DoanhThuNgay`, `usp_DoiSoat_DoanhThuNgay`, `usp_ChiNhanh_TaoMoi`, `usp_ChiNhanh_CapNhatThongTinVaDichVu` |

---

## Xử lý lỗi thường gặp

- **`Login failed for user 'sa'` trên ứng dụng web:** `DB_PASSWORD` trong `api/.env` không khớp `MSSQL_SA_PASSWORD` trong `.env` (hoặc đang có container SQL Server khác chiếm cổng `1433`). Đồng bộ lại mật khẩu và khởi động lại `npm --prefix api run dev`.
- **`port 1433 already allocated`:** Dừng container SQL Server khác đang chạy (`docker ps` → `docker stop <tên>`) trước khi chạy `docker compose up -d`.
- **`--output must be empty` khi chạy `generate.py`:** Thư mục `./seed-data/smoke` hoặc `./seed-data/benchmark` đã tồn tại - dùng lại dữ liệu sẵn có hoặc xóa thư mục trước khi sinh lại.

---

## Kết quả đo kiểm hiệu năng Giai đoạn 2 (`benchmark`: 6,42 triệu dòng `CHECK_IN`)

| Mã | Kịch bản | Kỹ thuật chính | Trước → Sau (Thời gian thực tế) |
|---|---|---|---|
| **KB1–KB2** | Check-in tại cổng (`< 50 ms`) & Check-out | `UX_CHECK_IN_LuotMo` + `IX_HOA_DON_MaHV_TrangThai` | `~28–30 ms` → **`~3 ms`** *(warm KB1)* / `66–69 ms` → **`10 ms`** *(KB1+KB2)* |
| **KB3** | Đặt lịch PT, hủy biên 2h & chống đặt trùng | 2 Filtered Unique Index (`Đã đặt`), khóa theo thứ tự | 0 đặt trùng, 0 deadlock (`FL-09`/`FL-10`) |
| **KB4** | Hoa hồng tháng PT & điều chuyển nhân sự | Kết lịch sử công tác + `IX_LICH_HEN_PT_HoanThanh_NgayGioTap` | Reads `LICH_HEN_PT`: `2.140` → **`73`** (`+0` write penalty cho `KB3.1`) |
| **KB5** | Lấp đầy theo giờ (`CN01`, biên tháng) | `IX_CHECK_IN_MaCN_ThoiGianVao` (aligned) + phân vùng `CHECK_IN` | `16.089 ms` → **`200 ms`** *(C3)* / **`216 ms`** *(C4)*; có cận 1–2 ngày: `4–8 ms` → **`1–2 ms`** |
| **KB6** | Doanh thu ngày (toàn chuỗi 12 tháng) & đối soát | Bảng tổng hợp `TH_DOANH_THU_NGAY` + đối soát sửa bảo vệ | `2.796 ms` → **`19 ms`** (`-2,78 s`) |
| **KB7** | Thanh toán hóa đơn nguyên tử | Thứ tự khóa chung + `IX_LICH_SU_DIEM_MaHD` | `26–28 ms` → **`2–5 ms`** (`-21 ms`) |
| **KB8** | Hủy hóa đơn đã thanh toán (biên 7 ngày) | Chặn cận dưới `CHECK_IN` theo `@KichHoatSomNhat` + `IX_LICH_SU_DIEM_MaHD` | `1.589 ms` → **`85 ms`** (`-1,50 s`) |
| **KB9** | Xét hạng hằng đêm (80.000 hội viên) | `TH_CHI_TIEU_NGAY` Stream Aggregate + SQL Agent job `02:00` | Gom chi tiêu (`HOA_DON` → `TH_CHI_TIEU_NGAY`): `143 ms` → **`60 ms`** (`2.731` → `904` LR); cả SP `~484–544 ms` |

---

## Cấu trúc thư mục

```text
db/
  constants.sql              Hằng số dùng chung cho SQLCMD
  01_schema.sql              18 bảng, PK, CHECK, 5 Filtered Unique Index, bật RCSI
  02_procs.sql               File nạp tổng 4 phân hệ SP (21 thủ tục + fn_FL06_NguonDoanhThuNgay)
  03_functions.sql           Hàm người dùng UDF (fn_TinhHangHoiVien, fn_GoiHopLeVaoCong)
  03_triggers.sql            3 guard trigger bảo vệ tùy chọn (54001–54003)
  04_indexes.sql             6 chỉ mục hiệu năng chốt sau đo kiểm (Tuned)
  05_partition.sql           Phân vùng tháng RANGE RIGHT trên CHECK_IN(ThoiGianVao)
  06_jobs_banle.sql          SQL Server Agent job 02:00 (xét hạng KB9 + quét gói hết hạn)
data-gen/                    Bộ sinh CSV tất định (Python), script BULK INSERT & verify
docker/                      Script tự động khởi tạo container SQL Server (init-db.sh)
api/                         REST API Node.js + Express (gọi SP & đo độ trễ SQL theo ms)
web/                         Ứng dụng Demo React + Vite (4 tab vận hành + Phòng Đo Hiệu Năng)
tests/                       Bộ test đồng thời (race test) & fixture tái lập (checkin, pt_qlns, banle)
bench/                       Script đo hiệu năng SSMS, log STATISTICS IO/TIME & file .sqlplan
report/                      Báo cáo tổng hợp GĐ1 & GĐ2 viết bằng Typst (main.typ, Report2.pdf, hình vẽ)
```

---

## Hàm tiện ích `sqlcmd`

```bash
fitlife_sql() {
  docker compose exec -T -w /workspace db sh -c \
    'SQLCMDPASSWORD="$MSSQL_SA_PASSWORD" exec /opt/mssql-tools18/bin/sqlcmd -S tcp:127.0.0.1,1433 -U sa -C -b -I -f 65001 "$@"' sh "$@"
}

# Ví dụ: chạy bộ kiểm thử ca biên FL-08
fitlife_sql -d FitLifeHub -i tests/checkin/test_FL08_checkin_edge_cases.sql
```
