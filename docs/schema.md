# FitLife Hub Database Schema

This document describes the physical database schema implemented in [db/01_schema.sql](../db/01_schema.sql), [db/constants.sql](../db/constants.sql), and [db/05_partition.sql](../db/05_partition.sql) for Microsoft SQL Server 2022 (`COLLATE Vietnamese_100_CI_AS`).

## 1. Database Configuration

- **Collation:** `Vietnamese_100_CI_AS` (database-level).
- **Concurrency:** `READ_COMMITTED_SNAPSHOT ON` (RCSI) is enabled in [db/01_schema.sql](../db/01_schema.sql) for both baseline and partitioned databases. Routine reads use row versioning; write paths acquire explicit locks (`UPDLOCK, HOLDLOCK`) in the shared lock order defined in [docs/demo-contract.md](demo-contract.md).
- **Required `SET` options:** `ANSI_NULLS ON`, `ANSI_PADDING ON`, `ANSI_WARNINGS ON`, `ARITHABORT ON`, `CONCAT_NULL_YIELDS_NULL ON`, `QUOTED_IDENTIFIER ON`, `NUMERIC_ROUNDABORT OFF`, and `XACT_ABORT ON` (required for filtered indexes).
- **Shared literals:** [db/constants.sql](../db/constants.sql) defines SQLCMD `:setvar` variables shared across DDL, verification, and the Python data generator.

## 2. Tables Overview (18 Relations)

### Master & Reference Tables

| Table | Primary Key | Purpose | Key Constraints / Rules |
|---|---|---|---|
| `HOI_VIEN` | `MaHV CHAR(10)` | Member profiles, points, 12-month spend cache, tier | `DiemHienCo >= 0`, `ChiTieu12Thang DECIMAL(12,2) >= 0`, `HangHoiVien VARCHAR(8) IN ('Silver','Gold','Platinum')`, `TrangThai IN ('Đang hoạt động','Bị khóa','Ngừng sử dụng')`, `CCCD` 12 ASCII digits, filtered unique `UX_HOI_VIEN_CCCD` |
| `DICH_VU` | `MaDV VARCHAR(10)` | Service catalog (`GYM`, `YOGA`, `GROUPX`, `PT`, `SPA`) | Non-empty `MaDV`, `TenDV` |
| `SAN_PHAM` | `MaSP CHAR(7)` | Retail product catalog | `GiaBan INT > 0`, `TrangThai IN ('Đang bán','Ngừng kinh doanh')` |
| `CHI_NHANH` | `MaCN CHAR(4)` | Branch metadata, hours, capacity, manager FK | `GioMoCua < GioDongCua`, `SucChua SMALLINT > 0`, `TrangThai IN ('Đang hoạt động','Tạm ngưng','Đóng cửa')`, nullable `MaNVQuanLy CHAR(7) -> NHAN_VIEN(MaNV)` |
| `NHAN_VIEN` | `MaNV CHAR(7)` | Staff profiles and current branch | `SDT` 10 ASCII digits starting with `0`, `ChucVu IN ('HLV','Lễ tân','Quản lý chi nhánh','Nhân viên bán hàng')`, `LuongCoBan INT > 0`, `TrangThaiLamViec` + `ChiNhanhHienTai CHAR(4)` cross-column CHECK (BR 61) |
| `GOI_DICH_VU` | `MaGoi VARCHAR(10)` | Service package catalog | `ThoiHanThang TINYINT IN (3,6,12)`, `SoBuoi SMALLINT IS NULL OR > 0`, `GiaTien INT > 0`, `TrangThai IN ('Đang bán','Ngừng bán')`, FK `MaDV -> DICH_VU(MaDV)` |
| `CHI_NHANH_DICH_VU` | `(MaCN CHAR(4), MaDV VARCHAR(10))` | Services offered by each branch | FKs to `CHI_NHANH` and `DICH_VU` |
| `CONG_QUET` | `(MaCN CHAR(4), MaThietBi CHAR(6))` | Gate scanner devices mapped to a branch service | Composite FK `(MaCN, MaDV) -> CHI_NHANH_DICH_VU(MaCN, MaDV)`; no `PT` gates |
| `TON_KHO` | `(MaCN CHAR(4), MaSP CHAR(7))` | Retail stock per branch and product | `SoLuongTon >= 0`, FKs to `CHI_NHANH` and `SAN_PHAM` |
| `LICH_SU_CONG_TAC` | `MaDot CHAR(8)` | Staff branch assignment intervals `[TuLuc, DenLuc)` | `DenLuc IS NULL OR DenLuc > TuLuc`, `UQ_LICH_SU_CONG_TAC_NhanVienTuLuc (MaNV, TuLuc)`, filtered unique `UX_LICH_SU_CONG_TAC_DotMo` |

