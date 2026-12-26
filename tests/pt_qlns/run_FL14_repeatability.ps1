param(
    [string]$Server = ".",
    [string]$Database = "FitLifeHub",
    [string]$Username = "",
    [string]$Password = "",
    [switch]$CleanupAfter
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Get-SqlCmdBaseArgs {
    $argsList = @("-S", $Server, "-C", "-b", "-I", "-f", "65001", "-d", $Database)
    if ($Username) {
        $argsList += @("-U", $Username, "-P", $Password)
    } else {
        $argsList += @("-E")
    }
    return $argsList
}

function Assert-KB41ProcedureOutputs {
    # Gọi trực tiếp dbo.usp_PT_TinhHoaHongThang qua sqlcmd (tương thích cả Windows PowerShell 5.1 lẫn PowerShell 7/pwsh)
    # Tầng 1 trả về 6 cột (MaPT|HoTen|MaCN|TenCN|SoBuoiCN|HoaHongCN)
    # Tầng 2 trả về 9 cột (MaNV|HoTen|ChucVu|TrangThaiLamViec|ChiNhanhHienTai|LuongCoBan|TongBuoiThang|TongHoaHong|TongThuNhapThang)
    $queryArgs = (Get-SqlCmdBaseArgs) + @(
        "-s", "|", "-W", "-h", "-1",
        "-Q", "SET NOCOUNT ON; EXEC dbo.usp_PT_TinhHoaHongThang @Nam = 2026, @Thang = 11;"
    )
    $rawLines = & sqlcmd @queryArgs 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Gọi dbo.usp_PT_TinhHoaHongThang thất bại (exit code $LASTEXITCODE): $($rawLines -join "`n")"
    }

    $inv = [System.Globalization.CultureInfo]::InvariantCulture
    $t1Rows = @()
    $t2Rows = @()

    foreach ($line in $rawLines) {
        $s = [string]$line
        if ([string]::IsNullOrWhiteSpace($s)) { continue }
        $cols = $s.Split('|') | ForEach-Object { $_.Trim() }
        if ($cols.Count -eq 6) {
            $t1Rows += [PSCustomObject]@{
                MaPT      = $cols[0]
                MaCN      = $cols[2]
                SoBuoiCN  = [int]$cols[4]
                HoaHongCN = [decimal]::Parse($cols[5], $inv)
            }
        } elseif ($cols.Count -eq 9) {
            $t2Rows += [PSCustomObject]@{
                MaNV             = $cols[0]
                LuongCoBan       = [int]$cols[5]
                TongBuoiThang    = [int]$cols[6]
                TongHoaHong      = [decimal]::Parse($cols[7], $inv)
                TongThuNhapThang = [decimal]::Parse($cols[8], $inv)
            }
        }
    }

    $failures = New-Object System.Collections.Generic.List[string]

    # Assert Tầng 1: NV89001 tách đúng CN91 (1 buổi, 300k) và CN92 (1 buổi, 300k); NV89005@CN91 (1 buổi, 300k); NV89004 không có dòng
    $t1Checks = @(
        @{ MaPT = "NV89001"; MaCN = "CN91"; SoBuoi = 1; HoaHong = 300000.00 },
        @{ MaPT = "NV89001"; MaCN = "CN92"; SoBuoi = 1; HoaHong = 300000.00 },
        @{ MaPT = "NV89005"; MaCN = "CN91"; SoBuoi = 1; HoaHong = 300000.00 }
    )
    foreach ($c in $t1Checks) {
        $rows = @($t1Rows | Where-Object { $_.MaPT -eq $c.MaPT -and $_.MaCN -eq $c.MaCN })
        if ($rows.Count -ne 1) {
            $failures.Add("KB4.1 Tầng 1 thiếu/trùng dòng ($($c.MaPT), $($c.MaCN)): count=$($rows.Count)")
        } else {
            $r = $rows[0]
            if ($r.SoBuoiCN -ne $c.SoBuoi -or $r.HoaHongCN -ne [decimal]$c.HoaHong) {
                $failures.Add("KB4.1 Tầng 1 sai ($($c.MaPT), $($c.MaCN)): SoBuoiCN=$($r.SoBuoiCN), HoaHongCN=$($r.HoaHongCN)")
            }
        }
    }
    $nv4T1 = @($t1Rows | Where-Object { $_.MaPT -eq "NV89004" })
    if ($nv4T1.Count -ne 0) {
        $failures.Add("KB4.1 Tầng 1 không kỳ vọng dòng cho NV89004 (0 buổi), nhưng có $($nv4T1.Count) dòng")
    }

    # Assert Tầng 2: Tổng thu nhập tháng không cộng lặp LuongCoBan, giữ đủ HLV 0 buổi & NV đổi chức vụ
    $t2Checks = @(
        @{ MaNV = "NV89001"; Luong = 10000000; Buoi = 2; HoaHong = 600000.00; Tong = 10600000.00 },
        @{ MaNV = "NV89004"; Luong =  9000000; Buoi = 0; HoaHong =      0.00; Tong =  9000000.00 },
        @{ MaNV = "NV89005"; Luong =  8000000; Buoi = 1; HoaHong = 300000.00; Tong =  8300000.00 }
    )
    $summaryLines = New-Object System.Collections.Generic.List[string]
    foreach ($c in $t2Checks) {
        $rows = @($t2Rows | Where-Object { $_.MaNV -eq $c.MaNV })
        if ($rows.Count -ne 1) {
            $failures.Add("KB4.1 Tầng 2 thiếu/trùng dòng cho $($c.MaNV): count=$($rows.Count)")
        } else {
            $r = $rows[0]
            $ok = ($r.LuongCoBan -eq $c.Luong) `
               -and ($r.TongBuoiThang -eq $c.Buoi) `
               -and ($r.TongHoaHong -eq [decimal]$c.HoaHong) `
               -and ($r.TongThuNhapThang -eq [decimal]$c.Tong)
            if (-not $ok) {
                $failures.Add("KB4.1 Tầng 2 sai cho $($c.MaNV): Luong=$($r.LuongCoBan), Buoi=$($r.TongBuoiThang), HH=$($r.TongHoaHong), Tong=$($r.TongThuNhapThang)")
            } else {
                $hhFmt = $r.TongHoaHong.ToString("0.00", $inv)
                $tongFmt = $r.TongThuNhapThang.ToString("0.00", $inv)
                $summaryLines.Add("PASS KB4.1 Tầng 2: $($c.MaNV) | Luong=$($r.LuongCoBan) | Buoi=$($r.TongBuoiThang) | HoaHong=$hhFmt | Tong=$tongFmt")
            }
        }
    }

    if ($failures.Count -gt 0) {
        throw ("KB4.1 procedure assertion FAIL:`n - " + ($failures -join "`n - "))
    }
    return ($summaryLines -join "`n")
}

function Invoke-FL14Run {
    param([int]$RunNumber)
    Write-Host "`n================ [FL-14] LẦN CHẠY #$RunNumber (Reset -> Verify -> Assert KB4.1) ================" -ForegroundColor Cyan

    $resetArgs = (Get-SqlCmdBaseArgs) + @("-v", "Action=RESET", "-i", "tests/pt_qlns/fixture_pt_qlns_reset.sql")
    & sqlcmd @resetArgs | ForEach-Object { Write-Host $_ }
    if ($LASTEXITCODE -ne 0) { throw "Reset failed on run #$RunNumber (exit code $LASTEXITCODE)" }

    $testArgs = (Get-SqlCmdBaseArgs) + @("-i", "tests/pt_qlns/test_FL14_pt_hr_fixtures.sql")
    $output = & sqlcmd @testArgs 2>&1
    $output | ForEach-Object { Write-Host $_ }
    if ($LASTEXITCODE -ne 0) { throw "FL-14 SQL test failed on run #$RunNumber (exit code $LASTEXITCODE)" }

    $kb41Summary = Assert-KB41ProcedureOutputs
    Write-Host "--- Xác thực trực tiếp 2 tập kết quả từ dbo.usp_PT_TinhHoaHongThang ---" -ForegroundColor Yellow
    Write-Host $kb41Summary

    return [string](($output | Out-String) + "`n" + $kb41Summary)
}

# Chạy 2 lần liên tiếp từ trạng thái reset để chứng minh tính lặp lại tuyệt đối (FL-14 AC #3)
[string]$run1 = Invoke-FL14Run -RunNumber 1
[string]$run2 = Invoke-FL14Run -RunNumber 2

if ($run1 -cne $run2) {
    $l1 = $run1 -split "`r?`n"
    $l2 = $run2 -split "`r?`n"
    $max = [Math]::Max($l1.Count, $l2.Count)
    for ($i = 0; $i -lt $max; $i++) {
        if ($l1[$i] -cne $l2[$i]) {
            Write-Host "Khác nhau đầu tiên tại dòng $($i + 1):" -ForegroundColor Red
            Write-Host "  Run #1: $($l1[$i])" -ForegroundColor Red
            Write-Host "  Run #2: $($l2[$i])" -ForegroundColor Red
            break
        }
    }
    throw "FL-14 REPEATABILITY FAIL: Đầu ra lần chạy #1 và lần chạy #2 sau reset KHÔNG khớp nhau!"
}

Write-Host "`n[FL-14] XÁC NHẬN PASS 100% & TÁI LẬP TUYỆT ĐỐI: Cả 2 lần chạy sau reset (gồm assert 2 tập kết quả KB4.1) giống hệt nhau!" -ForegroundColor Green

if ($CleanupAfter) {
    Write-Host "`n=== Dọn sạch fixture khỏi [$Database] ===" -ForegroundColor Cyan
    $cleanArgs = (Get-SqlCmdBaseArgs) + @("-v", "Action=CLEANUP", "-i", "tests/pt_qlns/fixture_pt_qlns_reset.sql")
    & sqlcmd @cleanArgs | ForEach-Object { Write-Host $_ }
    if ($LASTEXITCODE -ne 0) { throw "Cleanup failed with exit code $LASTEXITCODE" }
}
