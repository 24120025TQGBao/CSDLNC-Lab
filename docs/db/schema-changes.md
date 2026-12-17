# Physical Schema Optimization Log (`schema` branch)

This document records the physical data-type and key optimizations applied to [db/01_schema.sql](../../db/01_schema.sql), [db/05_partition.sql](../../db/05_partition.sql), and [data-gen/](../../data-gen/) (approved by the instructor for Phase 2 physical design) to shrink clustered index keys, eliminate variable-length key overhead, and reduce table row widths while keeping human-readable fixed-format business codes (`HV`, `CN`, `HD`, `CI`, `GM`, `LH`, `GD`, `CT`, `NV`, `SP`, `TB`).

## 1. Motivation

In Microsoft SQL Server, every nonclustered index stores the **clustered index key** as the row locator in every leaf (and intermediate) entry. Previously, high-volume tables used wide `VARCHAR(20)` keys and `DECIMAL(19, 2)` for whole-VND monetary columns:

- Variable-length keys (`VARCHAR(20)`) add 2 bytes of variable-length offset overhead per column plus a 2-byte variable-column count header per row, bloating clustered and secondary B-trees.
- Replacing `VARCHAR(20)` keys with tight fixed-width `CHAR(n)` eliminates the entire variable-length block on `CHECK_IN` (all 7 columns are now fixed-width!) and shrinks clustered keys across `HOA_DON`, `GOI_DA_MUA`, `LICH_HEN_PT`, `LICH_SU_CONG_TAC`, and `CHI_NHANH`.
- `DECIMAL(19, 2)` takes **9 bytes** per column; unit prices/salaries fit in `INT` (4 bytes, up to 2.14B VND), while cumulative totals are tightened from `DECIMAL(19, 2)` to `DECIMAL(12, 2)` (up to ~10B VND per invoice/member/branch-day).

## 2. Primary & Foreign Key Changes

| Key Column | Before | After | Format & Capacity | Savings per Occurrence |
|---|---|---|---|---|
| `CHECK_IN.MaCheckIn` | `VARCHAR(20)` (~14B) | `CHAR(10)` (**10B** fixed) | `CI00000001`..`CI99999999` (~100M visits) | ~4B/row + removes var-len overhead; clustered key `(ThoiGianVao, MaCheckIn)` = **16B fixed** |
| `HOA_DON.MaHD` | `VARCHAR(20)` (~14B) | `CHAR(10)` (**10B** fixed) | `HD00000001`..`HD99999999` (~100M invoices) | ~4B/row across `HOA_DON`, `CHI_TIET_HOA_DON`, `GOI_DA_MUA`, `LICH_SU_DIEM` |
| `GOI_DA_MUA.MaGoiDaMua` | `VARCHAR(20)` (~14B) | `CHAR(10)` (**10B** fixed) | `GM00000001`..`GM99999999` | ~4B/row across `GOI_DA_MUA`, `CHECK_IN` (6.42M rows), `LICH_HEN_PT` |
| `LICH_HEN_PT.MaLichHen` | `VARCHAR(20)` (~14B) | `CHAR(10)` (**10B** fixed) | `LH00000001`..`LH99999999` | ~4B/row; shrinks both filtered unique indexes on `LICH_HEN_PT` |
| `LICH_SU_CONG_TAC.MaDot` | `VARCHAR(20)` (~14B) | `CHAR(8)` (**8B** fixed) | `CT000001`..`CT999999` | ~6B/row fixed |
| `CHI_NHANH.MaCN` | `VARCHAR(20)` (~6B) | `CHAR(4)` (**4B** fixed) | `CN01`..`CN99` | ~2B/row + removes var-len overhead across 9 tables (including 6.42M `CHECK_IN` rows) |
| `GOI_DICH_VU.MaGoi` | `VARCHAR(20)` | `VARCHAR(10)` | `GYM12`, `PT12`, `SPA3`, `GYM6_OLD` | Halved max width |
| `DICH_VU.MaDV` | `VARCHAR(20)` | `VARCHAR(10)` | `GYM`, `YOGA`, `GROUPX`, `PT`, `SPA` | Halved max width |
| `HOI_VIEN.MaHV` | `CHAR(10)` | `CHAR(10)` | `HV00000001`..`HV99999999` | Already tight fixed-width |
| `LICH_SU_DIEM.MaGD` | `CHAR(10)` | `CHAR(10)` | `GD00000001`..`GD99999999` | Already tight fixed-width |
| `NHAN_VIEN.MaNV`, `SAN_PHAM.MaSP` | `CHAR(7)` | `CHAR(7)` | `NV00001`, `SP00001` | Already tight fixed-width |
| `CONG_QUET.MaThietBi` | `CHAR(6)` | `CHAR(6)` | `TB0001`..`TB9999` | Already tight fixed-width |

## 3. Non-Key Column Changes