### Transactional & Summary Tables

| Table | Primary Key | Purpose | Key Constraints / Rules |
|---|---|---|---|
| `HOA_DON` | `MaHD CHAR(10)` | Invoices (retail and/or packages, member or walk-in) | `TrangThai IN ('Chờ thanh toán','Đã thanh toán','Đã hủy')`, `HinhThucThanhToan IN ('Tiền mặt','VNPay','Thẻ')`, `NgayThanhToan >= NgayLap`, `NgayHuy >= NgayLap` and `>= NgayThanhToan`, `0 <= GiamGia <= TongTien` (`DECIMAL(12,2)`) |
| `CHI_TIET_HOA_DON` | `(MaHD CHAR(10), MaDong SMALLINT)` | Invoice line items (XOR product vs package) | `LoaiDong = 'SP'` (`MaSP NOT NULL`, `MaGoi NULL`) or `LoaiDong = 'GOI'` (`MaGoi NOT NULL`, `MaSP NULL`, `SoLuong = 1`), `DonGiaChot INT > 0`, `0 <= GiamGiaDong <= SoLuong * DonGiaChot`, `UQ_CHI_TIET_HOA_DON_DongGoi (MaHD, MaDong, MaGoi)` |
| `GOI_DA_MUA` | `MaGoiDaMua CHAR(10)` | Purchased package entitlements (1 per `GOI` invoice line) | `UQ_GOI_DA_MUA_DongNguon (MaHD, MaDong)`, composite FK `(MaHD, MaDong, MaGoi) -> CHI_TIET_HOA_DON(MaHD, MaDong, MaGoi)`, `SoBuoiConLai SMALLINT >= 0`, `NgayHetHan > NgayKichHoat`, `TrangThai IN ('Chưa kích hoạt','Đang hiệu lực','Hết hạn','Đã hủy')` |
| `LICH_SU_DIEM` | `MaGD CHAR(10)` | Signed loyalty point ledger | `Loai IN ('Tích điểm','Dùng điểm','Hoàn do hủy','Trừ do hủy','Điều chỉnh')`, `UQ_LICH_SU_DIEM_MaYeuCau (MaYeuCau)` for idempotency |
| `CHECK_IN` | `MaCheckIn CHAR(10)` (NONCLUSTERED) | Gate check-in / check-out log | Unique clustered index `CX_CHECK_IN_ThoiGianVao (ThoiGianVao, MaCheckIn)` (16B fixed key), `ThoiGianRa IS NULL OR ThoiGianRa >= ThoiGianVao`, composite FK `(MaCN, MaThietBi) -> CONG_QUET(MaCN, MaThietBi)`, filtered unique `UX_CHECK_IN_LuotMo` |
| `LICH_HEN_PT` | `MaLichHen CHAR(10)` | 60-minute top-of-hour 1-on-1 PT appointments | `DATEPART(minute, NgayGioTap) = 0 AND DATEPART(second, NgayGioTap) = 0`, `TrangThai IN ('Đã đặt','Đã hoàn thành','Hủy')`, `DanhGia TINYINT BETWEEN 1 AND 5` only when completed, `ThoiDiemHuy` required iff canceled, filtered uniques `UX_LICH_HEN_PT_CaHLV` & `UX_LICH_HEN_PT_CaHoiVien` |
| `TH_DOANH_THU_NGAY` | `(Ngay DATE, MaCN CHAR(4))` | Daily branch net revenue and invoice count summary | Signed postings (`DECIMAL(12,2)`, `+` on payment date, `-` on cancellation date); negative daily totals allowed |
| `TH_CHI_TIEU_NGAY` | `(MaHV CHAR(10), Ngay DATE)` | Daily member eligible spend summary (by payment date) | `TongChiTieuHopLe DECIMAL(12,2) >= 0`; supports rolling 12-month tier review (KB9) |

