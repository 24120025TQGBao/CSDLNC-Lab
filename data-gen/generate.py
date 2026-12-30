#!/usr/bin/env python3
"""Generate a reproducible FitLife Hub snapshot in SQL Server bulk-load order."""

import argparse
import calendar
import csv
import json
from collections import defaultdict
from contextlib import ExitStack
from dataclasses import dataclass
from datetime import date, datetime, time, timedelta
from itertools import accumulate
from pathlib import Path
from random import Random


ROOT = Path(__file__).resolve().parent.parent
VOLUME = json.loads((ROOT / "data-gen/volume.json").read_text(encoding="utf-8"))
LITERAL = {}
for line in (ROOT / "db/constants.sql").read_text(encoding="utf-8").splitlines():
    if line.startswith(":setvar "):
        _, key, value = line.split(maxsplit=2)
        LITERAL[key] = value.strip('"')

COLUMNS = {
    "HOI_VIEN": "MaHV HoTen SDT Email CCCD GioiTinh NgaySinh NgayDangKy TrangThai DiemHienCo HangHoiVien ChiTieu12Thang",
    "DICH_VU": "MaDV TenDV",
    "SAN_PHAM": "MaSP TenSP LoaiSP DonViTinh GiaBan TrangThai",
    "CHI_NHANH": "MaCN TenCN DiaChi SDT GioMoCua GioDongCua TrangThai SucChua MaNVQuanLy",
    "NHAN_VIEN": "MaNV HoTen SDT ChucVu LuongCoBan ChiNhanhHienTai TrangThaiLamViec",
    "CHI_NHANH_QUAN_LY": "MaCN MaNVQuanLy",
    "GOI_DICH_VU": "MaGoi MaDV TenGoi ThoiHanThang SoBuoi GiaTien TrangThai",
    "CHI_NHANH_DICH_VU": "MaCN MaDV",
    "TON_KHO": "MaCN MaSP SoLuongTon",
    "TH_DOANH_THU_NGAY": "Ngay MaCN DoanhThuSP DoanhThuGoi SoHoaDon",
    "TH_CHI_TIEU_NGAY": "MaHV Ngay TongChiTieuHopLe",
    "LICH_SU_CONG_TAC": "MaDot MaNV MaCN TuLuc DenLuc",
    "CONG_QUET": "MaCN MaThietBi MaDV",
    "HOA_DON": "MaHD MaCN MaNVLap MaHV NgayLap NgayHuy TrangThai HinhThucThanhToan NgayThanhToan TongTien GiamGia",
    "CHI_TIET_HOA_DON": "MaHD MaDong LoaiDong MaSP MaGoi DonGiaChot SoLuong GiamGiaDong",
    "LICH_SU_DIEM": "MaGD MaHV MaHD Loai SoDiem ThoiDiem MaYeuCau",
    "GOI_DA_MUA": "MaGoiDaMua MaGoi MaHD MaDong MaCNApDung NgayKichHoat NgayHetHan SoBuoiConLai TrangThai",
    "CHECK_IN": "MaCheckIn MaHV MaCN MaGoiDaMua MaThietBi ThoiGianVao ThoiGianRa",
    "LICH_HEN_PT": "MaLichHen MaHV MaPT MaCN MaGoiDaMua NgayGioTap TrangThai DanhGia ThoiDiemHuy",
}