### Monetary Columns (Whole VND — No Fractional Cents)
- **Unit prices, line discounts, base salary (`INT`, 4B instead of `DECIMAL(19,2)`, 9B — saves 5B/column):**
  - `SAN_PHAM.GiaBan`, `GOI_DICH_VU.GiaTien`, `CHI_TIET_HOA_DON.DonGiaChot`, `CHI_TIET_HOA_DON.GiamGiaDong`, `NHAN_VIEN.LuongCoBan`
  - `CK_CHI_TIET_HOA_DON_GiamGiaDong` uses `CAST(SoLuong AS BIGINT) * DonGiaChot` to prevent intermediate `INT` overflow.
- **Cumulative totals & summaries (`DECIMAL(12, 2)`, tightened from `DECIMAL(19, 2)`):**
  - `HOA_DON.TongTien`, `HOA_DON.GiamGia`, `HOI_VIEN.ChiTieu12Thang`, `TH_CHI_TIEU_NGAY.TongChiTieuHopLe`, `TH_DOANH_THU_NGAY.DoanhThuSP`, `TH_DOANH_THU_NGAY.DoanhThuGoi`

### Bounded Integer Columns
- `GOI_DICH_VU.ThoiHanThang`: `INT` (4B) -> `TINYINT` (1B, domain `IN (3, 6, 12)`)
- `LICH_HEN_PT.DanhGia`: `INT` (4B) -> `TINYINT` (1B, domain `BETWEEN 1 AND 5`)
- `GOI_DICH_VU.SoBuoi`, `GOI_DA_MUA.SoBuoiConLai`, `CHI_TIET_HOA_DON.MaDong`, `CHI_TIET_HOA_DON.SoLuong`, `CHI_NHANH.SucChua`: `INT` (4B) -> `SMALLINT` (2B)

### String Width Tightening
- `HOI_VIEN.HangHoiVien`: `VARCHAR(10)` -> `VARCHAR(8)` (`Platinum` = 8 chars)
- Status & role columns (`CHI_NHANH.TrangThai`, `NHAN_VIEN.ChucVu`, `NHAN_VIEN.TrangThaiLamViec`, `SAN_PHAM.TrangThai`, `HOA_DON.TrangThai`, `HOA_DON.HinhThucThanhToan`, `GOI_DA_MUA.TrangThai`, `LICH_HEN_PT.TrangThai`): `NVARCHAR(30)` -> `NVARCHAR(20)` (longest literal is 18 chars: `Nhân viên bán hàng`)
- Descriptive catalog fields: `SAN_PHAM.TenSP` (`200 -> 100`), `SAN_PHAM.LoaiSP` (`100 -> 50`), `SAN_PHAM.DonViTinh` (`30 -> 20`), `CHI_NHANH.TenCN` (`150 -> 100`), `CHI_NHANH.DiaChi` (`300 -> 200`)

## 4. Constraint & DDL Hardening

1. **Added `CK_NHAN_VIEN_ChiNhanhHienTai` in [db/01_schema.sql](../../db/01_schema.sql):**
   ```sql
   CONSTRAINT CK_NHAN_VIEN_ChiNhanhHienTai CHECK (
       (TrangThaiLamViec = N'$(EmployeeWorking)' AND ChiNhanhHienTai IS NOT NULL)
       OR (TrangThaiLamViec = N'$(EmployeeLeft)' AND ChiNhanhHienTai IS NULL)
   )
   ```
   Enforces BR 61 directly in DDL.
2. **Added all 7 filtered-index `SET` options to [db/05_partition.sql](../../db/05_partition.sql):**
   Prevents SQL Server error 1934 when rebuilding `CX_CHECK_IN_ThoiGianVao` with `DROP_EXISTING = ON` on a table that has filtered index `UX_CHECK_IN_LuotMo`.

## 5. Estimated Storage Impact on `CHECK_IN` (6.42M Rows)

| Metric | Before | After | Reduction |
|---|---:|---:|---:|
| Data payload per row | ~62 B (+ 8 B var-len overhead = ~70 B) | **52 B fixed** (0 var-len cols) | **~26% smaller** |
| Clustered key `(ThoiGianVao, MaCheckIn)` | ~20 B (variable) | **16 B fixed** | **~20% smaller** |
| Estimated rows per 8 KB page | ~105 rows/page | ~138 rows/page | **~1.31x denser** |
| Estimated clustered table size (6.42M rows) | ~490 MB | ~372 MB | **~118 MB saved** |

## 6. Corresponding Updates in `data-gen/`

- [data-gen/generate.py](../../data-gen/generate.py): Updated code widths (`digits=8` for `HD`, `GM`, `CI`, `LH`, `GD`, `HV` -> `CHAR(10)`; `digits=6` for `CT` -> `CHAR(8)`; `CN01`..`CN12` -> `CHAR(4)`).
- [data-gen/load.sql](../../data-gen/load.sql): Updated `#CHI_NHANH_QUAN_LY` to `(MaCN char(4), MaNVQuanLy char(7))`.
- [data-gen/verify.sql](../../data-gen/verify.sql): Added `CAST(SoLuong AS bigint)` in revenue/invoice total sums to prevent `INT` overflow.
- **Verified end-to-end on SQL Server 2022:** `01_schema.sql` -> `05_partition.sql` -> `load.sql` (`smoke`) -> `verify.sql` -> `Seed verification passed`.