## 3. Business-Rule Indexes (Baseline & Tuned)

Created in [db/01_schema.sql](../db/01_schema.sql) to enforce core business rules in every configuration:

| Index | Table | Definition | Rule Enforced |
|---|---|---|---|
| `UX_HOI_VIEN_CCCD` | `HOI_VIEN` | `(CCCD) WHERE CCCD IS NOT NULL` | Unique national ID when provided (BR 72) |
| `UX_LICH_SU_CONG_TAC_DotMo` | `LICH_SU_CONG_TAC` | `(MaNV) WHERE DenLuc IS NULL` | At most one open branch assignment per employee (BR 63) |
| `UX_CHECK_IN_LuotMo` | `CHECK_IN` | `(MaHV) WHERE ThoiGianRa IS NULL ON [PRIMARY]` | At most one open check-in per member chain-wide (BR 48) |
| `UX_LICH_HEN_PT_CaHLV` | `LICH_HEN_PT` | `(MaPT, NgayGioTap) WHERE TrangThai = N'Đã đặt'` | Prevents PT double-booking (BR 54) |
| `UX_LICH_HEN_PT_CaHoiVien` | `LICH_HEN_PT` | `(MaHV, NgayGioTap) WHERE TrangThai = N'Đã đặt'` | Prevents member double-booking (BR 54) |

## 4. Partitioning Strategy (`db/05_partition.sql`)

Only `CHECK_IN` is partitioned, using monthly `RANGE RIGHT` boundaries on `ThoiGianVao`:

- **Partition function:** `pf_CheckIn_Thang (datetime2(0))` with monthly boundaries from `2025-12-01` through `2027-01-01` (15 partitions covering the 12-month historical window `2025-12-12` to `2026-12-11`).
- **Partition scheme:** `ps_CheckIn_Thang` (`ALL TO ([PRIMARY])`).
- **Index alignment:**
  - `CX_CHECK_IN_ThoiGianVao (ThoiGianVao, MaCheckIn)` is rebuilt with `DROP_EXISTING = ON` onto `ps_CheckIn_Thang (ThoiGianVao)`.
  - `PK_CHECK_IN (MaCheckIn)` and `UX_CHECK_IN_LuotMo (MaHV) WHERE ThoiGianRa IS NULL` remain global non-aligned indexes on `[PRIMARY]` to preserve chain-wide uniqueness without adding `ThoiGianVao` to their keys.

## 5. Dependency & Circular FK Handling

All foreign keys form a DAG except the branch-manager cycle:
- `NHAN_VIEN.ChiNhanhHienTai -> CHI_NHANH.MaCN`
- `CHI_NHANH.MaNVQuanLy -> NHAN_VIEN.MaNV` (added via `ALTER TABLE` after `NHAN_VIEN` is created, nullable)

During bulk load, `CHI_NHANH` is inserted first with `MaNVQuanLy = NULL`, followed by `NHAN_VIEN`, and then `CHI_NHANH.MaNVQuanLy` is updated from `CHI_NHANH_QUAN_LY.csv`.