SERVICES = {
    LITERAL["ServiceGym"]: "Gym",
    LITERAL["ServiceYoga"]: "Yoga",
    LITERAL["ServiceGroup"]: "Group X",
    LITERAL["ServicePt"]: "PT 1-1",
    LITERAL["ServiceSpa"]: "Spa / Sauna",
}
PACKAGES = {
    "GYM12": (LITERAL["ServiceGym"], "Gym 12 tháng", 12, None, 6_000_000, LITERAL["OnSale"]),
    "YOGA6": (LITERAL["ServiceYoga"], "Yoga 6 tháng", 6, None, 3_400_000, LITERAL["OnSale"]),
    "GROUPX3": (LITERAL["ServiceGroup"], "Group X 3 tháng", 3, None, 1_600_000, LITERAL["OnSale"]),
    "PT6": (LITERAL["ServicePt"], "PT 6 tháng", 6, 20, 12_500_000, LITERAL["OnSale"]),
    "PT12": (LITERAL["ServicePt"], "PT 12 tháng", 12, 50, 52_000_000, LITERAL["OnSale"]),
    "SPA1": (LITERAL["ServiceSpa"], "Một lượt Spa", 3, 1, 280_000, LITERAL["OnSale"]),
    "SPA3": (LITERAL["ServiceSpa"], "Spa không giới hạn 3 tháng", 3, None, 2_400_000, LITERAL["OnSale"]),
    "GYM6_OLD": (LITERAL["ServiceGym"], "Gym 6 tháng (cũ)", 6, None, 3_200_000, LITERAL["CatalogDiscontinued"]),
}
PRODUCTS = {
    "SP00001": ("Whey protein", "Dinh dưỡng", "Hộp", 1_250_000, LITERAL["OnSale"]),
    "SP00002": ("Bình nước", "Phụ kiện", "Cái", 140_000, LITERAL["OnSale"]),
    "SP00003": ("Thảm yoga", "Dụng cụ", "Cái", 430_000, LITERAL["OnSale"]),
    "SP00004": ("Dây kháng lực", "Dụng cụ", "Bộ", 200_000, LITERAL["OnSale"]),
    "SP00005": ("Găng tay tập gym", "Phụ kiện", "Đôi", 180_000, LITERAL["OnSale"]),
    "SP00006": ("Bình lắc cũ", "Phụ kiện", "Cái", 90_000, LITERAL["ProductDiscontinued"]),
}
REGULAR_PRODUCTS = ("SP00001", "SP00002", "SP00003", "SP00004")
LOW_STOCK_PRODUCT = "SP00005"
GATES = {
    LITERAL["ServiceGym"]: "TB0001",
    LITERAL["ServiceYoga"]: "TB0002",
    LITERAL["ServiceGroup"]: "TB0003",
    LITERAL["ServiceSpa"]: "TB0004",
}
SURNAMES = ("Nguyễn", "Trần", "Lê", "Phạm", "Võ", "Vũ", "Phan", "Đặng", "Bùi", "Huỳnh")
GIVEN_NAMES = ("Minh Anh", "Thảo Vy", "Hoàng Nam", "Hải Đăng", "Gia Hân", "Khánh Linh", "Thanh Tùng", "Quỳnh Chi")
DAY = timedelta(days=1)


def at(day, hour, minute=0):
    return datetime.combine(day, time(hour, minute))


def add_months(value, months):
    year, month = divmod(value.year * 12 + value.month - 1 + months, 12)
    month += 1
    return value.replace(year=year, month=month, day=min(value.day, calendar.monthrange(year, month)[1]))


def tier(spend):
    if spend >= 50_000_000:
        return LITERAL["TierPlatinum"]
    if spend >= 20_000_000:
        return LITERAL["TierGold"]
    return LITERAL["TierSilver"]


@dataclass
class Member:
    code: str
    branch: str
    registered: date
    index: int
    points: int = 0
    spend: int = 0
    gym: "Package | None" = None


@dataclass
class Package:
    code: str
    kind: str
    invoice: str
    line: int
    branch: str | None
    bought: datetime
    remaining: int | None
    activation: datetime | None = None
    expiry: datetime | None = None
    canceled: bool = False

    def activate(self, when):
        if self.activation is None:
            self.activation = when
            if self.expiry is None:
                self.expiry = add_months(when, PACKAGES[self.kind][2])

    def status(self, snapshot):
        if self.canceled:
            return LITERAL["Canceled"]
        if self.expiry and self.expiry <= snapshot:
            return LITERAL["PackageExpired"]
        return LITERAL["PackageActive"] if self.activation else LITERAL["PackageInactive"]


class Dataset:
    def __init__(self, files, random, as_of, scale):
        self.files = files
        self.random = random
        self.as_of = as_of
        self.snapshot = at(as_of, 0)
        self.start = add_months(as_of, -12)
        self.pt_end = as_of + VOLUME["future_pt_days"] * DAY
        self.transfer_day = as_of - 180 * DAY
        self.nov_transfer_day = as_of - 27 * DAY
        self.member_count = scale["members"]
        self.visits_per_day = scale["gym_visits_per_day"]
        self.visit_days = scale.get("visit_days", (as_of - self.start).days)
        benchmark = VOLUME["benchmark"]
        self.peak_share = benchmark["peak_arrival_share"]
        self.visit_minutes = (benchmark["min_visit_minutes"], benchmark["max_visit_minutes"])
        self.minimum_pt_packages = scale.get("minimum_pt_packages", 0)
        self.pt_packages = 0
        self.counts = dict.fromkeys(COLUMNS, 0)
        self.branches = [f"CN{i:02d}" for i in range(1, VOLUME["branches"] + 1)]
        self.cashiers = {}
        self.trainers = {}
        self.trainer_transfers = {}
        self.members = []
        self.packages = []
        self.active_gym_members = []
        self.retail_queue = defaultdict(list)
        self.spend = defaultdict(int)
        self.cancellations = defaultdict(list)
        self.arrivals = {branch: [0] * 1441 for branch in self.branches}
        self.peak_presence = dict.fromkeys(self.branches, 0)
        self.revenue = defaultdict(lambda: [0, 0, 0])
        self.stock = {}
        for branch_idx, branch in enumerate(self.branches):
            for product, values in PRODUCTS.items():
                if product == LOW_STOCK_PRODUCT:
                    self.stock[branch, product] = 1 + branch_idx % 3
                elif values[4] != LITERAL["OnSale"]:
                    self.stock[branch, product] = 0
                else:
                    self.stock[branch, product] = self.member_count // len(self.branches) + 100
        self.reserved = set()
        self.last_visit_day = {}

    def write(self, table, *row):
        self.files[table].writerow(row)
        self.counts[table] += 1

    def code(self, table, prefix, digits=8):
        return f"{prefix}{self.counts[table] + 1:0{digits}d}"

    def name(self):
        return f"{self.random.choice(SURNAMES)} {self.random.choice(GIVEN_NAMES)}"

    def master_data(self):
        for service, name in SERVICES.items():
            self.write("DICH_VU", service, name)
        for package, values in PACKAGES.items():
            self.write("GOI_DICH_VU", package, *values)
        for product, values in PRODUCTS.items():
            self.write("SAN_PHAM", product, *values)

        for index, branch in enumerate(self.branches):
            for service in SERVICES:
                self.write("CHI_NHANH_DICH_VU", branch, service)
            for service, gate in GATES.items():
                self.write("CONG_QUET", branch, gate, service)

            roles = [LITERAL["RoleManager"], LITERAL["RoleReception"], LITERAL["RoleSales"]] + [LITERAL["RoleTrainer"]] * 8
            trainers = []
            for position, role in enumerate(roles):
                employee = self.code("NHAN_VIEN", "NV", 5)
                transfer_day = (self.transfer_day if position == 3
                                else self.nov_transfer_day if index == 0 and position == 4 else None)
                current = self.branches[(index + 1) % len(self.branches)] if transfer_day else branch
                self.write("NHAN_VIEN", employee, self.name(), f"090{index:02d}{position:05d}", role,
                           12_000_000 if role == LITERAL["RoleTrainer"] else 10_000_000, current, LITERAL["EmployeeWorking"])
                effective = at(transfer_day, 0) if transfer_day else None
                self.write("LICH_SU_CONG_TAC", self.code("LICH_SU_CONG_TAC", "CT", 6), employee,
                           branch, at(self.start, 0), effective)
                if transfer_day:
                    self.write("LICH_SU_CONG_TAC", self.code("LICH_SU_CONG_TAC", "CT", 6), employee,
                               current, effective, None)
                    self.trainer_transfers[employee] = (branch, current, transfer_day)
                if role == LITERAL["RoleManager"]:
                    self.write("CHI_NHANH_QUAN_LY", branch, employee)
                elif role == LITERAL["RoleSales"]:
                    self.cashiers[branch] = employee
                elif role == LITERAL["RoleTrainer"]:
                    trainers.append(employee)
            self.trainers[branch] = trainers

        # Resigned employees (BR 61) and an active zero-session trainer (KB4.1 LEFT JOIN).
        resigned_at = at(self.as_of - 30 * DAY, 0)
        for idx, (branch, role) in enumerate(((self.branches[0], LITERAL["RoleTrainer"]),
                                              (self.branches[1], LITERAL["RoleReception"]))):
            employee = self.code("NHAN_VIEN", "NV", 5)
            self.write("NHAN_VIEN", employee, self.name(), f"09099{idx:05d}", role,
                       11_000_000, None, LITERAL["EmployeeLeft"])
            self.write("LICH_SU_CONG_TAC", self.code("LICH_SU_CONG_TAC", "CT", 6), employee,
                       branch, at(self.start, 0), resigned_at)
        idle_pt = self.code("NHAN_VIEN", "NV", 5)
        self.write("NHAN_VIEN", idle_pt, self.name(), "0909900099", LITERAL["RoleTrainer"],
                   12_000_000, self.branches[0], LITERAL["EmployeeWorking"])
        self.write("LICH_SU_CONG_TAC", self.code("LICH_SU_CONG_TAC", "CT", 6), idle_pt,
                   self.branches[0], at(self.start, 0), None)

    def trainers_at(self, branch, day):
        result = []
        for employee in self.trainers[branch]:
            transfer = self.trainer_transfers.get(employee)
            if transfer is None or day < transfer[2]:
                result.append(employee)
        for employee, (_, target, transfer_day) in self.trainer_transfers.items():
            if target == branch and day >= transfer_day:
                result.insert(0, employee)
        return result

    def point_event(self, member, invoice, kind, delta, when):
        if delta:
            code = self.code("LICH_SU_DIEM", "GD", 8)
            self.write("LICH_SU_DIEM", code, member.code, invoice, kind, delta, when, f"SEED-{code}")
            member.points += delta

    def sale(self, day, branch, member, items, mode="paid"):
        invoice = self.code("HOA_DON", "HD")
        when = at(day, 9, 5)
        paid = mode in {"paid", "reverse"}
        canceled = mode in {"void", "reverse"}
        spent_before = member.spend if member else 0
        rate = {LITERAL["TierSilver"]: 0, LITERAL["TierGold"]: 5, LITERAL["TierPlatinum"]: 10}[tier(spent_before)]
        gross = discount = product_net = package_net = used_points = 0
        purchased = []
        for line, (kind, item, quantity) in enumerate(items, 1):
            is_product = kind == LITERAL["LineProduct"]
            price = PRODUCTS[item][3] if is_product else PACKAGES[item][4]
            amount = price * quantity
            reduction = amount * rate // 100 if paid and is_product else 0
            # The one-line retail invoices can exercise point redemption without allocation across lines.
            if paid and is_product and member and member.index % 7 == 0:
                used_points = min(member.points, amount // 2_000, (amount - reduction) // 1_000, 10)
                reduction += used_points * 1_000

            self.write("CHI_TIET_HOA_DON", invoice, line, kind, item if is_product else None,
                       None if is_product else item, price, quantity, reduction)
            gross += amount
            discount += reduction
            if paid and is_product:
                product_net += amount - reduction
                self.stock[branch, item] -= quantity
            elif paid:
                package_net += amount - reduction
                service, _, duration, sessions, _, _ = PACKAGES[item]
                package = Package(f"GM{len(self.packages) + 1:08d}", item, invoice, line,
                                  branch if service in {LITERAL["ServicePt"], LITERAL["ServiceSpa"]} else None, when, sessions)
                if service == LITERAL["ServiceSpa"] and sessions is not None:
                    package.expiry = add_months(when, duration)
                self.packages.append(package)
                purchased.append(package)

        status = LITERAL["Canceled"] if canceled else LITERAL["InvoicePaid"] if paid else LITERAL["InvoicePending"]
        canceled_at = at(day + int(paid) * DAY, 8 if paid else 11) if canceled else None
        self.write("HOA_DON", invoice, branch, self.cashiers[branch], member.code if member else None,
                   at(day, 9), canceled_at, status,
                   self.random.choice(("Tiền mặt", "VNPay", "Thẻ")) if paid else None,
                   when if paid else None, gross, discount)
        if paid:
            daily = self.revenue[day, branch]
            daily[0] += product_net
            daily[1] += package_net
            daily[2] += 1
            if member:
                earned = (gross - discount) // 100_000
                self.point_event(member, invoice, LITERAL["PointUse"], -used_points, when)
                self.point_event(member, invoice, LITERAL["PointEarn"], earned, when)
                self.spend[member.code, day] += gross - discount
                member.spend += gross - discount
            if canceled:
                self.cancellations[canceled_at.date()].append(
                    (canceled_at, invoice, day, branch, member, items, purchased,
                     product_net, package_net, used_points, (gross - discount) // 100_000)
                )
        return purchased

    def cancel_sales(self, day):
        for when, invoice, paid_on, branch, member, items, purchased, product_net, package_net, used, earned in self.cancellations.pop(day, []):
            daily = self.revenue[day, branch]
            daily[0] -= product_net
            daily[1] -= package_net
            daily[2] -= 1
            for kind, item, quantity in items:
                if kind == LITERAL["LineProduct"]:
                    self.stock[branch, item] += quantity
            for package in purchased:
                package.canceled = True
            if member:
                self.point_event(member, invoice, LITERAL["PointRefund"], used, when)
                self.point_event(member, invoice, LITERAL["PointRevoke"], -min(earned, member.points), when)
                self.spend[member.code, paid_on] -= product_net + package_net
                member.spend -= product_net + package_net

    def book_pt_slot(self, member, package, preferred_day, allow_cancel=False, force_cancel_at=None):
        branch = package.branch
        available = None
        for delay in range(min(5, (self.pt_end - preferred_day).days)):
            day = preferred_day + delay * DAY
            trainers = self.trainers_at(branch, day)
            # Prefer evening hours and one popular trainer, then look at other available slots.
            peak_hour = self.random.choice((17, 18, 19))
            hours = [peak_hour, *self.random.sample([h for h in range(7, 21) if h != peak_hour], 13)]
            order = [trainers[0], *self.random.sample(trainers[1:], len(trainers) - 1)]
            available = next(((trainer, at(day, hour)) for hour in hours for trainer in order
                              if (trainer, at(day, hour)) not in self.reserved), None)
            if available:
                break
        if available is None:
            raise RuntimeError(f"No PT slot for {member.code} near {preferred_day}")
        trainer, slot = available
        self.reserved.add((trainer, slot))
        booked_at = package.bought + timedelta(minutes=10)
        package.activate(booked_at)
        package.remaining -= 1
        status = LITERAL["PtBooked"] if slot >= self.snapshot else LITERAL["PtCompleted"]
        canceled_at = rating = None
        if force_cancel_at is not None:
            canceled_at = force_cancel_at
            status = LITERAL["PtCanceled"]
            if canceled_at <= slot - timedelta(hours=2):
                package.remaining += 1
        elif allow_cancel and member.index % 11 < 2 and slot - timedelta(hours=3) < self.snapshot:
            timely = member.index % 11 == 0
            canceled_at = slot - timedelta(hours=2) + timedelta(seconds=int(not timely))
            if canceled_at < self.snapshot:
                package.remaining += int(timely)
                status = LITERAL["PtCanceled"]
            else:
                canceled_at = None
        if status == LITERAL["PtCompleted"] and member.index % 4:
            rating = self.random.randint(1, 5)
        self.write("LICH_HEN_PT", self.code("LICH_HEN_PT", "LH"), member.code, trainer,
                   branch, package.code, slot, status, rating, canceled_at)

    def pt_bookings(self, member, package, requested_days):
        for booking, preferred_day in enumerate(requested_days):
            self.book_pt_slot(member, package, preferred_day, allow_cancel=(booking == 1))

    def register(self, day, index):
        # Pair consecutive odd/even indices per branch to avoid parity lock with index % 2 / % 5 / % 10.
        branch = self.branches[((index - 1) // 2) % len(self.branches)]
        member = Member(f"HV{index:08d}", branch, day, index)
        self.members.append(member)
        items = [(LITERAL["LinePackage"], "GYM12", 1)]
        requested_days = [day + offset * DAY for offset in (2, 7, 14, 28)
                          if day + offset * DAY < self.pt_end] if index % 2 == 0 else []
        if requested_days:
            items.append((LITERAL["LinePackage"], "PT12" if index % 14 == 0 else "PT6", 1))
        if index % 23 == 0:
            items.append((LITERAL["LinePackage"], "SPA1", 1))
        if index % 46 == 0 or index == 23:
            items.append((LITERAL["LinePackage"], "SPA3", 1))
        if index % 5 == 0:
            items.append((LITERAL["LinePackage"], "YOGA6" if index % 10 == 0 else "GROUPX3", 1))
        purchased = self.sale(day, branch, member, items)
        member.gym = purchased[0]
        if index % 50 not in (1, 3):
            self.active_gym_members.append(member)
        if index % 160 == 1:
            self.point_event(member, None, LITERAL["PointAdjust"], 5_000, at(day, 9, 10))
        for package in purchased[1:]:
            service = PACKAGES[package.kind][0]
            if service == LITERAL["ServicePt"]:
                self.pt_packages += 1
                self.pt_bookings(member, package, requested_days)
            elif package.kind == "SPA1" and (index % 46 == 0 or index == 23):
                continue  # Keep SPA1 unused alongside SPA3 for BR 85 priority tests.
            else:
                gate_branch = package.branch or member.branch
                when = at(day, 10 if service == LITERAL["ServiceSpa"] else 11)
                package.activate(when)
                if service == LITERAL["ServiceSpa"] and package.remaining is not None:
                    package.remaining -= 1
                self.check_in(member, gate_branch, package, service, when, when + timedelta(minutes=40))
        self.retail_queue[day + (7 + index % 16) * DAY].append(member)

    def check_in(self, member, branch, package, service, arrival, departure):
        self.write("CHECK_IN", self.code("CHECK_IN", "CI"), member.code, branch, package.code,
                   GATES[service], arrival, departure)
        self.last_visit_day[member.code] = arrival.date()
        deltas = self.arrivals[branch]
        deltas[arrival.hour * 60 + arrival.minute] += 1
        if departure is not None:
            deltas[departure.hour * 60 + departure.minute] -= 1

    def recent_fixtures(self, day):
        active = self.active_gym_members
        if not active:
            return
        if day == self.as_of - 4 * DAY:
            # Paid PT package invoice canceled the next day (BR 23 / GOI_DA_MUA = Đã hủy).
            member = active[0]
            purchased = self.sale(day, member.branch, member, [(LITERAL["LinePackage"], "PT6", 1)], mode="reverse")
            self.pt_packages += 1
            self.book_pt_slot(member, purchased[0], self.as_of + 3 * DAY, force_cancel_at=at(day + DAY, 8))
        elif day == self.as_of - 3 * DAY:
            # D6: Paid invoices within the 7-day KB8 cancellation window.
            d6_count = 18 if self.member_count < 1000 else 180
            for i in range(min(d6_count, len(active) - 1)):
                member = active[1 + i]
                case = i % 6
                if case == 0:
                    self.sale(day, member.branch, member, [(LITERAL["LinePackage"], "GYM12", 1)])
                elif case == 1:
                    purchased = self.sale(day, member.branch, member, [(LITERAL["LinePackage"], "GYM12", 1)])
                    if self.last_visit_day.get(member.code) != day:
                        when = at(day, 10)
                        purchased[0].activate(when)
                        self.check_in(member, member.branch, purchased[0], LITERAL["ServiceGym"], when, when + timedelta(minutes=40))
                elif case == 2:
                    purchased = self.sale(day, member.branch, member, [(LITERAL["LinePackage"], "PT6", 1)])
                    self.pt_packages += 1
                    self.book_pt_slot(member, purchased[0], self.as_of - 2 * DAY)
                elif case == 3:
                    purchased = self.sale(day, member.branch, member, [(LITERAL["LinePackage"], "PT6", 1)])
                    self.pt_packages += 1
                    self.book_pt_slot(member, purchased[0], self.as_of + 2 * DAY)
                elif case == 4:
                    self.sale(day, member.branch, member, [(LITERAL["LinePackage"], "SPA1", 1)])
                else:
                    self.sale(day, member.branch, member, [(LITERAL["LineProduct"], "SP00001", 1)])
        if day in (self.as_of - 2 * DAY, self.as_of - 1 * DAY):
            # D1 / D2: Multi-line pending invoices (duplicate MaSP, mixed SP+GOI, walk-in, low-stock SP00005).
            half = 12 if self.member_count < 1000 else 1000
            for i in range(half):
                branch = self.branches[i % len(self.branches)]
                member = active[(i * 7) % len(active)]
                pattern = i % 5
                if pattern == 0:
                    items = [(LITERAL["LineProduct"], "SP00001", 1), (LITERAL["LineProduct"], "SP00001", 2)]
                    self.sale(day, branch, member, items, mode="pending")
                elif pattern == 1:
                    items = [(LITERAL["LineProduct"], "SP00002", 1), (LITERAL["LineProduct"], "SP00002", 1),
                             (LITERAL["LinePackage"], "GYM12", 1)]
                    self.sale(day, branch, member, items, mode="pending")
                elif pattern == 2:
                    items = [(LITERAL["LineProduct"], "SP00003", 1), (LITERAL["LinePackage"], "SPA1", 1)]
                    self.sale(day, branch, member, items, mode="pending")
                elif pattern == 3:
                    items = [(LITERAL["LineProduct"], "SP00004", 2)]
                    self.sale(day, branch, None, items, mode="pending")
                else:
                    items = [(LITERAL["LineProduct"], LOW_STOCK_PRODUCT, 2)]
                    self.sale(day, branch, member, items, mode="pending")
        if day == self.as_of - 1 * DAY:
            # Open check-ins (ThoiGianRa IS NULL) for KB2 / HV-TVP6.
            opened = set()
            arrival = at(day, 21)
            for member in active:
                if member.branch in opened or self.last_visit_day.get(member.code) == day:
                    continue
                package = member.gym
                if package.expiry and package.expiry <= arrival:
                    continue
                if package.activation is None:
                    package.activate(arrival)
                self.check_in(member, member.branch, package, LITERAL["ServiceGym"], arrival, None)
                opened.add(member.branch)
                if len(opened) == len(self.branches):
                    break

    def visits(self, day):
        if day < self.as_of - self.visit_days * DAY:
            return
        eligible = self.active_gym_members
        for member in self.random.sample(eligible, min(self.visits_per_day, len(eligible))):
            package = member.gym
            earliest = 12 if day == package.bought.date() else 6
            hour = (self.random.choice((17, 18, 19)) if self.random.random() < self.peak_share
                    else self.random.randrange(earliest, 17))
            arrival = at(day, hour, self.random.randrange(60))
            if package.expiry and package.expiry <= arrival:
                continue
            if package.activation is None:
                package.activate(arrival)
            departure = arrival + timedelta(minutes=self.random.randint(*self.visit_minutes))
            branch = member.branch if self.random.random() < 0.88 else self.random.choice(self.branches)
            self.check_in(member, branch, package, LITERAL["ServiceGym"], arrival, departure)

    def run(self):
        self.master_data()
        last_signup = self.as_of - 18 * DAY
        signup_days = (last_signup - self.start).days + 1
        for offset in range((self.as_of - self.start).days):
            day = self.start + offset * DAY
            self.cancel_sales(day)
            if day <= last_signup:
                first = offset * self.member_count // signup_days + 1
                last = (offset + 1) * self.member_count // signup_days
                for index in range(first, last + 1):
                    self.register(day, index)
            for member in self.retail_queue.pop(day, []):
                product = self.random.choice(REGULAR_PRODUCTS)
                mode = "reverse" if member.index % 41 == 0 and day + DAY < self.as_of else "paid"
                self.sale(day, member.branch, member, [(LITERAL["LineProduct"], product, 1)], mode)
            if offset % 7 == 0 or day + DAY == self.as_of:
                for branch in self.branches:
                    for mode in ("paid", "pending", "void"):
                        self.sale(day, branch, None, [(LITERAL["LineProduct"], "SP00002", 1)], mode)
            self.visits(day)
            self.recent_fixtures(day)

            for branch, deltas in self.arrivals.items():
                self.peak_presence[branch] = max(self.peak_presence[branch], max(accumulate(deltas)))
                self.arrivals[branch] = [0] * len(deltas)

        if self.pt_packages < self.minimum_pt_packages:
            raise RuntimeError(f"Expected at least {self.minimum_pt_packages:,} PT packages")
        self.capacity = {branch: max(10, (peak + 14) // 10 * 10)
                         for branch, peak in self.peak_presence.items()}
        for index, branch in enumerate(self.branches):
            self.write("CHI_NHANH", branch, f"FitLife Hub {branch}", f"{10 + index} Đường Mô Phỏng, TP.HCM",
                       f"0285555{index:04d}", "06:00:00", "22:00:00", LITERAL["Active"], self.capacity[branch], None)
        for member in self.members:
            index = member.index
            spend = member.spend
            birth = add_months(member.registered, -12 * (19 + index % 44)) - (index % 337) * DAY
            phone = f"098{3:07d}" if index == 4 else f"098{index:07d}"
            email = ("member4@fitlife.example" if index == 6
                     else f"member{index}@fitlife.example" if index % 5 else None)
            status = (LITERAL["MemberLocked"] if index % 50 == 1
                      else LITERAL["MemberDisabled"] if index % 50 == 3 else LITERAL["Active"])
            self.write("HOI_VIEN", member.code, self.name(), phone, email,
                       f"999{index:09d}" if index % 4 else None,
                       ("Nam", "Nữ", "Khác", None)[index % 4], birth, member.registered,
                       status, member.points, tier(spend), spend)
        for package in self.packages:
            self.write("GOI_DA_MUA", package.code, package.kind, package.invoice, package.line, package.branch,
                       package.activation, package.expiry, package.remaining, package.status(self.snapshot))
        for (branch, product), quantity in sorted(self.stock.items()):
            self.write("TON_KHO", branch, product, quantity)
        for (day, branch), totals in sorted(self.revenue.items()):
            self.write("TH_DOANH_THU_NGAY", day, branch, *totals)
        for (member, day), spend in sorted(self.spend.items()):
            self.write("TH_CHI_TIEU_NGAY", member, day, spend)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True, help="New or empty directory for generated CSVs")
    parser.add_argument("--profile", choices=("smoke", "benchmark"), default="smoke")
    parser.add_argument("--seed", type=int, default=262701)
    parser.add_argument("--as-of", type=date.fromisoformat, default=date.fromisoformat(VOLUME["as_of"]),
                        help="Snapshot date in Vietnam local time (YYYY-MM-DD)")
    options = parser.parse_args()
    if not 1902 <= options.as_of.year <= 9998:
        parser.error("--as-of must be between 1902 and 9998")
    options.output.mkdir(parents=True, exist_ok=True)
    if any(options.output.iterdir()):
        parser.error("--output must be empty to avoid overwriting data")

    scale = VOLUME[options.profile]
    with ExitStack() as stack:
        writers = {}
        for table, columns in COLUMNS.items():
            output = stack.enter_context((options.output / f"{table}.csv").open("w", encoding="utf-16", newline=""))
            writers[table] = csv.writer(output, lineterminator="\n")
            writers[table].writerow(columns.split())
        dataset = Dataset(writers, Random(options.seed), options.as_of, scale)
        dataset.run()

    manifest = {
        "profile": options.profile,
        "seed": options.seed,
        "snapshot": dataset.snapshot.isoformat(),
        "history_start": dataset.start.isoformat(),
        "pt_end_exclusive": dataset.pt_end.isoformat(),
        "pt_packages": dataset.pt_packages,
        "branch_capacity": dataset.capacity,
        "rows": dataset.counts,
    }
    (options.output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"Generated {sum(dataset.counts.values()):,} rows in {options.output}")


if __name__ == "__main__":
    main()
